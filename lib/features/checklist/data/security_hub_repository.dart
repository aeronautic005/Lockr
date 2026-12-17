import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart';
import '../../../core/security/vault_session_controller.dart';

final securityHubRepositoryProvider = Provider<SecurityHubRepository?>((ref) {
  final db = ref.watch(vaultSessionProvider).database;
  if (db == null) return null;
  return SecurityHubRepository(db);
});

/// Manages interactive Security Checklist items and Security Awareness Tips.
class SecurityHubRepository {
  SecurityHubRepository(this.db);

  final AppDatabase db;
  static const _uuid = Uuid();

  Stream<List<ChecklistItem>> watchChecklist() => db.watchChecklistItems();

  Stream<List<AwarenessTip>> watchTips() => db.watchAwarenessTips();

  Future<void> toggleChecklistItem(ChecklistItem item) async {
    final next = !item.isCompleted;
    await (db.update(db.checklistItems)..where((t) => t.id.equals(item.id)))
        .write(
      ChecklistItemsCompanion(
        isCompleted: Value(next),
        completedAt: Value(next ? DateTime.now() : null),
      ),
    );
    await db.logActivity(
      eventType: 'CHECKLIST_UPDATED',
      description:
          '${next ? 'Completed' : 'Reopened'} security task "${item.title}"',
    );
  }

  Future<void> addCustomChecklistItem({
    required String title,
    required String category,
    String? description,
  }) async {
    await db.into(db.checklistItems).insert(
          ChecklistItemsCompanion.insert(
            id: _uuid.v4(),
            title: title.trim(),
            description: Value(
              (description?.trim().isEmpty ?? true) ? null : description!.trim(),
            ),
            category: category,
          ),
        );
  }

  Future<void> setTipRead(AwarenessTip tip, {required bool isRead}) async {
    await (db.update(db.awarenessTips)..where((t) => t.id.equals(tip.id)))
        .write(AwarenessTipsCompanion(isRead: Value(isRead)));
  }
}
