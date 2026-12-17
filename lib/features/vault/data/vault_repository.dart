import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/crypto/vault_crypto.dart';
import '../../../core/db/app_database.dart';
import '../../../core/security/vault_session_controller.dart';

class CredentialDraft {
  const CredentialDraft({
    required this.title,
    required this.username,
    required this.password,
    this.categoryId,
    this.websiteUrl,
    this.notes,
    this.isFavorite = false,
    this.has2faEnabled = false,
    this.tagNames = const [],
  });

  final String title;
  final String username;
  final String password;
  final String? categoryId;
  final String? websiteUrl;
  final String? notes;
  final bool isFavorite;
  final bool has2faEnabled;
  final List<String> tagNames;
}

final vaultRepositoryProvider = Provider<VaultRepository?>((ref) {
  final session = ref.watch(vaultSessionProvider);
  final db = session.database;
  final keys = session.keys;
  if (db == null || keys == null || keys.isWiped) return null;
  return VaultRepository(db: db, keys: keys);
});

/// Encrypted CRUD repository for Lockr's Account Vault.
/// Handles AES-256-GCM field encryption, keyed HMAC reuse fingerprints,
/// tag associations, last-5 password history, and activity logging.
class VaultRepository {
  VaultRepository({
    required this.db,
    required this.keys,
  });

  final AppDatabase db;
  final VaultKeys keys;

  static const _uuid = Uuid();
  static const _maxPasswordHistory = 5;

