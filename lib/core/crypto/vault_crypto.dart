import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Argon2id parameters stored alongside the vault header so future upgrades
/// remain backwards-compatible with existing vaults.
class Argon2Params {
  const Argon2Params({
    this.memoryKiB = 19456, // 19 MiB (OWASP recommended baseline)
    this.iterations = 2,
    this.parallelism = 2,
    this.hashLength = 32,
  });

  final int memoryKiB;
  final int iterations;
  final int parallelism;
  final int hashLength;

  Map<String, dynamic> toJson() => {
        'memoryKiB': memoryKiB,
        'iterations': iterations,
        'parallelism': parallelism,
        'hashLength': hashLength,
      };

  factory Argon2Params.fromJson(Map<String, dynamic> json) => Argon2Params(
        memoryKiB: json['memoryKiB'] as int? ?? 19456,
        iterations: json['iterations'] as int? ?? 2,
        parallelism: json['parallelism'] as int? ?? 2,
        hashLength: json['hashLength'] as int? ?? 32,
      );
}

/// Active in-memory key material for an unlocked vault.
/// Call [wipe] immediately when locking the vault.
class VaultKeys {
  VaultKeys({
    required Uint8List dekBytes,
    required this.dbKeyHex,
    required Uint8List fieldKeyBytes,
    required Uint8List hmacKeyBytes,
  })  : _dekBytes = Uint8List.fromList(dekBytes),
        _fieldKeyBytes = Uint8List.fromList(fieldKeyBytes),
        _hmacKeyBytes = Uint8List.fromList(hmacKeyBytes);

  final Uint8List _dekBytes;
  final String dbKeyHex;
  final Uint8List _fieldKeyBytes;
  final Uint8List _hmacKeyBytes;
  bool _wiped = false;

  bool get isWiped => _wiped;

  Uint8List get dekBytes {
    _ensureActive();
    return _dekBytes;
  }

  SecretKey get fieldKey {
    _ensureActive();
    return SecretKey(_fieldKeyBytes);
  }

  SecretKey get hmacKey {
    _ensureActive();
    return SecretKey(_hmacKeyBytes);
  }

  void _ensureActive() {
    if (_wiped) {
      throw StateError('VaultKeys have been wiped because the vault is locked.');
    }
  }

  /// Overwrites raw key buffers with zeros.
  void wipe() {
    if (_wiped) return;
    _dekBytes.fillRange(0, _dekBytes.length, 0);
    _fieldKeyBytes.fillRange(0, _fieldKeyBytes.length, 0);
    _hmacKeyBytes.fillRange(0, _hmacKeyBytes.length, 0);
    _wiped = true;
  }
}

/// Core zero-knowledge cryptographic primitives for Lockr:
/// - Argon2id KDF (Master Password -> KEK)
/// - AES-256-GCM DEK wrapping & field-level encryption
/// - HKDF-SHA256 domain-separated subkeys (SQLCipher DB key, Field key, HMAC key)
/// - HMAC-SHA256 keyed password reuse fingerprints
class VaultCrypto {
  VaultCrypto._();

  static final _aesGcm = AesGcm.with256bits();
  static final _hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
  static final _hmacSha256 = Hmac.sha256();
  static final _secureRandom = Random.secure();

  static Uint8List generateRandomBytes(int length) {
    final bytes = Uint8List(length);
    for (var i = 0; i < length; i++) {
      bytes[i] = _secureRandom.nextInt(256);
    }
    return bytes;
  }

  static Uint8List generateSalt() => generateRandomBytes(16);

  static Uint8List generateDek() => generateRandomBytes(32);

  /// Derives a 256-bit Key Encryption Key (KEK) from [masterPassword] and [salt]
  /// using Argon2id on a background isolate to keep the UI smooth.
  static Future<Uint8List> deriveKek({
    required String masterPassword,
    required Uint8List salt,
    Argon2Params params = const Argon2Params(),
  }) async {
    final passwordBytes = Uint8List.fromList(utf8.encode(masterPassword));
    final saltCopy = Uint8List.fromList(salt);

    return Isolate.run(() async {
      final argon2 = Argon2id(
        parallelism: params.parallelism,
        memory: params.memoryKiB,
        iterations: params.iterations,
        hashLength: params.hashLength,
      );
      final secretKey = await argon2.deriveKey(
        secretKey: SecretKey(passwordBytes),
        nonce: saltCopy,
      );
      final derived = await secretKey.extractBytes();
      return Uint8List.fromList(derived);
    });
  }

