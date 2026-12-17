import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../core/security/vault_session_controller.dart';
import '../../../core/theme/lockr_theme.dart';

enum _LogCategoryFilter { all, unlocks, failed, changes, security }

enum _LogRangeFilter { all, today, week, month }

/// Chronological Security Activity Log with event-type, date-range, and text filters.
class ActivityLogScreen extends ConsumerStatefulWidget {
  const ActivityLogScreen({super.key});

  @override
  ConsumerState<ActivityLogScreen> createState() => _ActivityLogScreenState();
}

class _ActivityLogScreenState extends ConsumerState<ActivityLogScreen> {
  _LogCategoryFilter _category = _LogCategoryFilter.all;
  _LogRangeFilter _range = _LogRangeFilter.all;
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _matchesCategory(ActivityLog log) {
    switch (_category) {
      case _LogCategoryFilter.all:
        return true;
      case _LogCategoryFilter.unlocks:
        return log.eventType == 'UNLOCK_SUCCESS' ||
            log.eventType == 'VAULT_LOCKED';
      case _LogCategoryFilter.failed:
        return log.eventType == 'UNLOCK_FAIL';
      case _LogCategoryFilter.changes:
        return log.eventType == 'ITEM_CREATED' ||
            log.eventType == 'ITEM_UPDATED' ||
            log.eventType == 'PASSWORD_UPDATED' ||
            log.eventType == 'ITEM_DELETED';
      case _LogCategoryFilter.security:
        return log.eventType == 'VAULT_CREATED' ||
            log.eventType == 'VAULT_EXPORTED' ||
            log.eventType == 'VAULT_IMPORTED' ||
            log.eventType == 'MASTER_PASSWORD_CHANGED' ||
            log.eventType == 'CHECKLIST_UPDATED';
    }
  }

