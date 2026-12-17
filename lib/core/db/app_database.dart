import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:uuid/uuid.dart';

import 'seed_data.dart';

part 'app_database.g.dart';

class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get iconName => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

class Credentials extends Table {
  TextColumn get id => text()();
  TextColumn get categoryId =>
      text().nullable().references(Categories, #id, onDelete: KeyAction.setNull)();
  TextColumn get title => text()();
  TextColumn get websiteUrl => text().nullable()();
  TextColumn get username => text()();
  TextColumn get encryptedPassword => text()();
  TextColumn get encryptedNotes => text().nullable()();
  BoolColumn get isFavorite => boolean().withDefault(const Constant(false))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  BoolColumn get has2faEnabled =>
      boolean().withDefault(const Constant(false))();
  IntColumn get strengthScore => integer().withDefault(const Constant(0))();
  TextColumn get passwordHashFingerprint => text().nullable()();
  DateTimeColumn get passwordUpdatedAt =>
      dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt =>
      dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class Tags extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().unique()();

  @override
  Set<Column> get primaryKey => {id};
}

class CredentialTags extends Table {
  TextColumn get credentialId =>
      text().references(Credentials, #id, onDelete: KeyAction.cascade)();
  TextColumn get tagId =>
      text().references(Tags, #id, onDelete: KeyAction.cascade)();

  @override
  Set<Column> get primaryKey => {credentialId, tagId};
}

class PasswordHistories extends Table {
  TextColumn get id => text()();
  TextColumn get credentialId =>
      text().references(Credentials, #id, onDelete: KeyAction.cascade)();
  TextColumn get encryptedPassword => text()();
  DateTimeColumn get changedAt =>
      dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class ChecklistItems extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get description => text().nullable()();
  TextColumn get category => text()();
  BoolColumn get isCompleted =>
      boolean().withDefault(const Constant(false))();
  DateTimeColumn get completedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class ActivityLogs extends Table {
  TextColumn get id => text()();
  TextColumn get eventType => text()();
  TextColumn get description => text()();
  TextColumn get relatedCredentialId => text()
      .nullable()
      .references(Credentials, #id, onDelete: KeyAction.setNull)();
  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

class AwarenessTips extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get category => text()();
  TextColumn get summary => text()();
  TextColumn get content => text()();
  BoolColumn get isRead => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(
  tables: [
    Categories,
    Credentials,
    Tags,
    CredentialTags,
    PasswordHistories,
    ChecklistItems,
    ActivityLogs,
    AwarenessTips,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase._(super.e);

  static const _uuid = Uuid();

  /// Opens the SQLCipher-encrypted database file using the HKDF-derived hex key.
  factory AppDatabase.openEncrypted({
    required File file,
    required String dbKeyHex,
  }) {
    final executor = NativeDatabase.createInBackground(
      file,
      setup: (rawDb) {
        rawDb.execute("PRAGMA key = \"x'$dbKeyHex'\";");
        rawDb.execute('PRAGMA cipher_compatibility = 4;');
        rawDb.execute('PRAGMA foreign_keys = ON;');
      },
    );
    return AppDatabase._(executor);
  }

  /// Opens an in-memory or custom database executor for unit/integration tests.
  factory AppDatabase.forTesting(QueryExecutor executor) {
    return AppDatabase._(executor);
  }

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _seedInitialData();
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON;');
        },
      );

  Future<void> _seedInitialData() async {
    await batch((b) {
      b.insertAll(categories, SeedData.defaultCategories());
      b.insertAll(checklistItems, SeedData.defaultChecklistItems());
      b.insertAll(awarenessTips, SeedData.defaultAwarenessTips());
    });
  }

  /// Records a security event in `activity_logs`.
  Future<void> logActivity({
    required String eventType,
    required String description,
    String? relatedCredentialId,
    DateTime? timestamp,
  }) async {
    await into(activityLogs).insert(
      ActivityLogsCompanion.insert(
        id: _uuid.v4(),
        eventType: eventType,
        description: description,
        relatedCredentialId: Value(relatedCredentialId),
        createdAt: timestamp != null ? Value(timestamp) : const Value.absent(),
      ),
    );
  }

  /// Flushes failed unlock timestamps captured while the encrypted DB was locked.
  Future<void> flushPendingFailedUnlocks(List<int> epochMsList) async {
    if (epochMsList.isEmpty) return;
    await batch((b) {
      b.insertAll(
        activityLogs,
        epochMsList.map(
          (ms) => ActivityLogsCompanion.insert(
            id: _uuid.v4(),
            eventType: 'UNLOCK_FAIL',
            description: 'Failed master password unlock attempt',
            createdAt: Value(DateTime.fromMillisecondsSinceEpoch(ms)),
          ),
        ),
      );
    });
  }

  Stream<List<Category>> watchCategories() {
    return (select(categories)
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .watch();
  }

  Stream<List<Tag>> watchTags() {
    return (select(tags)..orderBy([(t) => OrderingTerm.asc(t.name)])).watch();
  }

  Stream<List<ActivityLog>> watchRecentActivity({int limit = 20}) {
    return (select(activityLogs)
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
          ..limit(limit))
        .watch();
  }

  Stream<List<ChecklistItem>> watchChecklistItems() {
    return select(checklistItems).watch();
  }

  Stream<List<AwarenessTip>> watchAwarenessTips() {
    return select(awarenessTips).watch();
  }

  Stream<List<Credential>> watchActiveCredentials() {
    return (select(credentials)
          ..where((t) => t.isArchived.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
        .watch();
  }
}
