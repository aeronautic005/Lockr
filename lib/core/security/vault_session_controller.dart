import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../crypto/vault_crypto.dart';
import '../crypto/vault_metadata.dart';
import '../db/app_database.dart';
import 'biometric_service.dart';
import 'clipboard_manager.dart';

enum VaultStatus {
  loading,
  needsSetup,
  locked,
  unlocked,
}

class VaultSessionState {
  const VaultSessionState({
    required this.status,
    this.header,
    this.keys,
    this.database,
    this.hasUnlockedThisSession = false,
    this.biometricsAvailable = false,
    this.isBusy = false,
    this.errorMessage,
  });

  final VaultStatus status;
  final VaultHeader? header;
  final VaultKeys? keys;
  final AppDatabase? database;

  /// Enforces cold-start policy: biometrics are only offered for quick
  /// re-unlock after the user has unlocked with Master Password at least once
  /// in the current app session.
  final bool hasUnlockedThisSession;
  final bool biometricsAvailable;
  final bool isBusy;
  final String? errorMessage;

  bool get canUseBiometricUnlock =>
      status == VaultStatus.locked &&
      hasUnlockedThisSession &&
      biometricsAvailable &&
      (header?.biometricsEnabled ?? false);

  VaultSessionState copyWith({
    VaultStatus? status,
    VaultHeader? header,
    VaultKeys? keys,
    bool clearKeys = false,
    AppDatabase? database,
    bool clearDatabase = false,
    bool? hasUnlockedThisSession,
    bool? biometricsAvailable,
    bool? isBusy,
    String? errorMessage,
    bool clearError = false,
  }) {
    return VaultSessionState(
      status: status ?? this.status,
      header: header ?? this.header,
      keys: clearKeys ? null : (keys ?? this.keys),
      database: clearDatabase ? null : (database ?? this.database),
      hasUnlockedThisSession:
          hasUnlockedThisSession ?? this.hasUnlockedThisSession,
      biometricsAvailable: biometricsAvailable ?? this.biometricsAvailable,
      isBusy: isBusy ?? this.isBusy,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final vaultMetadataStoreProvider = Provider<VaultMetadataStore>(
  (ref) => VaultMetadataStore(),
);

final biometricServiceProvider = Provider<BiometricService>(
  (ref) => BiometricService(),
);

final vaultSessionProvider =
    NotifierProvider<VaultSessionController, VaultSessionState>(
  VaultSessionController.new,
);

/// Manages vault creation, Master Password / Biometric unlock, exponential
/// backoff, auto-lock inactivity timer, and zeroing keys on lock.
class VaultSessionController extends Notifier<VaultSessionState> {
  // TODO(release): Re-enable auto-lock before final Phase 6 release build.
  static const bool kAutoLockEnabled = false;

  Timer? _autoLockTimer;
  DateTime? _backgroundedAt;
  VaultKeys? _activeKeys;
  AppDatabase? _activeDb;

  VaultMetadataStore get _metaStore => ref.read(vaultMetadataStoreProvider);
  BiometricService get _biometrics => ref.read(biometricServiceProvider);

  @override
  VaultSessionState build() {
    ref.onDispose(() {
      _autoLockTimer?.cancel();
      _activeKeys?.wipe();
      _activeKeys = null;
      unawaited(_activeDb?.close());
      _activeDb = null;
    });
    Future.microtask(_initialize);
    return const VaultSessionState(status: VaultStatus.loading);
  }

  Future<void> _initialize() async {
    final header = await _metaStore.readHeader();
    final bioAvailable = await _biometrics.isAvailable();

    if (header == null) {
      state = VaultSessionState(
        status: VaultStatus.needsSetup,
        biometricsAvailable: bioAvailable,
      );
    } else {
      state = VaultSessionState(
        status: VaultStatus.locked,
        header: header,
        biometricsAvailable: bioAvailable,
      );
    }
  }

  /// Creates a brand-new encrypted vault with [masterPassword].
  Future<bool> createVault({
    required String masterPassword,
    bool enableBiometrics = false,
  }) async {
    if (masterPassword.length < 8) {
      state = state.copyWith(
        errorMessage: 'Master password must be at least 8 characters.',
      );
      return false;
    }

    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final salt = VaultCrypto.generateSalt();
      final dek = VaultCrypto.generateDek();
      const params = Argon2Params();

      final kek = await VaultCrypto.deriveKek(
        masterPassword: masterPassword,
        salt: salt,
        params: params,
      );
      final wrappedDek = await VaultCrypto.wrapDek(dek: dek, kek: kek);
      kek.fillRange(0, kek.length, 0);

      final bioEnabled = enableBiometrics && state.biometricsAvailable;
      if (bioEnabled) {
        await _biometrics.storeBiometricDek(dek);
      }

      final header = VaultHeader(
        saltBase64: base64Encode(salt),
        wrappedDek: wrappedDek,
        argon2Params: params,
        biometricsEnabled: bioEnabled,
      );
      await _metaStore.writeHeader(header);

      final keys = await VaultCrypto.deriveVaultKeys(dek);
      dek.fillRange(0, dek.length, 0);

      final dbFile = await _metaStore.getDatabaseFile();
      final db = AppDatabase.openEncrypted(
        file: dbFile,
        dbKeyHex: keys.dbKeyHex,
      );

      await db.logActivity(
        eventType: 'VAULT_CREATED',
        description: 'Encrypted vault initialized with Argon2id + SQLCipher',
      );
      await db.logActivity(
        eventType: 'UNLOCK_SUCCESS',
        description: 'Vault unlocked with Master Password',
      );

      _activeKeys = keys;
      _activeDb = db;

      state = state.copyWith(
        status: VaultStatus.unlocked,
        header: header,
        keys: keys,
        database: db,
        hasUnlockedThisSession: true,
        isBusy: false,
        clearError: true,
      );
      _resetAutoLockTimer();
      return true;
    } catch (e) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: 'Failed to create vault: $e',
      );
      return false;
    }
  }