  Stream<List<Credential>> watchAllCredentials() {
    return (db.select(db.credentials)
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
        .watch();
  }

  Stream<List<Category>> watchCategories() => db.watchCategories();

  Stream<List<Tag>> watchTags() => db.watchTags();

  Stream<Map<String, List<Tag>>> watchCredentialTagsMap() {
    final query = db.select(db.credentialTags).join([
      innerJoin(db.tags, db.tags.id.equalsExp(db.credentialTags.tagId)),
    ]);
    return query.watch().map((rows) {
      final map = <String, List<Tag>>{};
      for (final row in rows) {
        final link = row.readTable(db.credentialTags);
        final tag = row.readTable(db.tags);
        map.putIfAbsent(link.credentialId, () => []).add(tag);
      }
      return map;
    });
  }

  Stream<List<PasswordHistory>> watchPasswordHistory(String credentialId) {
    return (db.select(db.passwordHistories)
          ..where((t) => t.credentialId.equals(credentialId))
          ..orderBy([
            (t) => OrderingTerm.desc(t.changedAt),
            (t) => OrderingTerm.desc(t.rowId),
          ]))
        .watch();
  }

  Future<String> createCredential(CredentialDraft draft) async {
    final id = _uuid.v4();
    final now = DateTime.now();

    final encryptedPassword = await VaultCrypto.encryptField(
      plaintext: draft.password,
      fieldKey: keys.fieldKey,
    );
    final trimmedNotes = draft.notes?.trim();
    final encryptedNotes = (trimmedNotes != null && trimmedNotes.isNotEmpty)
        ? await VaultCrypto.encryptField(
            plaintext: trimmedNotes,
            fieldKey: keys.fieldKey,
          )
        : null;
    final fingerprint = await VaultCrypto.computePasswordFingerprint(
      password: draft.password,
      hmacKey: keys.hmacKey,
    );
    final score = estimateBaselineStrength(draft.password);

    await db.into(db.credentials).insert(
          CredentialsCompanion.insert(
            id: id,
            categoryId: Value(draft.categoryId),
            title: draft.title.trim(),
            websiteUrl: Value(_nullIfEmpty(draft.websiteUrl)),
            username: draft.username.trim(),
            encryptedPassword: encryptedPassword,
            encryptedNotes: Value(encryptedNotes),
            isFavorite: Value(draft.isFavorite),
            isArchived: const Value(false),
            has2faEnabled: Value(draft.has2faEnabled),
            strengthScore: Value(score),
            passwordHashFingerprint: Value(fingerprint),
            passwordUpdatedAt: Value(now),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );

    await _syncTags(id, draft.tagNames);
    await db.logActivity(
      eventType: 'ITEM_CREATED',
      description: 'Added credential "${draft.title.trim()}"',
      relatedCredentialId: id,
    );
    return id;
  }

  Future<void> updateCredential({
    required Credential existing,
    required CredentialDraft draft,
  }) async {
    final now = DateTime.now();
    final newFingerprint = await VaultCrypto.computePasswordFingerprint(
      password: draft.password,
      hmacKey: keys.hmacKey,
    );
    final passwordChanged = newFingerprint != existing.passwordHashFingerprint;

    String encryptedPassword = existing.encryptedPassword;
    int strengthScore = existing.strengthScore;
    DateTime passwordUpdatedAt = existing.passwordUpdatedAt;

    if (passwordChanged) {
      // Save old encrypted password to history before replacing.
      await db.into(db.passwordHistories).insert(
            PasswordHistoriesCompanion.insert(
              id: _uuid.v4(),
              credentialId: existing.id,
              encryptedPassword: existing.encryptedPassword,
              changedAt: Value(now),
            ),
          );
      await _prunePasswordHistory(existing.id);

      encryptedPassword = await VaultCrypto.encryptField(
        plaintext: draft.password,
        fieldKey: keys.fieldKey,
      );
      strengthScore = estimateBaselineStrength(draft.password);
      passwordUpdatedAt = now;
    }

    final trimmedNotes = draft.notes?.trim();
    final encryptedNotes = (trimmedNotes != null && trimmedNotes.isNotEmpty)
        ? await VaultCrypto.encryptField(
            plaintext: trimmedNotes,
            fieldKey: keys.fieldKey,
          )
        : null;

    await (db.update(db.credentials)..where((t) => t.id.equals(existing.id)))
        .write(
      CredentialsCompanion(
        categoryId: Value(draft.categoryId),
        title: Value(draft.title.trim()),
        websiteUrl: Value(_nullIfEmpty(draft.websiteUrl)),
        username: Value(draft.username.trim()),
        encryptedPassword: Value(encryptedPassword),
        encryptedNotes: Value(encryptedNotes),
        isFavorite: Value(draft.isFavorite),
        has2faEnabled: Value(draft.has2faEnabled),
        strengthScore: Value(strengthScore),
        passwordHashFingerprint: Value(newFingerprint),
        passwordUpdatedAt: Value(passwordUpdatedAt),
        updatedAt: Value(now),
      ),
    );

    await _syncTags(existing.id, draft.tagNames);
    await db.logActivity(
      eventType: passwordChanged ? 'PASSWORD_UPDATED' : 'ITEM_UPDATED',
      description: passwordChanged
          ? 'Updated password for "${draft.title.trim()}"'
          : 'Updated details for "${draft.title.trim()}"',
      relatedCredentialId: existing.id,
    );
  }

  Future<void> toggleFavorite(Credential credential) async {
    await (db.update(db.credentials)..where((t) => t.id.equals(credential.id)))
        .write(
      CredentialsCompanion(
        isFavorite: Value(!credential.isFavorite),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> toggle2fa(Credential credential) async {
    final next = !credential.has2faEnabled;
    await (db.update(db.credentials)..where((t) => t.id.equals(credential.id)))
        .write(
      CredentialsCompanion(
        has2faEnabled: Value(next),
        updatedAt: Value(DateTime.now()),
      ),
    );
    await db.logActivity(
      eventType: 'ITEM_UPDATED',
      description:
          '${next ? 'Enabled' : 'Disabled'} 2FA flag for "${credential.title}"',
      relatedCredentialId: credential.id,
    );
  }

  Future<void> toggleArchive(Credential credential) async {
    final next = !credential.isArchived;
    await (db.update(db.credentials)..where((t) => t.id.equals(credential.id)))
        .write(
      CredentialsCompanion(
        isArchived: Value(next),
        updatedAt: Value(DateTime.now()),
      ),
    );
    await db.logActivity(
      eventType: 'ITEM_UPDATED',
      description:
          '${next ? 'Archived' : 'Restored'} credential "${credential.title}"',
      relatedCredentialId: credential.id,
    );
  }

  Future<void> deleteCredential(Credential credential) async {
    await db.logActivity(
      eventType: 'ITEM_DELETED',
      description: 'Deleted credential "${credential.title}"',
    );
    await (db.delete(db.credentials)..where((t) => t.id.equals(credential.id)))
        .go();
  }

  Future<String> decryptPassword(Credential credential) {
    return VaultCrypto.decryptField(
      ciphertext: credential.encryptedPassword,
      fieldKey: keys.fieldKey,
    );
  }

  Future<String?> decryptNotes(Credential credential) async {
    final cipher = credential.encryptedNotes;
    if (cipher == null || cipher.isEmpty) return null;
    return VaultCrypto.decryptField(
      ciphertext: cipher,
      fieldKey: keys.fieldKey,
    );
  }

  Future<String> decryptHistoryPassword(PasswordHistory entry) {
    return VaultCrypto.decryptField(
      ciphertext: entry.encryptedPassword,
      fieldKey: keys.fieldKey,
    );
  }

  Future<void> _prunePasswordHistory(String credentialId) async {
    final entries = await (db.select(db.passwordHistories)
          ..where((t) => t.credentialId.equals(credentialId))
          ..orderBy([
            (t) => OrderingTerm.desc(t.changedAt),
            (t) => OrderingTerm.desc(t.rowId),
          ]))
        .get();
    if (entries.length <= _maxPasswordHistory) return;
    final toDelete = entries.skip(_maxPasswordHistory).map((e) => e.id).toList();
    await (db.delete(db.passwordHistories)..where((t) => t.id.isIn(toDelete)))
        .go();
  }

  Future<void> _syncTags(String credentialId, List<String> rawNames) async {
    final normalized = rawNames
        .map((e) => e.trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();

    await (db.delete(db.credentialTags)
          ..where((t) => t.credentialId.equals(credentialId)))
        .go();

    for (final name in normalized) {
      var existingTag = await (db.select(db.tags)
            ..where((t) => t.name.equals(name)))
          .getSingleOrNull();
      if (existingTag == null) {
        final newId = _uuid.v4();
        await db.into(db.tags).insert(
              TagsCompanion.insert(id: newId, name: name),
            );
        existingTag = Tag(id: newId, name: name);
      }
      await db.into(db.credentialTags).insert(
            CredentialTagsCompanion.insert(
              credentialId: credentialId,
              tagId: existingTag.id,
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }

    // Remove orphaned tags not referenced by any credential.
    await db.customStatement(
      'DELETE FROM tags WHERE id NOT IN (SELECT DISTINCT tag_id FROM credential_tags)',
    );
  }

  String? _nullIfEmpty(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  /// Baseline Phase 2 entropy-based password strength estimator (0–100).
  /// Phase 3 upgrades this to the full offline zxcvbn-style heuristic &
  /// common-password dictionary engine.
  static int estimateBaselineStrength(String password) {
    if (password.isEmpty) return 0;
    var pool = 0;
    if (RegExp(r'[a-z]').hasMatch(password)) pool += 26;
    if (RegExp(r'[A-Z]').hasMatch(password)) pool += 26;
    if (RegExp(r'[0-9]').hasMatch(password)) pool += 10;
    if (RegExp(r'[^a-zA-Z0-9]').hasMatch(password)) pool += 32;
    if (pool == 0) pool = 26;

    final entropyBits = password.length * (log(pool) / ln2);
    // Map ~0..90 bits of entropy onto 0..100, penalizing very short passwords.
    var score = ((entropyBits / 90.0) * 100).round();
    if (password.length < 8) {
      score = min(score, 35);
    } else if (password.length < 10) {
      score = min(score, 60);
    }
    return score.clamp(0, 100);
  }
}
