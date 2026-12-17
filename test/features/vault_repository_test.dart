import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockr/core/crypto/vault_crypto.dart';
import 'package:lockr/core/db/app_database.dart';
import 'package:lockr/features/vault/data/vault_repository.dart';

void main() {
  late AppDatabase db;
  late VaultKeys keys;
  late VaultRepository repo;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    keys = await VaultCrypto.deriveVaultKeys(VaultCrypto.generateDek());
    repo = VaultRepository(db: db, keys: keys);
  });

  tearDown(() async {
    keys.wipe();
    await db.close();
  });

  test('creates encrypted credential, tags, and decrypts on demand', () async {
    final id = await repo.createCredential(
      const CredentialDraft(
        title: 'GitHub',
        username: 'dev@lockr.app',
        password: r'Super$ecret2026!',
        categoryId: 'cat-work',
        websiteUrl: 'https://github.com',
        notes: 'Recovery codes in safe',
        isFavorite: true,
        has2faEnabled: true,
        tagNames: ['Dev', 'Critical', 'dev'],
      ),
    );

    final creds = await repo.watchAllCredentials().first;
    expect(creds.length, 1);
    final saved = creds.single;

    expect(saved.id, id);
    expect(saved.title, 'GitHub');
    expect(saved.encryptedPassword, isNot(contains('Super')));
    expect(saved.encryptedNotes, isNot(contains('Recovery')));
    expect(await repo.decryptPassword(saved), r'Super$ecret2026!');
    expect(await repo.decryptNotes(saved), 'Recovery codes in safe');

    final tagsMap = await repo.watchCredentialTagsMap().first;
    expect(
      tagsMap[id]!.map((t) => t.name).toSet(),
      equals({'dev', 'critical'}),
    );
  });

  test('tracks password history up to last 5 passwords on rotation', () async {
    final id = await repo.createCredential(
      const CredentialDraft(
        title: 'Email',
        username: 'me@example.com',
        password: 'InitialPassword#1',
      ),
    );

    // Rotate password 6 times; only the most recent 5 previous passwords stay.
    for (var i = 2; i <= 7; i++) {
      final current =
          (await repo.watchAllCredentials().first).singleWhere((c) => c.id == id);
      await repo.updateCredential(
        existing: current,
        draft: CredentialDraft(
          title: 'Email',
          username: 'me@example.com',
          password: 'RotatedPassword#$i',
        ),
      );
    }

    final history = await repo.watchPasswordHistory(id).first;
    expect(history.length, 5);
    final decryptedOld = [
      for (final h in history) await repo.decryptHistoryPassword(h),
    ];
    expect(decryptedOld, isNot(contains('InitialPassword#1')));
    expect(decryptedOld, contains('RotatedPassword#6'));
  });

  test('detects reused passwords via matching HMAC fingerprints', () async {
    await repo.createCredential(
      const CredentialDraft(
        title: 'Site A',
        username: 'a@example.com',
        password: 'SharedPassword!99',
      ),
    );
    await repo.createCredential(
      const CredentialDraft(
        title: 'Site B',
        username: 'b@example.com',
        password: 'SharedPassword!99',
      ),
    );

    final creds = await repo.watchAllCredentials().first;
    expect(
      creds[0].passwordHashFingerprint,
      equals(creds[1].passwordHashFingerprint),
    );
  });
}
