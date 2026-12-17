import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/crypto/vault_crypto.dart';
import '../../../core/db/app_database.dart';
import '../../../core/security/vault_session_controller.dart';
import '../../vault/data/vault_repository.dart';

enum RestoreMode {
  merge,
  replace,
}

class BackupResult {
  const BackupResult({
    required this.filePath,
    required this.credentialCount,
  });

  final String filePath;
  final int credentialCount;
}

class ImportResult {
  const ImportResult({
    required this.importedCount,
    required this.skippedCount,
  });

  final int importedCount;
  final int skippedCount;
}

final backupServiceProvider = Provider<BackupService?>((ref) {
  final session = ref.watch(vaultSessionProvider);
  final repo = ref.watch(vaultRepositoryProvider);
  final db = session.database;
  final keys = session.keys;
  if (db == null || keys == null || repo == null || keys.isWiped) return null;
  return BackupService(db: db, keys: keys, repo: repo);
});

/// Handles portable encrypted `.lockr` backup/restore (Argon2id + AES-256-GCM)
/// and CSV import (Chrome, Bitwarden, and generic CSV formats).
class BackupService {
  BackupService({
    required this.db,
    required this.keys,
    required this.repo,
  });

  final AppDatabase db;
  final VaultKeys keys;
  final VaultRepository repo;

  /// Exports the vault into a portable, Argon2id + AES-256-GCM encrypted `.lockr` file.
  Future<BackupResult> exportEncryptedBackup({
    required String backupPassphrase,
    String? customOutputPath,
    Argon2Params params = const Argon2Params(),
  }) async {
    final categories = await db.select(db.categories).get();
    final credentials = await db.select(db.credentials).get();
    final tagsMap = await repo.watchCredentialTagsMap().first;
    final checklist = await db.select(db.checklistItems).get();

    final exportedCreds = <Map<String, dynamic>>[];
    for (final c in credentials) {
      final clearPass = await repo.decryptPassword(c);
      final clearNotes = await repo.decryptNotes(c);
      exportedCreds.add({
        'categoryId': c.categoryId,
        'title': c.title,
        'websiteUrl': c.websiteUrl,
        'username': c.username,
        'password': clearPass,
        'notes': clearNotes,
        'isFavorite': c.isFavorite,
        'isArchived': c.isArchived,
        'has2faEnabled': c.has2faEnabled,
        'tags': (tagsMap[c.id] ?? const <Tag>[]).map((t) => t.name).toList(),
      });
    }

    final payload = {
      'format': 'lockr-backup',
      'version': 1,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'categories': categories
          .map((c) => {
                'id': c.id,
                'name': c.name,
                'iconName': c.iconName,
                'sortOrder': c.sortOrder,
              })
          .toList(),
      'credentials': exportedCreds,
      'checklist': checklist
          .map((item) => {
                'id': item.id,
                'isCompleted': item.isCompleted,
              })
          .toList(),
    };

    final salt = VaultCrypto.generateSalt();
    final keyBytes = await VaultCrypto.deriveKek(
      masterPassword: backupPassphrase,
      salt: salt,
      params: params,
    );
    final ciphertext = await VaultCrypto.encryptField(
      plaintext: jsonEncode(payload),
      fieldKey: SecretKey(keyBytes),
    );
    keyBytes.fillRange(0, keyBytes.length, 0);

    final envelope = {
      'format': 'lockr-encrypted-backup',
      'version': 1,
      'saltBase64': base64Encode(salt),
      'argon2Params': params.toJson(),
      'ciphertext': ciphertext,
    };

    final outPath = customOutputPath ?? await _defaultBackupPath();
    final file = File(outPath);
    await file.parent.create(recursive: true);
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(envelope),
      flush: true,
    );

    await db.logActivity(
      eventType: 'VAULT_EXPORTED',
      description:
          'Exported encrypted .lockr backup (${exportedCreds.length} accounts)',
    );