  /// Unlocks the vault using the user's Master Password with exponential backoff.
  Future<bool> unlockWithPassword(String masterPassword) async {
    final header = state.header;
    if (header == null) return false;

    final remaining = header.remainingCooldown;
    if (remaining > Duration.zero) {
      state = state.copyWith(
        errorMessage:
            'Too many failed attempts. Wait ${remaining.inSeconds + 1}s before trying again.',
      );
      return false;
    }

    state = state.copyWith(isBusy: true, clearError: true);
    Uint8List? kek;
    Uint8List? dek;
    try {
      kek = await VaultCrypto.deriveKek(
        masterPassword: masterPassword,
        salt: header.saltBytes,
        params: header.argon2Params,
      );
      dek = await VaultCrypto.unwrapDek(
        wrappedDek: header.wrappedDek,
        kek: kek,
      );
      kek.fillRange(0, kek.length, 0);

      final keys = await VaultCrypto.deriveVaultKeys(dek);
      if (header.biometricsEnabled && state.biometricsAvailable) {
        await _biometrics.storeBiometricDek(dek);
      }
      dek.fillRange(0, dek.length, 0);

      final dbFile = await _metaStore.getDatabaseFile();
      final db = AppDatabase.openEncrypted(
        file: dbFile,
        dbKeyHex: keys.dbKeyHex,
      );

      // Flush any failed unlock attempts recorded while the DB was locked.
      if (header.pendingFailedTimestamps.isNotEmpty) {
        await db.flushPendingFailedUnlocks(header.pendingFailedTimestamps);
      }
      await db.logActivity(
        eventType: 'UNLOCK_SUCCESS',
        description: 'Vault unlocked with Master Password',
      );

      final cleanedHeader = header.copyWith(
        failedAttempts: 0,
        clearLockedUntil: true,
        pendingFailedTimestamps: const [],
      );
      await _metaStore.writeHeader(cleanedHeader);

      _activeKeys = keys;
      _activeDb = db;

      state = state.copyWith(
        status: VaultStatus.unlocked,
        header: cleanedHeader,
        keys: keys,
        database: db,
        hasUnlockedThisSession: true,
        isBusy: false,
        clearError: true,
      );
      _resetAutoLockTimer();
      return true;
    } on SecretBoxAuthenticationError {
      kek?.fillRange(0, kek.length, 0);
      dek?.fillRange(0, dek.length, 0);

      final nextFailures = header.failedAttempts + 1;
      final cooldown = VaultHeader.cooldownForFailures(nextFailures);
      final lockedUntil = cooldown > Duration.zero
          ? DateTime.now().add(cooldown).millisecondsSinceEpoch
          : null;

      final updatedHeader = header.copyWith(
        failedAttempts: nextFailures,
        lockedUntilEpochMs: lockedUntil,
        pendingFailedTimestamps: [
          ...header.pendingFailedTimestamps,
          DateTime.now().millisecondsSinceEpoch,
        ],
      );
      await _metaStore.writeHeader(updatedHeader);

      final cooldownNote = cooldown > Duration.zero
          ? ' Cooldown active for ${cooldown.inSeconds}s.'
          : '';
      state = state.copyWith(
        header: updatedHeader,
        isBusy: false,
        errorMessage: 'Incorrect master password.$cooldownNote',
      );
      return false;
    } catch (e) {
      kek?.fillRange(0, kek.length, 0);
      dek?.fillRange(0, dek.length, 0);
      state = state.copyWith(
        isBusy: false,
        errorMessage: 'Unable to unlock vault: $e',
      );
      return false;
    }
  }

