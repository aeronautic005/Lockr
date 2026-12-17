import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// Handles optional device-level biometric authentication and secure DEK storage
/// in the OS keystore (Windows Credential Manager / Android Keystore / Keychain).
class BiometricService {
  BiometricService({
    LocalAuthentication? localAuth,
    FlutterSecureStorage? secureStorage,
  })  : _localAuth = localAuth ?? LocalAuthentication(),
        _secureStorage = secureStorage ?? const FlutterSecureStorage();

  final LocalAuthentication _localAuth;
  final FlutterSecureStorage _secureStorage;

  static const _dekStorageKey = 'lockr_biometric_dek_v1';

  Future<bool> isAvailable() async {
    try {
      final canCheck = await _localAuth.canCheckBiometrics;
      final isSupported = await _localAuth.isDeviceSupported();
      return canCheck || isSupported;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticate({
    String reason = 'Authenticate to unlock your Lockr vault',
  }) async {
    try {
      return await _localAuth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
      );
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> storeBiometricDek(Uint8List dek) async {
    await _secureStorage.write(
      key: _dekStorageKey,
      value: base64Encode(dek),
    );
  }

  Future<Uint8List?> retrieveBiometricDek() async {
    final encoded = await _secureStorage.read(key: _dekStorageKey);
    if (encoded == null) return null;
    return Uint8List.fromList(base64Decode(encoded));
  }

  Future<void> clearBiometricDek() async {
    await _secureStorage.delete(key: _dekStorageKey);
  }
}