  /// Encrypts the 256-bit DEK with the derived KEK using AES-256-GCM.
  static Future<String> wrapDek({
    required Uint8List dek,
    required Uint8List kek,
  }) async {
    final nonce = generateRandomBytes(12);
    final secretBox = await _aesGcm.encrypt(
      dek,
      secretKey: SecretKey(kek),
      nonce: nonce,
    );
    return _encodeSecretBox(secretBox);
  }

  /// Unwraps the DEK using the derived KEK.
  /// Throws [SecretBoxAuthenticationError] if the master password is incorrect.
  static Future<Uint8List> unwrapDek({
    required String wrappedDek,
    required Uint8List kek,
  }) async {
    final secretBox = _decodeSecretBox(wrappedDek);
    final clearBytes = await _aesGcm.decrypt(
      secretBox,
      secretKey: SecretKey(kek),
    );
    return Uint8List.fromList(clearBytes);
  }

  /// Derives domain-separated subkeys from the unwrapped 256-bit DEK via HKDF-SHA256.
  static Future<VaultKeys> deriveVaultKeys(Uint8List dek) async {
    final masterDek = SecretKey(dek);
    final emptyNonce = const <int>[];

    final dbSubkey = await _hkdf.deriveKey(
      secretKey: masterDek,
      nonce: emptyNonce,
      info: utf8.encode('lockr.v1.sqlcipher.db'),
    );
    final fieldSubkey = await _hkdf.deriveKey(
      secretKey: masterDek,
      nonce: emptyNonce,
      info: utf8.encode('lockr.v1.aesgcm.fields'),
    );
    final hmacSubkey = await _hkdf.deriveKey(
      secretKey: masterDek,
      nonce: emptyNonce,
      info: utf8.encode('lockr.v1.hmac.reuse'),
    );

    final dbBytes = Uint8List.fromList(await dbSubkey.extractBytes());
    final fieldBytes = Uint8List.fromList(await fieldSubkey.extractBytes());
    final hmacBytes = Uint8List.fromList(await hmacSubkey.extractBytes());

    final dbKeyHex = _bytesToHex(dbBytes);
    dbBytes.fillRange(0, dbBytes.length, 0);

    return VaultKeys(
      dekBytes: Uint8List.fromList(dek),
      dbKeyHex: dbKeyHex,
      fieldKeyBytes: fieldBytes,
      hmacKeyBytes: hmacBytes,
    );
  }

  /// Encrypts a sensitive UTF-8 string field (e.g., password or notes) using AES-256-GCM.
  static Future<String> encryptField({
    required String plaintext,
    required SecretKey fieldKey,
  }) async {
    final nonce = generateRandomBytes(12);
    final secretBox = await _aesGcm.encrypt(
      utf8.encode(plaintext),
      secretKey: fieldKey,
      nonce: nonce,
    );
    return _encodeSecretBox(secretBox);
  }

  /// Decrypts an AES-256-GCM encrypted field back to UTF-8 plaintext.
  static Future<String> decryptField({
    required String ciphertext,
    required SecretKey fieldKey,
  }) async {
    final secretBox = _decodeSecretBox(ciphertext);
    final clearBytes = await _aesGcm.decrypt(
      secretBox,
      secretKey: fieldKey,
    );
    return utf8.decode(clearBytes);
  }

  /// Computes a keyed HMAC-SHA256 fingerprint for safe local password reuse detection.
  static Future<String> computePasswordFingerprint({
    required String password,
    required SecretKey hmacKey,
  }) async {
    final mac = await _hmacSha256.calculateMac(
      utf8.encode(password),
      secretKey: hmacKey,
    );
    return base64UrlEncode(mac.bytes);
  }

  static String _encodeSecretBox(SecretBox box) {
    final nonce = base64Encode(box.nonce);
    final cipher = base64Encode(box.cipherText);
    final mac = base64Encode(box.mac.bytes);
    return 'v1:$nonce:$cipher:$mac';
  }

  static SecretBox _decodeSecretBox(String encoded) {
    final parts = encoded.split(':');
    if (parts.length != 4 || parts[0] != 'v1') {
      throw const FormatException('Invalid encrypted payload format.');
    }
    return SecretBox(
      base64Decode(parts[2]),
      nonce: base64Decode(parts[1]),
      mac: Mac(base64Decode(parts[3])),
    );
  }

  static String _bytesToHex(Uint8List bytes) {
    final buffer = StringBuffer();
    for (final b in bytes) {
      buffer.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}