  /// Quick re-unlock using OS biometrics (only permitted after initial Master
  /// Password unlock in the current app session).
  Future<bool> unlockWithBiometrics() async {
    if (!state.canUseBiometricUnlock) return false;

    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final authenticated = await _biometrics.authenticate();
      if (!authenticated) {
        state = state.copyWith(isBusy: false);
        return false;
      }

      final dek = await _biometrics.retrieveBiometricDek();
      if (dek == null) {
        state = state.copyWith(
          isBusy: false,
          errorMessage:
              'Biometric key unavailable. Please enter your Master Password.',
        );
        return false;
      }

      final keys = await VaultCrypto.deriveVaultKeys(dek);
      dek.fillRange(0, dek.length, 0);

      final dbFile = await _metaStore.getDatabaseFile();
      final db = AppDatabase.openEncrypted(
        file: dbFile,
        dbKeyHex: keys.dbKeyHex,
      );
      await db.logActivity(
        eventType: 'UNLOCK_SUCCESS',
        description: 'Vault unlocked with Biometrics',
      );

      _activeKeys = keys;
      _activeDb = db;

      state = state.copyWith(
        status: VaultStatus.unlocked,
        keys: keys,
        database: db,
        isBusy: false,
        clearError: true,
      );
      _resetAutoLockTimer();
      return true;
    } catch (e) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: 'Biometric unlock failed: $e',
      );
      return false;
    }
  }

  /// Locks the vault immediately, transitions UI to locked state first so all
  /// active Drift streams unmount cleanly, then closes SQLCipher DB & wipes RAM keys.
  Future<void> lockVault({String reason = 'MANUAL'}) async {
    _autoLockTimer?.cancel();
    _autoLockTimer = null;
    await ref.read(clipboardManagerProvider.notifier).clearNow();

    final db = _activeDb;
    final keys = _activeKeys;
    _activeDb = null;
    _activeKeys = null;

    if (db != null) {
      try {
        await db.logActivity(
          eventType: 'VAULT_LOCKED',
          description: reason == 'AUTO_LOCK'
              ? 'Vault automatically locked due to inactivity'
              : 'Vault locked manually',
        );
      } catch (_) {}
    }

    // Transition to locked state BEFORE closing DB so UI StreamBuilders unsubscribe first.
    state = state.copyWith(
      status: VaultStatus.locked,
      clearKeys: true,
      clearDatabase: true,
      isBusy: false,
      clearError: true,
    );

    if (db != null) {
      await db.close();
    }
    keys?.wipe();
  }

  /// Call on any pointer/keyboard interaction to keep the session alive.
  void recordUserActivity() {
    if (!kAutoLockEnabled || state.status != VaultStatus.unlocked) return;
    _resetAutoLockTimer();
  }

  /// Handles app minimize / backgrounding auto-lock rules.
  void handleLifecycleChange(AppLifecycleState lifecycleState) {
    if (!kAutoLockEnabled || state.status != VaultStatus.unlocked) return;
    final timeoutMinutes = state.header?.autoLockMinutes ?? 5;

    if (lifecycleState == AppLifecycleState.paused ||
        lifecycleState == AppLifecycleState.hidden) {
      if (timeoutMinutes == 0) {
        unawaited(lockVault(reason: 'AUTO_LOCK'));
      } else {
        _backgroundedAt = DateTime.now();
      }
    } else if (lifecycleState == AppLifecycleState.resumed) {
      if (_backgroundedAt != null && timeoutMinutes > 0) {
        final elapsed = DateTime.now().difference(_backgroundedAt!);
        if (elapsed >= Duration(minutes: timeoutMinutes)) {
          unawaited(lockVault(reason: 'AUTO_LOCK'));
        }
      }
      _backgroundedAt = null;
    }
  }

  Future<void> updateSecuritySettings({
    int? autoLockMinutes,
    int? clipboardClearSeconds,
    bool? biometricsEnabled,
  }) async {
    final header = state.header;
    if (header == null) return;

    if (biometricsEnabled != null) {
      if (biometricsEnabled && state.keys != null && state.biometricsAvailable) {
        await _biometrics.storeBiometricDek(state.keys!.dekBytes);
      } else if (!biometricsEnabled) {
        await _biometrics.clearBiometricDek();
      }
    }

    final updated = header.copyWith(
      autoLockMinutes: autoLockMinutes,
      clipboardClearSeconds: clipboardClearSeconds,
      biometricsEnabled: biometricsEnabled,
    );
    await _metaStore.writeHeader(updated);
    state = state.copyWith(header: updated);
    if (state.status == VaultStatus.unlocked) {
      _resetAutoLockTimer();
    }
  }

  /// Changes the Master Password by verifying the current password and
  /// re-wrapping the existing DEK under a fresh Argon2id salt & KEK.
  Future<String?> changeMasterPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final header = state.header;
    final keys = _activeKeys;
    final db = _activeDb;
    if (header == null || keys == null || db == null) {
      return 'Vault must be unlocked to change the Master Password.';
    }
    if (newPassword.length < 8) {
      return 'New master password must be at least 8 characters.';
    }

    Uint8List? oldKek;
    Uint8List? newKek;
    try {
      // Verify current password first.
      oldKek = await VaultCrypto.deriveKek(
        masterPassword: currentPassword,
        salt: header.saltBytes,
        params: header.argon2Params,
      );
      await VaultCrypto.unwrapDek(
        wrappedDek: header.wrappedDek,
        kek: oldKek,
      );
      oldKek.fillRange(0, oldKek.length, 0);

      // Re-wrap existing DEK with fresh salt & new KEK.
      final newSalt = VaultCrypto.generateSalt();
      const params = Argon2Params();
      newKek = await VaultCrypto.deriveKek(
        masterPassword: newPassword,
        salt: newSalt,
        params: params,
      );
      final newWrappedDek = await VaultCrypto.wrapDek(
        dek: keys.dekBytes,
        kek: newKek,
      );
      newKek.fillRange(0, newKek.length, 0);

      final updatedHeader = header.copyWith(
        saltBase64: base64Encode(newSalt),
        wrappedDek: newWrappedDek,
        argon2Params: params,
      );
      await _metaStore.writeHeader(updatedHeader);
      await db.logActivity(
        eventType: 'MASTER_PASSWORD_CHANGED',
        description: 'Master Password changed and Vault Key re-wrapped',
      );
      state = state.copyWith(header: updatedHeader);
      return null;
    } on SecretBoxAuthenticationError {
      oldKek?.fillRange(0, oldKek.length, 0);
      newKek?.fillRange(0, newKek.length, 0);
      return 'Current master password is incorrect.';
    } catch (e) {
      oldKek?.fillRange(0, oldKek.length, 0);
      newKek?.fillRange(0, newKek.length, 0);
      return 'Failed to update master password: $e';
    }
  }

  void _resetAutoLockTimer() {
    _autoLockTimer?.cancel();
    if (!kAutoLockEnabled) return;
    final minutes = state.header?.autoLockMinutes ?? 5;
    if (minutes <= 0) return;
    _autoLockTimer = Timer(Duration(minutes: minutes), () {
      unawaited(lockVault(reason: 'AUTO_LOCK'));
    });
  }
}
