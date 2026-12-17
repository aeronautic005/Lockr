import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockr/core/crypto/vault_crypto.dart';
import 'package:lockr/core/crypto/vault_metadata.dart';

void main() {
  group('VaultCrypto', () {
    // Lightweight Argon2id params for fast unit tests.
    const testParams = Argon2Params(
      memoryKiB: 1024,
      iterations: 1,
      parallelism: 1,
      hashLength: 32,
    );

    test('wraps and unwraps DEK with correct Master Password', () async {
      final salt = VaultCrypto.generateSalt();
      final dek = VaultCrypto.generateDek();

      final kek = await VaultCrypto.deriveKek(
        masterPassword: 'correct-horse-battery-staple',
        salt: salt,
        params: testParams,
      );
      final wrapped = await VaultCrypto.wrapDek(dek: dek, kek: kek);
      final unwrapped = await VaultCrypto.unwrapDek(
        wrappedDek: wrapped,
        kek: kek,
      );

      expect(unwrapped, equals(dek));
    });

    test('throws SecretBoxAuthenticationError on wrong Master Password',
        () async {
      final salt = VaultCrypto.generateSalt();
      final dek = VaultCrypto.generateDek();

      final rightKek = await VaultCrypto.deriveKek(
        masterPassword: 'right-password-123!',
        salt: salt,
        params: testParams,
      );
      final wrongKek = await VaultCrypto.deriveKek(
        masterPassword: 'wrong-password-123!',
        salt: salt,
        params: testParams,
      );

      final wrapped = await VaultCrypto.wrapDek(dek: dek, kek: rightKek);

      await expectLater(
        VaultCrypto.unwrapDek(wrappedDek: wrapped, kek: wrongKek),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );
    });

    test('encrypts and decrypts fields with unique nonces', () async {
      final dek = VaultCrypto.generateDek();
      final keys = await VaultCrypto.deriveVaultKeys(dek);

      const secret = r'P@ssw0rd!#2026-Lockr';
      final cipher1 = await VaultCrypto.encryptField(
        plaintext: secret,
        fieldKey: keys.fieldKey,
      );
      final cipher2 = await VaultCrypto.encryptField(
        plaintext: secret,
        fieldKey: keys.fieldKey,
      );

      // Same plaintext must produce distinct ciphertexts (random 12-byte nonce).
      expect(cipher1, isNot(equals(cipher2)));
      expect(
        await VaultCrypto.decryptField(
          ciphertext: cipher1,
          fieldKey: keys.fieldKey,
        ),
        equals(secret),
      );
      expect(
        await VaultCrypto.decryptField(
          ciphertext: cipher2,
          fieldKey: keys.fieldKey,
        ),
        equals(secret),
      );

      keys.wipe();
      expect(keys.isWiped, isTrue);
      expect(() => keys.fieldKey, throwsStateError);
    });

    test('computes deterministic keyed HMAC reuse fingerprints', () async {
      final keysA = await VaultCrypto.deriveVaultKeys(VaultCrypto.generateDek());
      final keysB = await VaultCrypto.deriveVaultKeys(VaultCrypto.generateDek());

      final fp1 = await VaultCrypto.computePasswordFingerprint(
        password: 'shared-password',
        hmacKey: keysA.hmacKey,
      );
      final fp2 = await VaultCrypto.computePasswordFingerprint(
        password: 'shared-password',
        hmacKey: keysA.hmacKey,
      );
      final fpOtherVault = await VaultCrypto.computePasswordFingerprint(
        password: 'shared-password',
        hmacKey: keysB.hmacKey,
      );

      expect(fp1, equals(fp2));
      expect(fp1, isNot(equals(fpOtherVault)));

      keysA.wipe();
      keysB.wipe();
    });
  });

  group('VaultHeader backoff policy', () {
    test('enforces exponential cooldown thresholds', () {
      expect(VaultHeader.cooldownForFailures(0), Duration.zero);
      expect(VaultHeader.cooldownForFailures(2), Duration.zero);
      expect(VaultHeader.cooldownForFailures(3), const Duration(seconds: 5));
      expect(VaultHeader.cooldownForFailures(4), const Duration(seconds: 5));
      expect(VaultHeader.cooldownForFailures(5), const Duration(seconds: 30));
      expect(VaultHeader.cooldownForFailures(7), const Duration(minutes: 2));
      expect(VaultHeader.cooldownForFailures(10), const Duration(minutes: 2));
    });
  });
}