  bool _matchesRange(ActivityLog log) {
    final now = DateTime.now();
    switch (_range) {
      case _LogRangeFilter.all:
        return true;
      case _LogRangeFilter.today:
        return log.createdAt.year == now.year &&
            log.createdAt.month == now.month &&
            log.createdAt.day == now.day;
      case _LogRangeFilter.week:
        return log.createdAt.isAfter(now.subtract(const Duration(days: 7)));
      case _LogRangeFilter.month:
        return log.createdAt.isAfter(now.subtract(const Duration(days: 30)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(vaultSessionProvider).database;
    if (db == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Wrap(
            spacing: 16,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'SECURITY ACTIVITY LOG',
                    style: LockrText.mono(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'ENCRYPTED LOCAL AUDIT TRAIL',
                    style: LockrText.mono(
                      fontSize: 10,
                      color: LockrColors.textMuted,
                    ),
                  ),
                ],
              ),
              SizedBox(
                width: 260,
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 13),
                  decoration: const InputDecoration(
                    hintText: 'Filter events...',
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      size: 17,
                      color: LockrColors.textMuted,
                    ),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Filter Chips Row
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _FilterChip(
                    label: 'All',
                    active: _category == _LogCategoryFilter.all,
                    onTap: () =>
                        setState(() => _category = _LogCategoryFilter.all),
                  ),
                  _FilterChip(
                    label: 'Unlocks',
                    active: _category == _LogCategoryFilter.unlocks,
                    onTap: () =>
                        setState(() => _category = _LogCategoryFilter.unlocks),
                  ),
                  _FilterChip(
                    label: 'Failed',
                    active: _category == _LogCategoryFilter.failed,
                    dotColor: LockrColors.statusDanger,
                    onTap: () =>
                        setState(() => _category = _LogCategoryFilter.failed),
                  ),
                  _FilterChip(
                    label: 'Vault Changes',
                    active: _category == _LogCategoryFilter.changes,
                    onTap: () =>
                        setState(() => _category = _LogCategoryFilter.changes),
                  ),
                  _FilterChip(
                    label: 'Backups & Security',
                    active: _category == _LogCategoryFilter.security,
                    onTap: () =>
                        setState(() => _category = _LogCategoryFilter.security),
                  ),
                ],
              ),
              DropdownButton<_LogRangeFilter>(
                value: _range,
                dropdownColor: LockrColors.surfaceElevated,
                underline: const SizedBox.shrink(),
                style: LockrText.mono(fontSize: 11.5),
                items: const [
                  DropdownMenuItem(
                    value: _LogRangeFilter.all,
                    child: Text('ALL TIME'),
                  ),
                  DropdownMenuItem(
                    value: _LogRangeFilter.today,
                    child: Text('TODAY'),
                  ),
                  DropdownMenuItem(
                    value: _LogRangeFilter.week,
                    child: Text('LAST 7 DAYS'),
                  ),
                  DropdownMenuItem(
                    value: _LogRangeFilter.month,
                    child: Text('LAST 30 DAYS'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _range = v);
                },
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Chronological Audit Table
          Expanded(
            child: StreamBuilder<List<ActivityLog>>(
              stream: db.watchRecentActivity(limit: 500),
              builder: (context, snap) {
                final query = _searchCtrl.text.trim().toLowerCase();
                final logs = (snap.data ?? const <ActivityLog>[]).where((log) {
                  if (!_matchesCategory(log)) return false;
                  if (!_matchesRange(log)) return false;
                  if (query.isNotEmpty) {
                    final inDesc =
                        log.description.toLowerCase().contains(query);
                    final inType = log.eventType.toLowerCase().contains(query);
                    if (!inDesc && !inType) return false;
                  }
                  return true;
                }).toList();

                if (logs.isEmpty) {
                  return Center(
                    child: Text(
                      'NO MATCHING SECURITY EVENTS',
                      style: LockrText.mono(
                        fontSize: 11,
                        color: LockrColors.textMuted,
                      ),
                    ),
                  );
                }

                return Container(
                  decoration: BoxDecoration(
                    color: LockrColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: LockrColors.border),
                  ),
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    itemCount: logs.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, idx) {
                      final log = logs[idx];
                      final badgeColor = _badgeColor(log.eventType);
                      final isCompact = MediaQuery.sizeOf(context).width < 640;

                      final badge = Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: badgeColor.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          log.eventType,
                          overflow: TextOverflow.ellipsis,
                          style: LockrText.mono(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                            color: badgeColor,
                          ),
                        ),
                      );

                      if (isCompact) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  badge,
                                  Text(
                                    _formatTimestamp(log.createdAt),
                                    style: LockrText.mono(
                                      fontSize: 10.5,
                                      color: LockrColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                log.description,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: LockrColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        );
                      }

                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 184,
                              alignment: Alignment.centerLeft,
                              child: badge,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                log.description,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: LockrColors.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              _formatTimestamp(log.createdAt),
                              style: LockrText.mono(
                                fontSize: 11,
                                color: LockrColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Color _badgeColor(String type) {
    if (type == 'UNLOCK_FAIL' || type == 'ITEM_DELETED') {
      return LockrColors.statusDanger;
    }
    if (type == 'UNLOCK_SUCCESS' || type == 'VAULT_CREATED') {
      return LockrColors.statusSafe;
    }
    if (type == 'VAULT_EXPORTED' ||
        type == 'VAULT_IMPORTED' ||
        type == 'MASTER_PASSWORD_CHANGED') {
      return LockrColors.warmStone;
    }
    return LockrColors.slateBlue;
  }

  String _formatTimestamp(DateTime dt) {
    final y = dt.year.toString();
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final ss = dt.second.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm:$ss';
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.active,
    required this.onTap,
    this.dotColor,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: active ? LockrColors.pureWhite : LockrColors.surface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active ? LockrColors.pureWhite : LockrColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dotColor != null && !active) ...[
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                color: active ? LockrColors.canvas : LockrColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