    return BackupResult(
      filePath: file.path,
      credentialCount: exportedCreds.length,
    );
  }

  /// Decrypts and restores a `.lockr` encrypted backup file in [RestoreMode.merge]
  /// or [RestoreMode.replace] mode.
  Future<ImportResult> restoreEncryptedBackup({
    required String filePath,
    required String backupPassphrase,
    required RestoreMode mode,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw const FileSystemException('Backup file not found.');
    }

    final envelope =
        jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    if (envelope['format'] != 'lockr-encrypted-backup') {
      throw const FormatException('Not a valid .lockr encrypted backup file.');
    }

    final salt = Uint8List.fromList(
      base64Decode(envelope['saltBase64'] as String),
    );
    final params = Argon2Params.fromJson(
      envelope['argon2Params'] as Map<String, dynamic>,
    );
    final keyBytes = await VaultCrypto.deriveKek(
      masterPassword: backupPassphrase,
      salt: salt,
      params: params,
    );

    final String plaintextJson;
    try {
      plaintextJson = await VaultCrypto.decryptField(
        ciphertext: envelope['ciphertext'] as String,
        fieldKey: SecretKey(keyBytes),
      );
    } finally {
      keyBytes.fillRange(0, keyBytes.length, 0);
    }

    final payload = jsonDecode(plaintextJson) as Map<String, dynamic>;
    final rawCategories = (payload['categories'] as List<dynamic>? ?? []);
    final rawCredentials = (payload['credentials'] as List<dynamic>? ?? []);
    final rawChecklist = (payload['checklist'] as List<dynamic>? ?? []);

    if (mode == RestoreMode.replace) {
      await db.delete(db.credentialTags).go();
      await db.delete(db.passwordHistories).go();
      await db.delete(db.credentials).go();
      await db.delete(db.tags).go();
    }

    // Ensure categories exist
    for (final cat in rawCategories.cast<Map<String, dynamic>>()) {
      await db.into(db.categories).insert(
            CategoriesCompanion.insert(
              id: cat['id'] as String,
              name: cat['name'] as String,
              iconName: cat['iconName'] as String? ?? 'folder',
              sortOrder: Value(cat['sortOrder'] as int? ?? 0),
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }

    final existingCreds = await db.select(db.credentials).get();
    final existingKeys = existingCreds
        .map((c) => '${c.title.toLowerCase()}||${c.username.toLowerCase()}')
        .toSet();

    var imported = 0;
    var skipped = 0;
    for (final item in rawCredentials.cast<Map<String, dynamic>>()) {
      final title = (item['title'] as String? ?? '').trim();
      final username = (item['username'] as String? ?? '').trim();
      final password = item['password'] as String? ?? '';
      if (title.isEmpty || password.isEmpty) {
        skipped++;
        continue;
      }

      final dedupKey = '${title.toLowerCase()}||${username.toLowerCase()}';
      if (mode == RestoreMode.merge && existingKeys.contains(dedupKey)) {
        skipped++;
        continue;
      }

      final id = await repo.createCredential(
        CredentialDraft(
          title: title,
          username: username,
          password: password,
          categoryId: item['categoryId'] as String?,
          websiteUrl: item['websiteUrl'] as String?,
          notes: item['notes'] as String?,
          isFavorite: item['isFavorite'] as bool? ?? false,
          has2faEnabled: item['has2faEnabled'] as bool? ?? false,
          tagNames: (item['tags'] as List<dynamic>? ?? [])
              .map((e) => e.toString())
              .toList(),
        ),
      );
      if (item['isArchived'] == true) {
        await (db.update(db.credentials)..where((t) => t.id.equals(id)))
            .write(const CredentialsCompanion(isArchived: Value(true)));
      }
      existingKeys.add(dedupKey);
      imported++;
    }

    // Restore checklist completion states
    for (final chk in rawChecklist.cast<Map<String, dynamic>>()) {
      final id = chk['id'] as String?;
      final done = chk['isCompleted'] as bool? ?? false;
      if (id != null && done) {
        await (db.update(db.checklistItems)..where((t) => t.id.equals(id)))
            .write(
          ChecklistItemsCompanion(
            isCompleted: const Value(true),
            completedAt: Value(DateTime.now()),
          ),
        );
      }
    }

    await db.logActivity(
      eventType: 'VAULT_IMPORTED',
      description:
          'Restored .lockr backup (${mode.name}): $imported imported, $skipped skipped',
    );

    return ImportResult(importedCount: imported, skippedCount: skipped);
  }

  /// Imports credentials from Chrome, Bitwarden, or generic CSV content.
  Future<ImportResult> importCsvContent(String csvText) async {
    final rows = parseCsv(csvText);
    if (rows.length < 2) {
      return const ImportResult(importedCount: 0, skippedCount: 0);
    }

    final headers = rows.first.map((h) => h.trim().toLowerCase()).toList();
    int findCol(List<String> candidates) {
      for (final c in candidates) {
        final idx = headers.indexOf(c);
        if (idx >= 0) return idx;
      }
      return -1;
    }

    final titleIdx = findCol(['name', 'title', 'service', 'site']);
    final urlIdx = findCol(['url', 'login_uri', 'website', 'uri']);
    final userIdx = findCol(['username', 'login_username', 'email', 'user']);
    final passIdx = findCol(['password', 'login_password', 'pass']);
    final notesIdx = findCol(['note', 'notes', 'extra']);

    if (passIdx < 0) {
      throw const FormatException(
        'CSV must include a "password" or "login_password" column.',
      );
    }

    final existingCreds = await db.select(db.credentials).get();
    final existingKeys = existingCreds
        .map((c) => '${c.title.toLowerCase()}||${c.username.toLowerCase()}')
        .toSet();

    var imported = 0;
    var skipped = 0;
    for (var i = 1; i < rows.length; i++) {
      final row = rows[i];
      String cell(int idx) => (idx >= 0 && idx < row.length) ? row[idx].trim() : '';

      final password = cell(passIdx);
      if (password.isEmpty) {
        skipped++;
        continue;
      }
      final url = cell(urlIdx);
      final rawTitle = cell(titleIdx);
      final title = rawTitle.isNotEmpty
          ? rawTitle
          : (url.isNotEmpty ? url : 'Imported Account $i');
      final username = cell(userIdx);
      final notes = cell(notesIdx);

      final dedupKey = '${title.toLowerCase()}||${username.toLowerCase()}';
      if (existingKeys.contains(dedupKey)) {
        skipped++;
        continue;
      }

      await repo.createCredential(
        CredentialDraft(
          title: title,
          username: username.isEmpty ? 'unknown' : username,
          password: password,
          websiteUrl: url.isEmpty ? null : url,
          notes: notes.isEmpty ? null : notes,
          tagNames: const ['imported'],
        ),
      );
      existingKeys.add(dedupKey);
      imported++;
    }

    await db.logActivity(
      eventType: 'VAULT_IMPORTED',
      description: 'Imported CSV: $imported accounts added, $skipped skipped',
    );

    return ImportResult(importedCount: imported, skippedCount: skipped);
  }

  /// RFC-4180-compatible CSV parser handling quoted fields and embedded commas.
  static List<List<String>> parseCsv(String input) {
    final rows = <List<String>>[];
    var currentRow = <String>[];
    final currentField = StringBuffer();
    var inQuotes = false;

    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < input.length && input[i + 1] == '"') {
            currentField.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          currentField.write(ch);
        }
      } else {
        if (ch == '"') {
          inQuotes = true;
        } else if (ch == ',') {
          currentRow.add(currentField.toString());
          currentField.clear();
        } else if (ch == '\r' || ch == '\n') {
          if (ch == '\r' && i + 1 < input.length && input[i + 1] == '\n') {
            i++;
          }
          currentRow.add(currentField.toString());
          currentField.clear();
          if (currentRow.any((c) => c.trim().isNotEmpty)) {
            rows.add(currentRow);
          }
          currentRow = <String>[];
        } else {
          currentField.write(ch);
        }
      }
    }

    if (currentField.isNotEmpty || currentRow.isNotEmpty) {
      currentRow.add(currentField.toString());
      if (currentRow.any((c) => c.trim().isNotEmpty)) {
        rows.add(currentRow);
      }
    }
    return rows;
  }

  Future<String> _defaultBackupPath() async {
    final docs = await getApplicationDocumentsDirectory();
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    return p.join(docs.path, 'Lockr_Backups', 'lockr_backup_$stamp.lockr');
  }
}
