import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../core/security/vault_session_controller.dart';
import '../../../core/theme/lockr_theme.dart';

enum _LogCategoryFilter { all, unlocks, failed, changes, security }

enum _LogRangeFilter { all, today, week, month }

/// Chronological Security Activity Log in Lockr's Black & Sunset Orange Finovo
/// style with segmented category/range tracks, search pill, and aligned audit rows.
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

  bool _matchesCategory(ActivityLog log, _LogCategoryFilter filter) {
    switch (filter) {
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
            log.eventType == 'ITEM_DELETED' ||
            log.eventType == 'CREDENTIAL_CREATED' ||
            log.eventType == 'CREDENTIAL_UPDATED' ||
            log.eventType == 'CREDENTIAL_DELETED';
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

  String _humanLabel(String eventType) {
    switch (eventType) {
      case 'UNLOCK_SUCCESS':
        return 'Vault unlock';
      case 'UNLOCK_FAIL':
        return 'Failed unlock';
      case 'VAULT_LOCKED':
        return 'Vault locked';
      case 'VAULT_CREATED':
        return 'Vault initialized';
      case 'CHECKLIST_UPDATED':
        return 'Security checklist';
      case 'ITEM_CREATED':
      case 'CREDENTIAL_CREATED':
        return 'Account added';
      case 'ITEM_UPDATED':
      case 'CREDENTIAL_UPDATED':
        return 'Account updated';
      case 'PASSWORD_UPDATED':
        return 'Password rotated';
      case 'ITEM_DELETED':
      case 'CREDENTIAL_DELETED':
        return 'Account removed';
      case 'VAULT_EXPORTED':
        return 'Encrypted backup';
      case 'VAULT_IMPORTED':
        return 'Vault restore';
      case 'MASTER_PASSWORD_CHANGED':
        return 'Master password';
      default:
        final words = eventType
            .toLowerCase()
            .split('_')
            .where((w) => w.isNotEmpty)
            .toList();
        if (words.isEmpty) return 'Vault event';
        words[0] = '${words[0][0].toUpperCase()}${words[0].substring(1)}';
        return words.join(' ');
    }
  }

  IconData _eventIcon(String eventType) {
    if (eventType == 'UNLOCK_FAIL') return Icons.gpp_bad_outlined;
    if (eventType.contains('UNLOCK') || eventType.contains('LOCK')) {
      return Icons.lock_open_rounded;
    }
    if (eventType.contains('CHECKLIST')) return Icons.task_alt_rounded;
    if (eventType.contains('EXPORT') ||
        eventType.contains('IMPORT') ||
        eventType.contains('MASTER')) {
      return Icons.shield_outlined;
    }
    if (eventType.contains('DELETED')) return Icons.delete_outline_rounded;
    return Icons.key_outlined;
  }

  (String label, Color color) _statusMeta(String eventType) {
    if (eventType == 'UNLOCK_FAIL') {
      return ('Blocked', LockrColors.statusDanger);
    }
    if (eventType.contains('DELETED')) {
      return ('Removed', LockrColors.statusDanger);
    }
    if (eventType.contains('EXPORT') || eventType.contains('IMPORT')) {
      return ('Backup', LockrColors.orangeLight);
    }
    return ('Verified', LockrColors.statusSafe);
  }

  String _formatTimestamp(DateTime dt) {
    final now = DateTime.now();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final ss = dt.second.toString().padLeft(2, '0');
    final isToday =
        dt.year == now.year && dt.month == now.month && dt.day == now.day;
    if (isToday) return 'Today · $hh:$mm:$ss';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day} · $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(vaultSessionProvider).database;
    if (db == null) return const SizedBox.shrink();
    final isDesktop = MediaQuery.sizeOf(context).width >= 900;

    return StreamBuilder<List<ActivityLog>>(
      stream: db.watchRecentActivity(limit: 500),
      builder: (context, snap) {
        final allLogs = snap.data ?? const <ActivityLog>[];
        final rangeLogs = allLogs.where(_matchesRange).toList();
        final query = _searchCtrl.text.trim().toLowerCase();

        final logs = rangeLogs.where((log) {
          if (!_matchesCategory(log, _category)) return false;
          if (query.isNotEmpty) {
            final inDesc = log.description.toLowerCase().contains(query);
            final inType = log.eventType.toLowerCase().contains(query);
            final inLabel =
                _humanLabel(log.eventType).toLowerCase().contains(query);
            if (!inDesc && !inType && !inLabel) return false;
          }
          return true;
        }).toList();

        final unlocksCount = rangeLogs
            .where((l) => _matchesCategory(l, _LogCategoryFilter.unlocks))
            .length;
        final failedCount = rangeLogs
            .where((l) => _matchesCategory(l, _LogCategoryFilter.failed))
            .length;
        final changesCount = rangeLogs
            .where((l) => _matchesCategory(l, _LogCategoryFilter.changes))
            .length;
        final securityCount = rangeLogs
            .where((l) => _matchesCategory(l, _LogCategoryFilter.security))
            .length;

        final hasFilters = _category != _LogCategoryFilter.all ||
            _range != _LogRangeFilter.all ||
            query.isNotEmpty;

        return Padding(
          padding: EdgeInsets.fromLTRB(
            isDesktop ? 28 : 16,
            22,
            isDesktop ? 28 : 16,
            isDesktop ? 22 : 12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Unified Single-Row Top Bar (Title + Time Range Pill + Search Pill)
              Wrap(
                spacing: 14,
                runSpacing: 12,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Activity Log',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: LockrColors.pureWhite,
                              letterSpacing: -0.4,
                            ),
                          ),
                          if (hasFilters) ...[
                            const SizedBox(width: 10),
                            InkWell(
                              onTap: () {
                                _searchCtrl.clear();
                                setState(() {
                                  _category = _LogCategoryFilter.all;
                                  _range = _LogRangeFilter.all;
                                });
                              },
                              borderRadius: BorderRadius.circular(999),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: LockrColors.orange
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: LockrColors.orange
                                        .withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Text(
                                  'Reset ✕',
                                  style: LockrText.mono(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: LockrColors.orangeLight,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${allLogs.length} recorded events · encrypted local audit trail',
                        style: const TextStyle(
                          fontSize: 12,
                          color: LockrColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // Segmented Time Range Track
                      Container(
                        height: 40,
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: LockrColors.surface,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: LockrColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _RangePill(
                              label: 'All',
                              active: _range == _LogRangeFilter.all,
                              onTap: () =>
                                  setState(() => _range = _LogRangeFilter.all),
                            ),
                            _RangePill(
                              label: 'Today',
                              active: _range == _LogRangeFilter.today,
                              onTap: () => setState(
                                  () => _range = _LogRangeFilter.today),
                            ),
                            _RangePill(
                              label: '7d',
                              active: _range == _LogRangeFilter.week,
                              onTap: () =>
                                  setState(() => _range = _LogRangeFilter.week),
                            ),
                            _RangePill(
                              label: '30d',
                              active: _range == _LogRangeFilter.month,
                              onTap: () => setState(
                                  () => _range = _LogRangeFilter.month),
                            ),
                          ],
                        ),
                      ),
                      // Full-Pill Search Bar
                      SizedBox(
                        width: isDesktop ? 248 : 220,
                        height: 40,
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (_) => setState(() {}),
                          style: const TextStyle(
                            fontSize: 13,
                            color: LockrColors.pureWhite,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Search events...',
                            hintStyle: const TextStyle(
                              fontSize: 12.5,
                              color: LockrColors.textMuted,
                            ),
                            filled: true,
                            fillColor: LockrColors.surface,
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 17,
                              color: LockrColors.textSecondary,
                            ),
                            suffixIcon: _searchCtrl.text.isNotEmpty
                                ? IconButton(
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() {});
                                    },
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 15,
                                      color: LockrColors.textMuted,
                                    ),
                                  )
                                : null,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 0,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(999),
                              borderSide:
                                  const BorderSide(color: LockrColors.border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(999),
                              borderSide:
                                  const BorderSide(color: LockrColors.orange),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // 2. Unified Matte-Obsidian Audit Table Card
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: LockrColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: LockrColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Integrated Category Filter Header
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: LockrColors.surfaceSubtle,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: LockrColors.border),
                              ),
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _CategorySegment(
                                      label: 'All',
                                      count: rangeLogs.length,
                                      active:
                                          _category == _LogCategoryFilter.all,
                                      onTap: () => setState(() =>
                                          _category = _LogCategoryFilter.all),
                                    ),
                                    _CategorySegment(
                                      label: 'Unlocks',
                                      count: unlocksCount,
                                      active: _category ==
                                          _LogCategoryFilter.unlocks,
                                      onTap: () => setState(() => _category =
                                          _LogCategoryFilter.unlocks),
                                    ),
                                    _CategorySegment(
                                      label: 'Failed',
                                      count: failedCount,
                                      dotColor: failedCount > 0
                                          ? LockrColors.statusDanger
                                          : null,
                                      active: _category ==
                                          _LogCategoryFilter.failed,
                                      onTap: () => setState(() => _category =
                                          _LogCategoryFilter.failed),
                                    ),
                                    _CategorySegment(
                                      label: 'Changes',
                                      count: changesCount,
                                      active: _category ==
                                          _LogCategoryFilter.changes,
                                      onTap: () => setState(() => _category =
                                          _LogCategoryFilter.changes),
                                    ),
                                    _CategorySegment(
                                      label: 'Security',
                                      count: securityCount,
                                      active: _category ==
                                          _LogCategoryFilter.security,
                                      onTap: () => setState(() => _category =
                                          _LogCategoryFilter.security),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Text(
                              '${logs.length} ${logs.length == 1 ? 'event' : 'events'} shown',
                              style: LockrText.mono(
                                fontSize: 11,
                                color: LockrColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Pixel-Aligned Column Header Bar (Desktop)
                      if (MediaQuery.sizeOf(context).width >= 680)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: LockrColors.surfaceSubtle,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: LockrColors.border),
                            ),
                            child: Row(
                              children: [
                                const SizedBox(width: 44),
                                Expanded(
                                  child: Text(
                                    'EVENT',
                                    style: LockrText.mono(
                                      fontSize: 9.5,
                                      color: LockrColors.textMuted,
                                      letterSpacing: 0.9,
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 140,
                                  child: Text(
                                    'TIME',
                                    textAlign: TextAlign.right,
                                    style: LockrText.mono(
                                      fontSize: 9.5,
                                      color: LockrColors.textMuted,
                                      letterSpacing: 0.9,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                SizedBox(
                                  width: 108,
                                  child: Text(
                                    'STATUS',
                                    textAlign: TextAlign.right,
                                    style: LockrText.mono(
                                      fontSize: 9.5,
                                      color: LockrColors.textMuted,
                                      letterSpacing: 0.9,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        Divider(
                          height: 1,
                          color: LockrColors.border.withValues(alpha: 0.7),
                        ),

                      // Event Rows List
                      Expanded(
                        child: logs.isEmpty
                            ? const Center(
                                child: Padding(
                                  padding: EdgeInsets.all(28),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.history_toggle_off_rounded,
                                        size: 26,
                                        color: LockrColors.textMuted,
                                      ),
                                      SizedBox(height: 10),
                                      Text(
                                        'No matching security events',
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w500,
                                          color: LockrColors.pureWhite,
                                        ),
                                      ),
                                      SizedBox(height: 4),
                                      Text(
                                        'Try switching the time range or clearing active filters.',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: LockrColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 4,
                                ),
                                itemCount: logs.length,
                                separatorBuilder: (_, _) => Divider(
                                  height: 1,
                                  color: LockrColors.border
                                      .withValues(alpha: 0.45),
                                ),
                                itemBuilder: (context, idx) {
                                  final log = logs[idx];
                                  final isFail = log.eventType == 'UNLOCK_FAIL';
                                  final isCompact =
                                      MediaQuery.sizeOf(context).width < 680;
                                  final (statusText, statusColor) =
                                      _statusMeta(log.eventType);

                                  final statusPill = Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          statusColor.withValues(alpha: 0.13),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 5,
                                          height: 5,
                                          decoration: BoxDecoration(
                                            color: statusColor,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          statusText,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                            color: statusColor,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );

                                  final iconBadge = Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      color: isFail
                                          ? LockrColors.statusDanger
                                              .withValues(alpha: 0.14)
                                          : LockrColors.surfaceElevated,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: isFail
                                            ? LockrColors.statusDanger
                                                .withValues(alpha: 0.3)
                                            : LockrColors.border,
                                      ),
                                    ),
                                    child: Icon(
                                      _eventIcon(log.eventType),
                                      size: 15,
                                      color: isFail
                                          ? LockrColors.statusDanger
                                          : LockrColors.orangeLight,
                                    ),
                                  );

                                  if (isCompact) {
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          iconBadge,
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  log.description,
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w500,
                                                    color:
                                                        LockrColors.pureWhite,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Wrap(
                                                  spacing: 8,
                                                  runSpacing: 4,
                                                  crossAxisAlignment:
                                                      WrapCrossAlignment.center,
                                                  children: [
                                                    Text(
                                                      _humanLabel(
                                                          log.eventType),
                                                      style: const TextStyle(
                                                        fontSize: 11,
                                                        color: LockrColors
                                                            .textSecondary,
                                                      ),
                                                    ),
                                                    Text(
                                                      '·',
                                                      style: const TextStyle(
                                                        color: LockrColors
                                                            .textMuted,
                                                      ),
                                                    ),
                                                    Text(
                                                      _formatTimestamp(
                                                          log.createdAt),
                                                      style: LockrText.mono(
                                                        fontSize: 10.5,
                                                        color: LockrColors
                                                            .textMuted,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          statusPill,
                                        ],
                                      ),
                                    );
                                  }

                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 11,
                                    ),
                                    child: Row(
                                      children: [
                                        iconBadge,
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                log.description,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w500,
                                                  color: LockrColors.pureWhite,
                                                ),
                                              ),
                                              const SizedBox(height: 1),
                                              Text(
                                                _humanLabel(log.eventType),
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  color:
                                                      LockrColors.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        SizedBox(
                                          width: 140,
                                          child: Text(
                                            _formatTimestamp(log.createdAt),
                                            textAlign: TextAlign.right,
                                            style: LockrText.mono(
                                              fontSize: 11.5,
                                              color: LockrColors.textSecondary,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 16),
                                        SizedBox(
                                          width: 108,
                                          child: Align(
                                            alignment: Alignment.centerRight,
                                            child: statusPill,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RangePill extends StatelessWidget {
  const _RangePill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: active ? LockrColors.surfaceElevated : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? LockrColors.borderStrong : Colors.transparent,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            color: active ? LockrColors.pureWhite : LockrColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _CategorySegment extends StatelessWidget {
  const _CategorySegment({
    required this.label,
    required this.count,
    required this.active,
    required this.onTap,
    this.dotColor,
  });

  final String label;
  final int count;
  final bool active;
  final VoidCallback onTap;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: active ? LockrColors.surfaceElevated : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? LockrColors.borderStrong : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dotColor != null) ...[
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
                color:
                    active ? LockrColors.pureWhite : LockrColors.textSecondary,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '$count',
              style: LockrText.mono(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: active
                    ? LockrColors.orangeLight
                    : LockrColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
