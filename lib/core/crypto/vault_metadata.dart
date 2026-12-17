import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'vault_crypto.dart';

/// Non-secret vault header metadata persisted outside the encrypted SQLCipher
/// database so Lockr can derive the KEK, enforce backoff, and buffer pre-unlock
/// failed attempts before opening the database.
class VaultHeader {
  const VaultHeader({
    this.version = 1,
    required this.saltBase64,
    required this.wrappedDek,
    this.argon2Params = const Argon2Params(),
    this.biometricsEnabled = false,
    this.autoLockMinutes = 5,
    this.clipboardClearSeconds = 30,
    this.failedAttempts = 0,
    this.lockedUntilEpochMs,
    this.pendingFailedTimestamps = const [],
  });

  final int version;
  final String saltBase64;
  final String wrappedDek;
  final Argon2Params argon2Params;
  final bool biometricsEnabled;
  final int autoLockMinutes;
  final int clipboardClearSeconds;
  final int failedAttempts;
  final int? lockedUntilEpochMs;
  final List<int> pendingFailedTimestamps;

  Uint8List get saltBytes => Uint8List.fromList(base64Decode(saltBase64));

  Duration get remainingCooldown {
    if (lockedUntilEpochMs == null) return Duration.zero;
    final now = DateTime.now().millisecondsSinceEpoch;
    final diff = lockedUntilEpochMs! - now;
    return diff > 0 ? Duration(milliseconds: diff) : Duration.zero;
  }

  VaultHeader copyWith({
    int? version,
    String? saltBase64,
    String? wrappedDek,
    Argon2Params? argon2Params,
    bool? biometricsEnabled,
    int? autoLockMinutes,
    int? clipboardClearSeconds,
    int? failedAttempts,
    int? lockedUntilEpochMs,
    bool clearLockedUntil = false,
    List<int>? pendingFailedTimestamps,
  }) {
    return VaultHeader(
      version: version ?? this.version,
      saltBase64: saltBase64 ?? this.saltBase64,
      wrappedDek: wrappedDek ?? this.wrappedDek,
      argon2Params: argon2Params ?? this.argon2Params,
      biometricsEnabled: biometricsEnabled ?? this.biometricsEnabled,
      autoLockMinutes: autoLockMinutes ?? this.autoLockMinutes,
      clipboardClearSeconds:
          clipboardClearSeconds ?? this.clipboardClearSeconds,
      failedAttempts: failedAttempts ?? this.failedAttempts,
      lockedUntilEpochMs: clearLockedUntil
          ? null
          : (lockedUntilEpochMs ?? this.lockedUntilEpochMs),
      pendingFailedTimestamps:
          pendingFailedTimestamps ?? this.pendingFailedTimestamps,
    );
  }

  Map<String, dynamic> toJson() => {
        'version': version,
        'saltBase64': saltBase64,
        'wrappedDek': wrappedDek,
        'argon2Params': argon2Params.toJson(),
        'biometricsEnabled': biometricsEnabled,
        'autoLockMinutes': autoLockMinutes,
        'clipboardClearSeconds': clipboardClearSeconds,
        'failedAttempts': failedAttempts,
        'lockedUntilEpochMs': lockedUntilEpochMs,
        'pendingFailedTimestamps': pendingFailedTimestamps,
      };

  factory VaultHeader.fromJson(Map<String, dynamic> json) => VaultHeader(
        version: json['version'] as int? ?? 1,
        saltBase64: json['saltBase64'] as String,
        wrappedDek: json['wrappedDek'] as String,
        argon2Params: json['argon2Params'] != null
            ? Argon2Params.fromJson(
                json['argon2Params'] as Map<String, dynamic>,
              )
            : const Argon2Params(),
        biometricsEnabled: json['biometricsEnabled'] as bool? ?? false,
        autoLockMinutes: json['autoLockMinutes'] as int? ?? 5,
        clipboardClearSeconds: json['clipboardClearSeconds'] as int? ?? 30,
        failedAttempts: json['failedAttempts'] as int? ?? 0,
        lockedUntilEpochMs: json['lockedUntilEpochMs'] as int?,
        pendingFailedTimestamps:
            (json['pendingFailedTimestamps'] as List<dynamic>?)
                    ?.map((e) => e as int)
                    .toList() ??
                const [],
      );

  /// Calculates exponential backoff cooldown based on consecutive failed attempts:
  /// - 3–4 failures -> 5 seconds
  /// - 5–6 failures -> 30 seconds
  /// - 7+ failures  -> 2 minutes
  static Duration cooldownForFailures(int consecutiveFailures) {
    if (consecutiveFailures >= 7) return const Duration(minutes: 2);
    if (consecutiveFailures >= 5) return const Duration(seconds: 30);
    if (consecutiveFailures >= 3) return const Duration(seconds: 5);
    return Duration.zero;
  }
}

/// Manages persistence of [VaultHeader] and the SQLCipher database file location.
class VaultMetadataStore {
  VaultMetadataStore({Future<Directory> Function()? directoryProvider})
      : _directoryProvider =
            directoryProvider ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directoryProvider;

  static const _metaFileName = 'lockr_vault_meta.json';
  static const _dbFileName = 'lockr_vault.db';

  Future<Directory> _vaultDir() async {
    final base = await _directoryProvider();
    final dir = Directory(p.join(base.path, 'vault'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> getMetaFile() async {
    final dir = await _vaultDir();
    return File(p.join(dir.path, _metaFileName));
  }

  Future<File> getDatabaseFile() async {
    final dir = await _vaultDir();
    return File(p.join(dir.path, _dbFileName));
  }

  Future<bool> vaultExists() async {
    final file = await getMetaFile();
    return file.exists();
  }

  Future<VaultHeader?> readHeader() async {
    final file = await getMetaFile();
    if (!await file.exists()) return null;
    final raw = await file.readAsString();
    final jsonMap = jsonDecode(raw) as Map<String, dynamic>;
    return VaultHeader.fromJson(jsonMap);
  }

  Future<void> writeHeader(VaultHeader header) async {
    final file = await getMetaFile();
    final tempFile = File('${file.path}.tmp');
    await tempFile.writeAsString(
      const JsonEncoder.withIndent('  ').convert(header.toJson()),
      flush: true,
    );
    await tempFile.rename(file.path);
  }
}
