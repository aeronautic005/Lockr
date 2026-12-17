import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockr/core/crypto/vault_crypto.dart';
import 'package:lockr/core/db/app_database.dart';
import 'package:lockr/features/settings/data/backup_service.dart';
import 'package:lockr/features/vault/data/vault_repository.dart';
import 'package:path/path.dart' as p;

void main() {
  late AppDatabase db;
  late VaultKeys keys;
  late VaultRepository repo;
  late BackupService backup;
  late Directory tempDir;

  const fastParams = Argon2Params(
    memoryKiB: 1024,
    iterations: 1,
    parallelism: 1,
  );

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    keys = await VaultCrypto.deriveVaultKeys(VaultCrypto.generateDek());
    repo = VaultRepository(db: db, keys: keys);
    backup = BackupService(db: db, keys: keys, repo: repo);
    tempDir = await Directory.systemTemp.createTemp('lockr_backup_test_');
  });

  tearDown(() async {
    keys.wipe();
    await db.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('exports and restores encrypted .lockr backup (replace & wrong passphrase)',
      () async {
    await repo.createCredential(
      const CredentialDraft(
        title: 'Primary Bank',
        username: 'alice@bank.com',
        password: r'Bank$trong2026!',
        categoryId: 'cat-banking',
        notes: 'PIN hint: 1998',
        has2faEnabled: true,
        tagNames: ['finance', 'critical'],
      ),
    );

    final outPath = p.join(tempDir.path, 'test.lockr');
    final exported = await backup.exportEncryptedBackup(
      backupPassphrase: 'backup-secret-passphrase',
      customOutputPath: outPath,
      params: fastParams,
    );
    expect(exported.credentialCount, 1);

    // Raw file must not contain plaintext password or notes
    final rawFile = await File(outPath).readAsString();
    expect(rawFile, isNot(contains(r'Bank$trong2026!')));
    expect(rawFile, isNot(contains('PIN hint')));

    // Wrong passphrase fails authentication
    await expectLater(
      backup.restoreEncryptedBackup(
        filePath: outPath,
        backupPassphrase: 'wrong-passphrase',
        mode: RestoreMode.merge,
      ),
      throwsA(isA<SecretBoxAuthenticationError>()),
    );

    // Replace restore recovers credential & decrypted fields
    final restored = await backup.restoreEncryptedBackup(
      filePath: outPath,
      backupPassphrase: 'backup-secret-passphrase',
      mode: RestoreMode.replace,
    );
    expect(restored.importedCount, 1);

    final creds = await repo.watchAllCredentials().first;
    expect(creds.length, 1);
    expect(await repo.decryptPassword(creds.single), r'Bank$trong2026!');
    expect(await repo.decryptNotes(creds.single), 'PIN hint: 1998');
  });

  test('imports Chrome/Bitwarden CSV with quoted fields and deduplication',
      () async {
    const csv = '''
name,url,username,password,note
GitHub,https://github.com,dev@example.com,Gh#99SecurePass,"Work, main repo"
Netflix,https://netflix.com,me@example.com,weak123,Shared TV
''';
    final first = await backup.importCsvContent(csv);
    expect(first.importedCount, 2);
    expect(first.skippedCount, 0);

    // Re-importing same CSV skips duplicates
    final second = await backup.importCsvContent(csv);
    expect(second.importedCount, 0);
    expect(second.skippedCount, 2);
  });
}
