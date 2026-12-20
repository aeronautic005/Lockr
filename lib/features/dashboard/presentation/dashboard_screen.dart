import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/shell/quick_search_dialog.dart';
import '../../../core/db/app_database.dart';
import '../../../core/security/clipboard_manager.dart';
import '../../../core/security/vault_session_controller.dart';
import '../../../core/theme/lockr_theme.dart';
import '../../vault/data/vault_repository.dart';
import '../../vault/presentation/credential_form_dialog.dart';
import '../../vault/presentation/vault_filter_provider.dart';

/// Finovo-inspired Black & Sunset Orange 3-Row Security Dashboard.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(vaultSessionProvider);
    final db = session.database;
    final header = session.header;
    final repo = ref.watch(vaultRepositoryProvider);

    if (db == null) {
      return const SizedBox.shrink();
    }

    return StreamBuilder<List<Credential>>(
      stream: db.watchActiveCredentials(),
      builder: (context, credSnap) {
        final creds = credSnap.data ?? const <Credential>[];
        return StreamBuilder<List<Category>>(
          stream: db.watchCategories(),
          builder: (context, catSnap) {
            final cats = catSnap.data ?? const <Category>[];
            return StreamBuilder<List<ChecklistItem>>(
              stream: db.watchChecklistItems(),
              builder: (context, checkSnap) {
                final checklist = checkSnap.data ?? const <ChecklistItem>[];
                return StreamBuilder<List<AwarenessTip>>(
                  stream: db.watchAwarenessTips(),
                  builder: (context, tipSnap) {
                    final tips = tipSnap.data ?? const <AwarenessTip>[];
                    return StreamBuilder<List<ActivityLog>>(
                      stream: db.watchRecentActivity(limit: 120),
                      builder: (context, logSnap) {
                        final logs = logSnap.data ?? const <ActivityLog>[];
                        return _FinovoDashboardBody(
                          credentials: creds,
                          categories: cats,
                          checklist: checklist,
                          tips: tips,
                          logs: logs,
                          vaultRepo: repo,
                          clipboardSeconds: header?.clipboardClearSeconds ?? 30,
                          onSelectAuditFilter: (filter) {
                            ref
                                .read(vaultFilterProvider.notifier)
                                .selectAuditFilter(filter);
                            context.go('/vault');
                          },
                          onOpenCredential: (id) {
                            ref.read(vaultFilterProvider.notifier)
                              ..resetAll()
                              ..selectCredential(id);
                            context.go('/vault');
                          },
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}

class _FinovoDashboardBody extends ConsumerStatefulWidget {
  const _FinovoDashboardBody({
    required this.credentials,
    required this.categories,
    required this.checklist,
    required this.tips,
    required this.logs,
    required this.vaultRepo,
    required this.clipboardSeconds,
    required this.onSelectAuditFilter,
    required this.onOpenCredential,
  });

  final List<Credential> credentials;
  final List<Category> categories;
  final List<ChecklistItem> checklist;
  final List<AwarenessTip> tips;
  final List<ActivityLog> logs;
  final VaultRepository? vaultRepo;
  final int clipboardSeconds;
  final ValueChanged<VaultAuditFilter> onSelectAuditFilter;
  final ValueChanged<String> onOpenCredential;

  @override
  ConsumerState<_FinovoDashboardBody> createState() =>
      _FinovoDashboardBodyState();
}

class _FinovoDashboardBodyState extends ConsumerState<_FinovoDashboardBody> {
  String? _selectedQuickCredId;
  bool _justCopiedQuick = false;
  bool _justCopiedQuickUser = false;
  Timer? _copiedTimer;
  Timer? _copiedUserTimer;
  int _activityFilter = 0; // 0=All, 1=Unlocks, 2=Changes, 3=Failed

  @override
  void dispose() {
    _copiedTimer?.cancel();
    _copiedUserTimer?.cancel();
    super.dispose();
  }

  Future<void> _openAddCredentialDialog() async {
    final repo = widget.vaultRepo;
    if (repo == null) return;
    final draft = await showDialog<CredentialDraft>(
      context: context,
      builder: (_) => CredentialFormDialog(categories: widget.categories),
    );
    if (draft == null) return;
    await repo.createCredential(draft);
  }

  Future<void> _copyQuickCredential(Credential cred) async {
    final repo = widget.vaultRepo;
    if (repo == null) return;
    final clear = await repo.decryptPassword(cred);
    await ref.read(clipboardManagerProvider.notifier).copySensitive(
          clear,
          label: '${cred.title} password',
          clearAfterSeconds: widget.clipboardSeconds,
        );
    _copiedTimer?.cancel();
    if (mounted) {
      setState(() => _justCopiedQuick = true);
      _copiedTimer = Timer(const Duration(milliseconds: 1600), () {
        if (mounted) setState(() => _justCopiedQuick = false);
      });
    }
  }

  Future<void> _copyQuickUsername(Credential cred) async {
    await ref.read(clipboardManagerProvider.notifier).copySensitive(
          cred.username,
          label: '${cred.title} username',
          clearAfterSeconds: widget.clipboardSeconds,
        );
    _copiedUserTimer?.cancel();
    if (mounted) {
      setState(() => _justCopiedQuickUser = true);
      _copiedUserTimer = Timer(const Duration(milliseconds: 1600), () {
        if (mounted) setState(() => _justCopiedQuickUser = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final creds = widget.credentials;
    final categories = widget.categories;
    final checklist = widget.checklist;
    final tips = widget.tips;
    final logs = widget.logs;
    final totalAccounts = creds.length;

    final strongCount = creds.where((c) => c.strengthScore >= 70).length;
    final fairCount = creds
        .where((c) => c.strengthScore >= 50 && c.strengthScore < 70)
        .length;
    final weakCount = creds.where((c) => c.strengthScore < 50).length;

    final no2faCount = creds.where((c) => !c.has2faEnabled).length;
    final agedCutoff = DateTime.now().subtract(const Duration(days: 180));
    final agedCount =
        creds.where((c) => c.passwordUpdatedAt.isBefore(agedCutoff)).length;

    final fpCounts = <String, int>{};
    for (final c in creds) {
      final fp = c.passwordHashFingerprint;
      if (fp != null && fp.isNotEmpty) {
        fpCounts[fp] = (fpCounts[fp] ?? 0) + 1;
      }
    }
    final reusedCount = creds
        .where((c) => (fpCounts[c.passwordHashFingerprint] ?? 0) > 1)
        .length;

    final completedChecklist = checklist.where((c) => c.isCompleted).length;
    final totalChecklist = checklist.length;
    final checklistRatio =
        totalChecklist == 0 ? 0.0 : completedChecklist / totalChecklist;

    final avgStrength = totalAccounts == 0
        ? 0.0
        : creds.map((c) => c.strengthScore).fold<int>(0, (a, b) => a + b) /
            totalAccounts;

    final int score;
    if (totalAccounts == 0) {
      score = 0;
    } else {
      final uniqueRatio = (totalAccounts - reusedCount) / totalAccounts;
      final freshRatio = (totalAccounts - agedCount) / totalAccounts;
      final twoFaRatio = (totalAccounts - no2faCount) / totalAccounts;
      score = ((avgStrength * 0.40) +
              (uniqueRatio * 100 * 0.25) +
              (((freshRatio + twoFaRatio) / 2) * 100 * 0.15) +
              (checklistRatio * 100 * 0.20))
          .round()
          .clamp(0, 100);
    }

    final twoFaPct = totalAccounts == 0
        ? 0
        : (((totalAccounts - no2faCount) / totalAccounts) * 100).round();

    // 7-day stacked capsule activity breakdown (Unlocks vs Changes)
    final now = DateTime.now();
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final dayLabels = <String>[];
    final dayUnlockCounts = <int>[];
    final dayChangeCounts = <int>[];
    for (var offset = 6; offset >= 0; offset--) {
      final d = now.subtract(Duration(days: offset));
      dayLabels.add(weekdays[d.weekday - 1]);
      final dayLogs = logs.where((l) =>
          l.createdAt.year == d.year &&
          l.createdAt.month == d.month &&
          l.createdAt.day == d.day);
      dayUnlockCounts.add(
        dayLogs
            .where((l) =>
                l.eventType == 'UNLOCK_SUCCESS' ||
                l.eventType == 'VAULT_LOCKED')
            .length,
      );
      dayChangeCounts.add(
        dayLogs
            .where((l) =>
                l.eventType != 'UNLOCK_SUCCESS' &&
                l.eventType != 'VAULT_LOCKED')
            .length,
      );
    }

    // Category distribution for Donut Chart
    final catMap = {for (final c in categories) c.id: c.name};
    final catCounts = <String, int>{};
    for (final c in creds) {
      final name = catMap[c.categoryId] ?? 'Other';
      catCounts[name] = (catCounts[name] ?? 0) + 1;
    }
    final sortedCats = catCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    // Quick Copy accounts (top 5, favorites first)
    final quickAccounts = ([...creds]..sort((a, b) {
          if (a.isFavorite != b.isFavorite) return a.isFavorite ? -1 : 1;
          return b.updatedAt.compareTo(a.updatedAt);
        }))
        .take(5)
        .toList();
    Credential? selectedQuick;
    if (quickAccounts.isNotEmpty) {
      selectedQuick = quickAccounts
              .where((c) => c.id == _selectedQuickCredId)
              .firstOrNull ??
          quickAccounts.first;
    }

    // Contextual awareness tip for the radiant orange Vault Card
    AwarenessTip? featuredTip;
    if (reusedCount > 0) {
      featuredTip =
          tips.where((t) => t.id == 'tip-credential-stuffing').firstOrNull;
    } else if (weakCount > 0) {
      featuredTip = tips.where((t) => t.id == 'tip-passphrases').firstOrNull;
    } else if (no2faCount > 0 && totalAccounts > 0) {
      featuredTip = tips.where((t) => t.id == 'tip-2fa-hierarchy').firstOrNull;
    }
    featuredTip ??= tips.where((t) => !t.isRead).firstOrNull ??
        (tips.isNotEmpty ? tips.first : null);

    // Filtered recent activities for Row 3 table
    final filteredLogs = logs.where((l) {
      if (_activityFilter == 1) {
        return l.eventType == 'UNLOCK_SUCCESS' || l.eventType == 'VAULT_LOCKED';
      }
      if (_activityFilter == 2) {
        return l.eventType.startsWith('ITEM_') ||
            l.eventType == 'PASSWORD_UPDATED';
      }
      if (_activityFilter == 3) {
        return l.eventType == 'UNLOCK_FAIL';
      }
      return true;
    }).take(5).toList();

    final issuesTotal = weakCount + reusedCount;
    final greetingSub = totalAccounts == 0
        ? 'Your encrypted vault is initialized. Add your first account to begin.'
        : issuesTotal > 0
            ? 'Your vault score is $score/100 · $issuesTotal ${issuesTotal == 1 ? 'credential needs' : 'credentials need'} attention.'
            : 'Your vault score is $score/100 · Zero weak or reused passwords detected.';

    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final todayStr = '${now.day} ${months[now.month - 1]} ${now.year}';
    final greeting = now.hour < 12
        ? 'Good morning'
        : now.hour < 18
            ? 'Good afternoon'
            : 'Good evening';
    final hasAlerts = weakCount > 0 || reusedCount > 0 || no2faCount > 0;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(26, 22, 26, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Finovo Greeting + Full-Pill Capsule Utility Bar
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
                    greeting,
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w600,
                      color: LockrColors.pureWhite,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    greetingSub,
                    style: const TextStyle(
                      fontSize: 13,
                      color: LockrColors.textSecondary,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  // 1. Full-Pill Search Capsule
                  InkWell(
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (_) => const QuickSearchDialog(),
                    ),
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      width: 256,
                      padding: const EdgeInsets.fromLTRB(14, 9, 9, 9),
                      decoration: BoxDecoration(
                        color: LockrColors.surface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: LockrColors.border),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.search_rounded,
                            size: 16,
                            color: LockrColors.textMuted,
                          ),
                          const SizedBox(width: 9),
                          const Expanded(
                            child: Text(
                              'Search accounts, tags, tips',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: LockrColors.textMuted,
                              ),
                            ),
                          ),
                          Container(
                            width: 22,
                            height: 22,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(
                              color: LockrColors.surfaceElevated,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              '/',
                              style: LockrText.mono(
                                fontSize: 10.5,
                                color: LockrColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // 2. Full-Pill Date Capsule
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: LockrColors.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: LockrColors.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.calendar_today_outlined,
                          size: 13.5,
                          color: LockrColors.textSecondary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          todayStr,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: LockrColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 3. Circular Notification Bell Pill with Orange Alert Dot
                  Tooltip(
                    message: hasAlerts
                        ? 'View security alerts & activity log'
                        : 'Security activity log',
                    child: InkWell(
                      onTap: () => context.go('/logs'),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: LockrColors.surface,
                          shape: BoxShape.circle,
                          border: Border.all(color: LockrColors.border),
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            const Icon(
                              Icons.notifications_none_rounded,
                              size: 19,
                              color: LockrColors.textPrimary,
                            ),
                            if (hasAlerts)
                              Positioned(
                                top: 9,
                                right: 10,
                                child: Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: LockrColors.orange,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: LockrColors.surface,
                                      width: 1.2,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // 4. Full-Pill Profile / Vault Capsule with Glowing Orange Avatar
                  PopupMenuButton<String>(
                    tooltip: 'Vault options',
                    color: LockrColors.surfaceElevated,
                    offset: const Offset(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: const BorderSide(color: LockrColors.borderStrong),
                    ),
                    onSelected: (value) {
                      if (value == 'settings') {
                        context.go('/settings');
                      } else if (value == 'lock') {
                        ref.read(vaultSessionProvider.notifier).lockVault();
                      }
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: 'settings',
                        child: Row(
                          children: [
                            Icon(Icons.settings_outlined, size: 16),
                            SizedBox(width: 10),
                            Text('Vault Settings', style: TextStyle(fontSize: 13)),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'lock',
                        child: Row(
                          children: [
                            Icon(
                              Icons.lock_outline,
                              size: 16,
                              color: LockrColors.orangeLight,
                            ),
                            SizedBox(width: 10),
                            Text('Lock Vault Now', style: TextStyle(fontSize: 13)),
                          ],
                        ),
                      ),
                    ],
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(5, 4, 12, 4),
                      decoration: BoxDecoration(
                        color: LockrColors.surface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: LockrColors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(
                              gradient: LockrColors.orangeGradient,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              'LK',
                              style: LockrText.mono(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: LockrColors.warmStoneDark,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Personal Vault',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: LockrColors.pureWhite,
                                  height: 1.15,
                                ),
                              ),
                              Text(
                                'Zero-Knowledge',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: LockrColors.textSecondary,
                                  height: 1.15,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 8),
                          const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 16,
                            color: LockrColors.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Finovo 3-Row Responsive Bento Grid
          LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = constraints.maxWidth >= 980;

              final scoreHero = _FinovoScoreHeroCard(
                score: score,
                totalAccounts: totalAccounts,
                strongCount: strongCount,
                fairCount: fairCount,
                weakCount: weakCount,
                onAddAccount: _openAddCredentialDialog,
                onViewAllVault: () => context.go('/vault'),
                onGenerate: () => context.go('/generator'),
                onAuditWeak: () {
                  if (weakCount > 0) {
                    widget.onSelectAuditFilter(VaultAuditFilter.weak);
                  } else if (reusedCount > 0) {
                    widget.onSelectAuditFilter(VaultAuditFilter.reused);
                  } else {
                    context.go('/hub');
                  }
                },
                onOpenSettings: () => context.go('/settings'),
                onOpenHub: () => context.go('/hub'),
                onLockVault: () =>
                    ref.read(vaultSessionProvider.notifier).lockVault(),
              );

              final kpiQuad = _FinovoKpiQuad(
                totalAccounts: totalAccounts,
                weakCount: weakCount,
                twoFaPct: twoFaPct,
                protected2faCount: totalAccounts - no2faCount,
                reusedCount: reusedCount,
                expandVertically: isDesktop,
                onTapAccounts: () => context.go('/vault'),
                onTapWeak: () =>
                    widget.onSelectAuditFilter(VaultAuditFilter.weak),
                onTapNo2fa: () =>
                    widget.onSelectAuditFilter(VaultAuditFilter.missing2fa),
                onTapReused: () =>
                    widget.onSelectAuditFilter(VaultAuditFilter.reused),
              );

              final capsuleChart = _FinovoActivityCapsuleChart(
                dayLabels: dayLabels,
                unlockCounts: dayUnlockCounts,
                changeCounts: dayChangeCounts,
                totalEvents: logs.length,
              );

              final donutCard = _FinovoCategoryDonutCard(
                totalAccounts: totalAccounts,
                sortedCategories: sortedCats,
                categoryIdsByName: {
                  for (final c in categories) c.name: c.id,
                },
                onSelectCategory: (catId) {
                  ref
                      .read(vaultFilterProvider.notifier)
                      .selectCategory(catId);
                  context.go('/vault');
                },
              );

              final checklistCard = _FinovoChecklistProgressCard(
                checklist: checklist,
                onOpenHub: () => context.go('/hub'),
              );

              final quickCopyCard = _FinovoQuickCopyCard(
                accounts: quickAccounts,
                selected: selectedQuick,
                justCopied: _justCopiedQuick,
                justCopiedUsername: _justCopiedQuickUser,
                onSelect: (c) => setState(() {
                  _selectedQuickCredId = c.id;
                  _justCopiedQuick = false;
                  _justCopiedQuickUser = false;
                }),
                onCopy: selectedQuick == null
                    ? null
                    : () => _copyQuickCredential(selectedQuick!),
                onCopyUsername: selectedQuick == null
                    ? null
                    : () => _copyQuickUsername(selectedQuick!),
                onAddAccount: _openAddCredentialDialog,
                onOpenAll: () => context.go('/vault'),
              );

              final activityTable = _FinovoActivityTableCard(
                logs: filteredLogs,
                totalCount: logs.length,
                activeFilter: _activityFilter,
                onFilterChanged: (f) => setState(() => _activityFilter = f),
                onViewAll: () => context.go('/logs'),
              );

              final orangeVaultCard = _FinovoRadiantVaultCard(
                tip: featuredTip,
                agedCount: agedCount,
                onOpenHub: () => context.go('/hub'),
              );

              final tickMeterCard = _FinovoScoreTickMeterCard(
                score: score,
                completedChecklist: completedChecklist,
                totalChecklist: totalChecklist,
              );

              if (isDesktop) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ROW 1 (5 : 3 : 4)
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: 5, child: scoreHero),
                          const SizedBox(width: 16),
                          Expanded(flex: 3, child: kpiQuad),
                          const SizedBox(width: 16),
                          Expanded(flex: 4, child: capsuleChart),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ROW 2 (4 : 4 : 4)
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: 4, child: donutCard),
                          const SizedBox(width: 16),
                          Expanded(flex: 4, child: checklistCard),
                          const SizedBox(width: 16),
                          Expanded(flex: 4, child: quickCopyCard),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // ROW 3 (8 : 4)
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: 8, child: activityTable),
                          const SizedBox(width: 16),
                          Expanded(
                            flex: 4,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(child: orangeVaultCard),
                                const SizedBox(height: 16),
                                tickMeterCard,
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  scoreHero,
                  const SizedBox(height: 14),
                  kpiQuad,
                  const SizedBox(height: 14),
                  capsuleChart,
                  const SizedBox(height: 14),
                  donutCard,
                  const SizedBox(height: 14),
                  checklistCard,
                  const SizedBox(height: 14),
                  quickCopyCard,
                  const SizedBox(height: 14),
                  orangeVaultCard,
                  const SizedBox(height: 14),
                  tickMeterCard,
                  const SizedBox(height: 14),
                  activityTable,
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

BoxDecoration _finovoCard() => BoxDecoration(
      color: LockrColors.surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: LockrColors.border),
    );

/// ROW 1 LEFT: Exact 1-to-1 match to Finovo's "Total balance" hero card.
class _FinovoScoreHeroCard extends StatefulWidget {
  const _FinovoScoreHeroCard({
    required this.score,
    required this.totalAccounts,
    required this.strongCount,
    required this.fairCount,
    required this.weakCount,
    required this.onAddAccount,
    required this.onViewAllVault,
    required this.onGenerate,
    required this.onAuditWeak,
    required this.onOpenSettings,
    required this.onOpenHub,
    required this.onLockVault,
  });

  final int score;
  final int totalAccounts;
  final int strongCount;
  final int fairCount;
  final int weakCount;
  final VoidCallback onAddAccount;
  final VoidCallback onViewAllVault;
  final VoidCallback onGenerate;
  final VoidCallback onAuditWeak;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenHub;
  final VoidCallback onLockVault;

  @override
  State<_FinovoScoreHeroCard> createState() => _FinovoScoreHeroCardState();
}

class _FinovoScoreHeroCardState extends State<_FinovoScoreHeroCard> {
  bool _hideScore = false;

  @override
  Widget build(BuildContext context) {
    final score = widget.score;
    final totalAccounts = widget.totalAccounts;
    final badgeColor = score >= 80
        ? LockrColors.statusSafe
        : score >= 50
            ? LockrColors.orangeLight
            : LockrColors.statusDanger;
    final badgeText = score >= 80
        ? 'STRONG'
        : score >= 50
            ? 'FAIR'
            : 'AT RISK';

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: _finovoCard(),
        child: Stack(
          children: [
            // Smooth top-right warm sunset ambient wash
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0.95, -0.92),
                      radius: 1.35,
                      colors: [
                        const Color(0xFFFF8844).withValues(alpha: 0.32),
                        const Color(0xFFC44D18).withValues(alpha: 0.15),
                        const Color(0xFF4A200E).withValues(alpha: 0.06),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.34, 0.65, 1.0],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Top Row: "Security Score 👁" + Local Vault status pill
                  Row(
                    children: [
                      const Text(
                        'Security Score',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: LockrColors.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => setState(() => _hideScore = !_hideScore),
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: Icon(
                            _hideScore
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            size: 15,
                            color: LockrColors.textSecondary,
                          ),
                        ),
                      ),
                      const Spacer(),
                      InkWell(
                        onTap: widget.onViewAllVault,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(6, 4, 11, 4),
                          decoration: BoxDecoration(
                            color: LockrColors.pureWhite.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color:
                                  LockrColors.pureWhite.withValues(alpha: 0.1),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 18,
                                height: 18,
                                decoration: const BoxDecoration(
                                  gradient: LockrColors.orangeGradient,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.shield_outlined,
                                  size: 10,
                                  color: LockrColors.warmStoneDark,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Text(
                                'AES-256',
                                style: LockrText.mono(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: LockrColors.pureWhite,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Middle Row: Crisp Integer Score + Upward Area-Fill Orange Sparkline
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  _hideScore
                                      ? '••'
                                      : (totalAccounts == 0 ? '—' : '$score'),
                                  style: const TextStyle(
                                    fontSize: 46,
                                    fontWeight: FontWeight.w700,
                                    color: LockrColors.pureWhite,
                                    letterSpacing: -1.5,
                                    height: 1.0,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '/ 100',
                                  style: LockrText.mono(
                                    fontSize: 15,
                                    color: LockrColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: badgeColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 5,
                                        height: 5,
                                        decoration: BoxDecoration(
                                          color: badgeColor,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        badgeText,
                                        style: LockrText.mono(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                          color: badgeColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 9),
                                Flexible(
                                  child: Text(
                                    '$totalAccounts encrypted ${totalAccounts == 1 ? 'account' : 'accounts'} protected',
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: LockrColors.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 146,
                        height: 64,
                        child: CustomPaint(
                          painter: _OrangeMiniSparklinePainter(score: score),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // 4-Button Action Row (uniform 38px height, crisp 10px radius)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      InkWell(
                        onTap: widget.onAddAccount,
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          height: 38,
                          padding: const EdgeInsets.symmetric(horizontal: 15),
                          decoration: BoxDecoration(
                            gradient: LockrColors.orangeButtonGradient,
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color:
                                    LockrColors.orange.withValues(alpha: 0.28),
                                blurRadius: 12,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.add_rounded,
                                size: 16,
                                color: LockrColors.warmStoneDark,
                              ),
                              SizedBox(width: 5),
                              Text(
                                'Add Login',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: LockrColors.warmStoneDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      _DarkMiniActionBtn(
                        icon: Icons.auto_awesome_outlined,
                        label: 'Generate',
                        onTap: widget.onGenerate,
                      ),
                      _DarkMiniActionBtn(
                        icon: Icons.shield_outlined,
                        label: 'Audit',
                        onTap: widget.onAuditWeak,
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'More vault actions',
                        color: LockrColors.surfaceElevated,
                        offset: const Offset(0, 44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: const BorderSide(
                            color: LockrColors.borderStrong,
                          ),
                        ),
                        onSelected: (value) {
                          if (value == 'backup' || value == 'csv') {
                            widget.onOpenSettings();
                          } else if (value == 'hub') {
                            widget.onOpenHub();
                          } else if (value == 'lock') {
                            widget.onLockVault();
                          }
                        },
                        itemBuilder: (context) => const [
                          PopupMenuItem(
                            value: 'backup',
                            child: Row(
                              children: [
                                Icon(Icons.download_outlined, size: 16),
                                SizedBox(width: 10),
                                Text(
                                  'Export .lockr Backup',
                                  style: TextStyle(fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'csv',
                            child: Row(
                              children: [
                                Icon(Icons.table_chart_outlined, size: 16),
                                SizedBox(width: 10),
                                Text(
                                  'Import CSV',
                                  style: TextStyle(fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'hub',
                            child: Row(
                              children: [
                                Icon(Icons.verified_user_outlined, size: 16),
                                SizedBox(width: 10),
                                Text(
                                  'Security Checklist',
                                  style: TextStyle(fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuDivider(),
                          PopupMenuItem(
                            value: 'lock',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.lock_outline,
                                  size: 16,
                                  color: LockrColors.orangeLight,
                                ),
                                SizedBox(width: 10),
                                Text(
                                  'Lock Vault Now',
                                  style: TextStyle(fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                        ],
                        child: Container(
                          width: 38,
                          height: 38,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color:
                                LockrColors.pureWhite.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color:
                                  LockrColors.pureWhite.withValues(alpha: 0.09),
                            ),
                          ),
                          child: const Icon(
                            Icons.more_horiz_rounded,
                            size: 18,
                            color: LockrColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Sub-header: "Vault Tiers" ... "View all ›"
                  Row(
                    children: [
                      const Text(
                        'Vault Tiers',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: LockrColors.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      InkWell(
                        onTap: widget.onViewAllVault,
                        borderRadius: BorderRadius.circular(6),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          child: Text(
                            'View all ›',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: LockrColors.orangeLight,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // 3 Individual Translucent Dark Glass Tier Cards
                  Row(
                    children: [
                      Expanded(
                        child: _MiniTierBox(
                          label: 'Strong',
                          statusText: 'Safe',
                          count: widget.strongCount,
                          total: totalAccounts,
                          dotColor: LockrColors.statusSafe,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _MiniTierBox(
                          label: 'Fair',
                          statusText: 'Review',
                          count: widget.fairCount,
                          total: totalAccounts,
                          dotColor: LockrColors.orangeLight,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _MiniTierBox(
                          label: 'Weak',
                          statusText: widget.weakCount > 0 ? 'Fix' : 'Clear',
                          count: widget.weakCount,
                          total: totalAccounts,
                          dotColor: widget.weakCount > 0
                              ? LockrColors.statusDanger
                              : LockrColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DarkMiniActionBtn extends StatelessWidget {
  const _DarkMiniActionBtn({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 13),
        decoration: BoxDecoration(
          color: LockrColors.pureWhite.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: LockrColors.pureWhite.withValues(alpha: 0.09),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: LockrColors.textPrimary),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: LockrColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniTierBox extends StatelessWidget {
  const _MiniTierBox({
    required this.label,
    required this.statusText,
    required this.count,
    required this.total,
    required this.dotColor,
  });

  final String label;
  final String statusText;
  final int count;
  final int total;
  final Color dotColor;

  @override
  Widget build(BuildContext context) {
    final ratio = total == 0 ? 0.0 : (count / total).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 10),
      decoration: BoxDecoration(
        color: LockrColors.surfaceSubtle.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: LockrColors.pureWhite.withValues(alpha: 0.07),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: LockrColors.pureWhite,
                  ),
                ),
              ),
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                statusText,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: dotColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '$count',
                style: LockrText.mono(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: LockrColors.pureWhite,
                  height: 1.0,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                count == 1 ? 'account' : 'accounts',
                style: const TextStyle(
                  fontSize: 11,
                  color: LockrColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 2.5,
              backgroundColor: LockrColors.pureWhite.withValues(alpha: 0.07),
              color: dotColor,
            ),
          ),
        ],
      ),
    );
  }
}

/// ROW 1 CENTER: Finovo 2x2 KPI Quad in uniform matte obsidian dark.
class _FinovoKpiQuad extends StatelessWidget {
  const _FinovoKpiQuad({
    required this.totalAccounts,
    required this.weakCount,
    required this.twoFaPct,
    required this.protected2faCount,
    required this.reusedCount,
    required this.expandVertically,
    required this.onTapAccounts,
    required this.onTapWeak,
    required this.onTapNo2fa,
    required this.onTapReused,
  });

  final int totalAccounts;
  final int weakCount;
  final int twoFaPct;
  final int protected2faCount;
  final int reusedCount;
  final bool expandVertically;
  final VoidCallback onTapAccounts;
  final VoidCallback onTapWeak;
  final VoidCallback onTapNo2fa;
  final VoidCallback onTapReused;

  @override
  Widget build(BuildContext context) {
    final topRow = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: _DarkKpiCell(
            icon: Icons.key_outlined,
            label: 'Total accounts',
            value: '$totalAccounts',
            subtitle: 'Encrypted locally',
            badge: 'ACTIVE',
            badgeColor: LockrColors.orangeLight,
            onTap: onTapAccounts,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _DarkKpiCell(
            icon: Icons.warning_amber_rounded,
            label: 'Weak logins',
            value: '$weakCount',
            subtitle: weakCount == 0 ? 'All strong' : 'Score under 50',
            badge: weakCount > 0 ? 'FIX' : 'OK',
            badgeColor: weakCount > 0
                ? LockrColors.statusDanger
                : LockrColors.statusSafe,
            onTap: onTapWeak,
          ),
        ),
      ],
    );

    final bottomRow = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: _DarkKpiCell(
            icon: Icons.verified_user_outlined,
            label: '2FA coverage',
            value: '$twoFaPct%',
            subtitle: '$protected2faCount of $totalAccounts protected',
            badge: twoFaPct >= 75 ? 'GOOD' : 'LOW',
            badgeColor: twoFaPct >= 75
                ? LockrColors.statusSafe
                : LockrColors.statusWarning,
            onTap: onTapNo2fa,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _DarkKpiCell(
            icon: Icons.content_copy_rounded,
            label: 'Reused',
            value: '$reusedCount',
            subtitle: reusedCount == 0 ? 'All unique' : 'Duplicates found',
            badge: reusedCount == 0 ? 'SAFE' : 'RISK',
            badgeColor: reusedCount == 0
                ? LockrColors.statusSafe
                : LockrColors.statusDanger,
            onTap: onTapReused,
          ),
        ),
      ],
    );

    return Column(
      mainAxisSize: expandVertically ? MainAxisSize.max : MainAxisSize.min,
      children: [
        if (expandVertically)
          Expanded(child: topRow)
        else
          SizedBox(height: 148, child: topRow),
        const SizedBox(height: 12),
        if (expandVertically)
          Expanded(child: bottomRow)
        else
          SizedBox(height: 148, child: bottomRow),
      ],
    );
  }
}

class _DarkKpiCell extends StatelessWidget {
  const _DarkKpiCell({
    required this.icon,
    required this.label,
    required this.value,
    required this.subtitle,
    required this.badge,
    required this.badgeColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final String subtitle;
  final String badge;
  final Color badgeColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: _finovoCard(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: LockrColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: LockrColors.border),
                  ),
                  child: Icon(icon, size: 15, color: LockrColors.orangeLight),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badge,
                    style: LockrText.mono(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: badgeColor,
                    ),
                  ),
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    color: LockrColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: LockrText.mono(
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    color: LockrColors.pureWhite,
                    height: 1.0,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: LockrColors.textMuted,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// ROW 1 RIGHT: Finovo "Total income" stacked orange & white capsule bar chart
/// with Y-axis ticks, full-height bars, and interactive day tooltip.
class _FinovoActivityCapsuleChart extends StatefulWidget {
  const _FinovoActivityCapsuleChart({
    required this.dayLabels,
    required this.unlockCounts,
    required this.changeCounts,
    required this.totalEvents,
  });

  final List<String> dayLabels;
  final List<int> unlockCounts;
  final List<int> changeCounts;
  final int totalEvents;

  @override
  State<_FinovoActivityCapsuleChart> createState() =>
      _FinovoActivityCapsuleChartState();
}

class _FinovoActivityCapsuleChartState
    extends State<_FinovoActivityCapsuleChart> {
  int? _selectedDayIndex;

  @override
  Widget build(BuildContext context) {
    final dayCount = widget.dayLabels.length;
    final activeIdx = (_selectedDayIndex ?? (dayCount - 1)).clamp(0, dayCount - 1);

    var maxDay = 1;
    for (var i = 0; i < dayCount; i++) {
      final sum = widget.unlockCounts[i] + widget.changeCounts[i];
      if (sum > maxDay) maxDay = sum;
    }
    // Round Y-axis top cleanly (at least 4, even number)
    final yMax = maxDay < 4 ? 4 : (maxDay.isOdd ? maxDay + 1 : maxDay);
    final yMid = yMax ~/ 2;

    final selLabel = widget.dayLabels[activeIdx];
    final selUnlocks = widget.unlockCounts[activeIdx];
    final selChanges = widget.changeCounts[activeIdx];

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: _finovoCard(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Crisp 2-Line Header matching Accounts by Category balance
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Text(
                    'Vault Activity',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: LockrColors.pureWhite,
                    ),
                  ),
                  const Spacer(),
                  const _LegendDot(color: LockrColors.orange, label: 'Changes'),
                  const SizedBox(width: 12),
                  const _LegendDot(
                    color: LockrColors.pureWhite,
                    label: 'Unlocks',
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    '${widget.totalEvents}',
                    style: LockrText.mono(
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                      color: LockrColors.pureWhite,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'events · 7d',
                    style: TextStyle(
                      fontSize: 12,
                      color: LockrColors.textSecondary,
                    ),
                  ),
                  const Spacer(),
                  // Clean color-coded day pill (no cryptic abbreviations)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: LockrColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: LockrColors.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          selLabel,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: LockrColors.pureWhite,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: LockrColors.orange,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '$selChanges',
                          style: LockrText.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: LockrColors.pureWhite,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: LockrColors.pureWhite,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '$selUnlocks',
                          style: LockrText.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: LockrColors.pureWhite,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Full-Height 7-Day Stacked Capsule Chart with Accurate Y-Axis Scale
          SizedBox(
            height: 172,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Y-Axis Scale Column
                Padding(
                  padding: const EdgeInsets.only(bottom: 24, right: 10),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '$yMax',
                        style: LockrText.mono(
                          fontSize: 10,
                          color: LockrColors.textMuted,
                        ),
                      ),
                      Text(
                        '$yMid',
                        style: LockrText.mono(
                          fontSize: 10,
                          color: LockrColors.textMuted,
                        ),
                      ),
                      Text(
                        '0',
                        style: LockrText.mono(
                          fontSize: 10,
                          color: LockrColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),

                // Chart Grid + Interactive Capsule Columns
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        bottom: 24,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: List.generate(
                            3,
                            (_) => Divider(
                              height: 1,
                              color: LockrColors.border.withValues(alpha: 0.65),
                            ),
                          ),
                        ),
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: List.generate(dayCount, (i) {
                          final isSelected = i == activeIdx;
                          final unlocks = widget.unlockCounts[i];
                          final changes = widget.changeCounts[i];
                          final total = unlocks + changes;
                          const maxBarSpace = 138.0;

                          double changeH = 0;
                          double unlockH = 0;
                          if (total > 0) {
                            final totalH = ((total / yMax) * maxBarSpace)
                                .clamp(18.0, maxBarSpace);
                            if (changes > 0 && unlocks > 0) {
                              final stackedH = totalH < 24.0 ? 24.0 : totalH;
                              final maxChangeH = stackedH - 14.0;
                              changeH = ((changes / total) * (stackedH - 4))
                                  .clamp(10.0, maxChangeH);
                              unlockH = (stackedH - 4 - changeH)
                                  .clamp(10.0, maxBarSpace);
                            } else if (changes > 0) {
                              changeH = totalH;
                            } else {
                              unlockH = totalH;
                            }
                          }

                          return Expanded(
                            child: InkWell(
                              onTap: () =>
                                  setState(() => _selectedDayIndex = i),
                              borderRadius: BorderRadius.circular(8),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  if (total == 0)
                                    Container(
                                      width: 16,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? LockrColors.orange
                                                .withValues(alpha: 0.5)
                                            : LockrColors.border,
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                    )
                                  else ...[
                                    if (changeH > 0)
                                      Container(
                                        width: 18,
                                        height: changeH,
                                        decoration: BoxDecoration(
                                          gradient: isSelected
                                              ? LockrColors.orangeGradient
                                              : null,
                                          color: isSelected
                                              ? null
                                              : LockrColors.orange
                                                  .withValues(alpha: 0.36),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          boxShadow: isSelected
                                              ? [
                                                  BoxShadow(
                                                    color: LockrColors.orange
                                                        .withValues(alpha: 0.35),
                                                    blurRadius: 10,
                                                  ),
                                                ]
                                              : null,
                                        ),
                                      ),
                                    if (changeH > 0 && unlockH > 0)
                                      const SizedBox(height: 4),
                                    if (unlockH > 0)
                                      Container(
                                        width: 18,
                                        height: unlockH,
                                        decoration: BoxDecoration(
                                          color: isSelected
                                              ? LockrColors.pureWhite
                                              : LockrColors.borderStrong,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                      ),
                                  ],
                                  const SizedBox(height: 10),
                                  Text(
                                    widget.dayLabels[i],
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w400,
                                      color: isSelected
                                          ? LockrColors.pureWhite
                                          : LockrColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: LockrColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

/// ROW 2 LEFT: Finovo "Spending by category" -> "Accounts by Category" Donut Chart.
class _FinovoCategoryDonutCard extends StatelessWidget {
  const _FinovoCategoryDonutCard({
    required this.totalAccounts,
    required this.sortedCategories,
    required this.categoryIdsByName,
    required this.onSelectCategory,
  });

  final int totalAccounts;
  final List<MapEntry<String, int>> sortedCategories;
  final Map<String, String> categoryIdsByName;
  final ValueChanged<String?> onSelectCategory;

  static const _palette = [
    LockrColors.orange,
    LockrColors.orangeLight,
    LockrColors.orangePeach,
    Color(0xFF7A4B33),
    Color(0xFF473E3A),
  ];

  @override
  Widget build(BuildContext context) {
    final topCats = sortedCategories.take(5).toList();
    final hasTop = topCats.isNotEmpty;
    final topCat = hasTop ? topCats.first : null;
    final isBalanced = topCats.length > 1 &&
        topCats.every((e) => e.value == topCats.first.value);
    final topPct = (topCat == null || totalAccounts == 0)
        ? 0
        : ((topCat.value / totalAccounts) * 100).round();

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: _finovoCard(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Balanced Header
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Accounts by Category',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: LockrColors.pureWhite,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Active vault distribution',
                      style: TextStyle(
                        fontSize: 12,
                        color: LockrColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: LockrColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: LockrColors.border),
                ),
                child: Text(
                  '${topCats.length} active',
                  style: LockrText.mono(
                    fontSize: 10,
                    color: LockrColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Balanced Donut + Interactive Legend (safe inside both IntrinsicHeight & ScrollView)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 142,
                  height: 142,
                  child: CustomPaint(
                    painter: _OrangeDonutPainter(
                      counts: topCats.map((e) => e.value).toList(),
                      colors: _palette,
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$totalAccounts',
                            style: LockrText.mono(
                              fontSize: 27,
                              fontWeight: FontWeight.w700,
                              color: LockrColors.pureWhite,
                              height: 1.0,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'ACCOUNTS',
                            style: LockrText.mono(
                              fontSize: 9,
                              color: LockrColors.textSecondary,
                              letterSpacing: 1.0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 22),
                Expanded(
                  child: topCats.isEmpty
                      ? const Text(
                          'No categorized accounts yet.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: LockrColors.textMuted,
                          ),
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: topCats.asMap().entries.map((entry) {
                            final idx = entry.key;
                            final item = entry.value;
                            final pct = totalAccounts == 0
                                ? 0
                                : ((item.value / totalAccounts) * 100).round();
                            final catId = categoryIdsByName[item.key];
                            return InkWell(
                              onTap: catId == null
                                  ? null
                                  : () => onSelectCategory(catId),
                              borderRadius: BorderRadius.circular(7),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 6,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: _palette[idx % _palette.length],
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        item.key,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                          color: LockrColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '${item.value}',
                                      style: LockrText.mono(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: LockrColors.pureWhite,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    SizedBox(
                                      width: 34,
                                      child: Text(
                                        '$pct%',
                                        textAlign: TextAlign.right,
                                        style: LockrText.mono(
                                          fontSize: 11.5,
                                          color: LockrColors.textMuted,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Recessed Footer Summary Strip (anchors card height flush with Row 2 siblings)
          InkWell(
            onTap: topCat == null
                ? null
                : () => onSelectCategory(categoryIdsByName[topCat.key]),
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: LockrColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: LockrColors.border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: LockrColors.orange,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      !hasTop
                          ? 'Add accounts to see category mix'
                          : isBalanced
                              ? 'Evenly split across ${topCats.length} categories'
                              : 'Top category: ${topCat!.key} ($topPct%)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: LockrColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Filter ›',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: LockrColors.orangeLight,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// ROW 2 CENTER: Finovo "Savings goals" -> "Security Goals" with unified
/// icon badges, overall subtitle, and clean progress rows.
class _FinovoChecklistProgressCard extends StatelessWidget {
  const _FinovoChecklistProgressCard({
    required this.checklist,
    required this.onOpenHub,
  });

  final List<ChecklistItem> checklist;
  final VoidCallback onOpenHub;

  @override
  Widget build(BuildContext context) {
    final totalDone = checklist.where((i) => i.isCompleted).length;
    final totalAll = checklist.length;
    final groups = [
      (
        key: 'Passwords',
        title: 'Password Hygiene',
        icon: Icons.key_outlined,
      ),
      (
        key: 'Accounts',
        title: 'Account Protection',
        icon: Icons.verified_user_outlined,
      ),
      (
        key: 'Device',
        title: 'Device & Backups',
        icon: Icons.laptop_outlined,
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: _finovoCard(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Balanced Header matching Accounts by Category
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Security Goals',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: LockrColors.pureWhite,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$totalDone of $totalAll checklist tasks completed',
                      style: const TextStyle(
                        fontSize: 12,
                        color: LockrColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                onTap: onOpenHub,
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: LockrColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: LockrColors.border),
                  ),
                  child: const Text(
                    'Open Hub ›',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: LockrColors.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 3 Clean Recessed Progress Rows
          ...groups.asMap().entries.map((entry) {
            final idx = entry.key;
            final g = entry.value;
            final items = g.key == 'Device'
                ? checklist
                    .where((i) =>
                        i.category == 'Device' || i.category == 'Backups')
                    .toList()
                : checklist.where((i) => i.category == g.key).toList();
            final done = items.where((i) => i.isCompleted).length;
            final total = items.length;
            final ratio = total == 0 ? 0.0 : done / total;
            final pct = (ratio * 100).round();
            final isComplete = total > 0 && done == total;
            final inProgress = done > 0 && !isComplete;

            return Padding(
              padding: EdgeInsets.only(bottom: idx < groups.length - 1 ? 10 : 0),
              child: InkWell(
                onTap: onOpenHub,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: LockrColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: LockrColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              gradient: isComplete
                                  ? null
                                  : inProgress
                                      ? LockrColors.orangeGradient
                                      : null,
                              color: isComplete
                                  ? LockrColors.statusSafe
                                      .withValues(alpha: 0.16)
                                  : inProgress
                                      ? null
                                      : LockrColors.surfaceElevated,
                              borderRadius: BorderRadius.circular(8),
                              border: inProgress
                                  ? null
                                  : Border.all(color: LockrColors.border),
                            ),
                            child: Icon(
                              isComplete ? Icons.check_rounded : g.icon,
                              size: 15,
                              color: isComplete
                                  ? LockrColors.statusSafe
                                  : inProgress
                                      ? LockrColors.warmStoneDark
                                      : LockrColors.orangeLight,
                            ),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  g.title,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: LockrColors.pureWhite,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  '$done of $total completed',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: LockrColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '$pct%',
                            style: LockrText.mono(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: isComplete
                                  ? LockrColors.statusSafe
                                  : inProgress
                                      ? LockrColors.orangeLight
                                      : LockrColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 9),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 4.5,
                          backgroundColor: LockrColors.border,
                          color: isComplete
                              ? LockrColors.statusSafe
                              : LockrColors.orange,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

/// ROW 2 RIGHT: Finovo "Quick transfer" -> "Quick Copy" with aligned avatar
/// selector, recessed credential preview card, and radiant orange copy CTA.
class _FinovoQuickCopyCard extends StatelessWidget {
  const _FinovoQuickCopyCard({
    required this.accounts,
    required this.selected,
    required this.justCopied,
    required this.justCopiedUsername,
    required this.onSelect,
    required this.onCopy,
    required this.onCopyUsername,
    required this.onAddAccount,
    required this.onOpenAll,
  });

  final List<Credential> accounts;
  final Credential? selected;
  final bool justCopied;
  final bool justCopiedUsername;
  final ValueChanged<Credential> onSelect;
  final VoidCallback? onCopy;
  final VoidCallback? onCopyUsername;
  final VoidCallback onAddAccount;
  final VoidCallback onOpenAll;

  Color _strengthColor(int score) {
    if (score >= 75) return LockrColors.statusSafe;
    if (score >= 50) return LockrColors.orangeLight;
    return LockrColors.statusDanger;
  }

  String _strengthLabel(int score) {
    if (score >= 75) return 'STRONG';
    if (score >= 50) return 'FAIR';
    return 'WEAK';
  }

  @override
  Widget build(BuildContext context) {
    final visibleAccounts = accounts.take(4).toList();
    final sel = selected;
    final selColor = sel == null ? LockrColors.textMuted : _strengthColor(sel.strengthScore);

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: _finovoCard(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Balanced Header matching Accounts by Category & Security Goals
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Quick Copy',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: LockrColors.pureWhite,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      '1-click encrypted clipboard copy',
                      style: TextStyle(
                        fontSize: 12,
                        color: LockrColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                onTap: onOpenAll,
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: LockrColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: LockrColors.border),
                  ),
                  child: const Text(
                    'All Vault ›',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: LockrColors.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Evenly Aligned Avatar Selector Row (+ Add + up to 4 accounts)
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: onAddAccount,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Column(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: LockrColors.surfaceSubtle,
                            shape: BoxShape.circle,
                            border: Border.all(color: LockrColors.borderStrong),
                          ),
                          child: const Icon(
                            Icons.add_rounded,
                            size: 19,
                            color: LockrColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Add',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: LockrColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              ...visibleAccounts.map((cred) {
                final active = sel?.id == cred.id;
                final initials = cred.title.length >= 2
                    ? cred.title.substring(0, 2).toUpperCase()
                    : cred.title.toUpperCase();
                return Expanded(
                  child: InkWell(
                    onTap: () => onSelect(cred),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Column(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              gradient:
                                  active ? LockrColors.orangeGradient : null,
                              color:
                                  active ? null : LockrColors.surfaceElevated,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: active
                                    ? LockrColors.orangePeach
                                    : LockrColors.border,
                                width: active ? 1.5 : 1,
                              ),
                              boxShadow: active
                                  ? [
                                      BoxShadow(
                                        color: LockrColors.orange
                                            .withValues(alpha: 0.28),
                                        blurRadius: 12,
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Text(
                              initials,
                              style: LockrText.mono(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: active
                                    ? LockrColors.warmStoneDark
                                    : LockrColors.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: Text(
                              cred.title,
                              maxLines: 1,
                              textAlign: TextAlign.center,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight:
                                    active ? FontWeight.w600 : FontWeight.w400,
                                color: active
                                    ? LockrColors.pureWhite
                                    : LockrColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
              // Keep balanced left-to-right alignment when fewer than 4 accounts exist
              for (var i = visibleAccounts.length; i < 4; i++)
                const Expanded(child: SizedBox.shrink()),
            ],
          ),
          const SizedBox(height: 16),

          // Recessed Selected Account Preview Card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
            decoration: BoxDecoration(
              color: LockrColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: LockrColors.border),
            ),
            child: sel == null
                ? Row(
                    children: [
                      const Icon(
                        Icons.key_outlined,
                        size: 15,
                        color: LockrColors.textMuted,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          'Add an account to enable 1-click copy',
                          overflow: TextOverflow.ellipsis,
                          style: LockrText.mono(
                            fontSize: 11.5,
                            color: LockrColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    sel.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: LockrColors.pureWhite,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: selColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '${_strengthLabel(sel.strengthScore)} · ${sel.strengthScore}',
                                    style: LockrText.mono(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w700,
                                      color: selColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              sel.username,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: LockrText.mono(
                                fontSize: 11.5,
                                color: LockrColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Tooltip(
                        message: justCopiedUsername
                            ? 'Username copied'
                            : 'Copy username',
                        child: InkWell(
                          onTap: onCopyUsername,
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: justCopiedUsername
                                  ? LockrColors.statusSafe
                                      .withValues(alpha: 0.16)
                                  : LockrColors.surfaceElevated,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: justCopiedUsername
                                    ? LockrColors.statusSafe
                                        .withValues(alpha: 0.35)
                                    : LockrColors.border,
                              ),
                            ),
                            child: Icon(
                              justCopiedUsername
                                  ? Icons.check_rounded
                                  : Icons.person_outline_rounded,
                              size: 15,
                              color: justCopiedUsername
                                  ? LockrColors.statusSafe
                                  : LockrColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 12),

          // Full-Width Radiant Orange Gradient CTA
          InkWell(
            onTap: onCopy ?? onAddAccount,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: LockrColors.orangeButtonGradient,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    sel == null
                        ? Icons.add_rounded
                        : justCopied
                            ? Icons.check_rounded
                            : Icons.copy_rounded,
                    size: 16,
                    color: LockrColors.warmStoneDark,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      sel == null
                          ? 'Add First Account'
                          : justCopied
                              ? 'Copied ${sel.title} Password'
                              : 'Copy ${sel.title} Password',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: LockrColors.warmStoneDark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// ROW 3 LEFT: Finovo "Recent activities" -> "Recent Activity" with segmented
/// pill filter bar, human-readable event labels, and pixel-aligned columns.
class _FinovoActivityTableCard extends StatelessWidget {
  const _FinovoActivityTableCard({
    required this.logs,
    required this.totalCount,
    required this.activeFilter,
    required this.onFilterChanged,
    required this.onViewAll,
  });

  final List<ActivityLog> logs;
  final int totalCount;
  final int activeFilter;
  final ValueChanged<int> onFilterChanged;
  final VoidCallback onViewAll;

  String _humanEventLabel(String eventType) {
    switch (eventType) {
      case 'UNLOCK_SUCCESS':
        return 'Vault unlock';
      case 'UNLOCK_FAIL':
        return 'Failed unlock';
      case 'VAULT_LOCKED':
        return 'Vault locked';
      case 'CHECKLIST_UPDATED':
        return 'Security checklist';
      case 'CREDENTIAL_CREATED':
        return 'Account added';
      case 'CREDENTIAL_UPDATED':
        return 'Account updated';
      case 'CREDENTIAL_DELETED':
        return 'Account removed';
      case 'BACKUP_EXPORT':
      case 'VAULT_EXPORTED':
        return 'Encrypted backup';
      case 'BACKUP_IMPORT':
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
        final first = words.first;
        words[0] = '${first[0].toUpperCase()}${first.substring(1)}';
        return words.join(' ');
    }
  }

  IconData _eventIcon(String eventType) {
    if (eventType == 'UNLOCK_FAIL') return Icons.gpp_bad_outlined;
    if (eventType.contains('UNLOCK') || eventType.contains('LOCK')) {
      return Icons.lock_open_rounded;
    }
    if (eventType.contains('CHECKLIST')) return Icons.task_alt_rounded;
    if (eventType.contains('EXPORT') || eventType.contains('IMPORT')) {
      return Icons.shield_outlined;
    }
    return Icons.key_outlined;
  }

  String _formatTime(DateTime dt) {
    final now = DateTime.now();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final isToday =
        dt.year == now.year && dt.month == now.month && dt.day == now.day;
    if (isToday) return '$hh:$mm';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day} · $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    const filters = ['All', 'Unlocks', 'Changes', 'Failed'];
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: _finovoCard(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Balanced Header matching Row 2 cards
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Recent Activity',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: LockrColors.pureWhite,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$totalCount recorded audit events',
                    style: const TextStyle(
                      fontSize: 12,
                      color: LockrColors.textSecondary,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  // Segmented Pill Filter Track
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: LockrColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: LockrColors.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: filters.asMap().entries.map((e) {
                        final active = activeFilter == e.key;
                        return InkWell(
                          onTap: () => onFilterChanged(e.key),
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? LockrColors.surfaceElevated
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: active
                                    ? LockrColors.borderStrong
                                    : Colors.transparent,
                              ),
                            ),
                            child: Text(
                              e.value,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight:
                                    active ? FontWeight.w600 : FontWeight.w400,
                                color: active
                                    ? LockrColors.pureWhite
                                    : LockrColors.textSecondary,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  // Matching Full-Pill Action Capsule
                  InkWell(
                    onTap: onViewAll,
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: LockrColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: LockrColors.border),
                      ),
                      child: const Text(
                        'Full Log ›',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: LockrColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Pixel-Aligned Column Header Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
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
                  width: 96,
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
                  width: 118,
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
          const SizedBox(height: 4),

          if (logs.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Text(
                  'No matching security events.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: LockrColors.textSecondary,
                  ),
                ),
              ),
            )
          else
            ...logs.asMap().entries.map((entry) {
              final idx = entry.key;
              final log = entry.value;
              final isFail = log.eventType == 'UNLOCK_FAIL';
              final isExport = log.eventType.contains('EXPORT') ||
                  log.eventType.contains('IMPORT');
              final statusColor = isFail
                  ? LockrColors.statusDanger
                  : isExport
                      ? LockrColors.orangeLight
                      : LockrColors.statusSafe;
              final statusText = isFail
                  ? 'Blocked'
                  : isExport
                      ? 'Backup'
                      : 'Verified';

              return Column(
                children: [
                  InkWell(
                    onTap: onViewAll,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Container(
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
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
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
                                  _humanEventLabel(log.eventType),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: LockrColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(
                            width: 96,
                            child: Text(
                              _formatTime(log.createdAt),
                              textAlign: TextAlign.right,
                              style: LockrText.mono(
                                fontSize: 11.5,
                                color: LockrColors.textSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          SizedBox(
                            width: 118,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: statusColor.withValues(alpha: 0.13),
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
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (idx < logs.length - 1)
                    Divider(
                      height: 1,
                      indent: 10,
                      endIndent: 10,
                      color: LockrColors.border.withValues(alpha: 0.55),
                    ),
                ],
              );
            }),
        ],
      ),
    );
  }
}

/// ROW 3 RIGHT TOP: Refined Obsidian + Warm Sunset Wash Daily Security Brief Card.
class _FinovoRadiantVaultCard extends StatelessWidget {
  const _FinovoRadiantVaultCard({
    required this.tip,
    required this.agedCount,
    required this.onOpenHub,
  });

  final AwarenessTip? tip;
  final int agedCount;
  final VoidCallback onOpenHub;

  @override
  Widget build(BuildContext context) {
    final hasAged = agedCount > 0;
    final statusColor =
        hasAged ? LockrColors.orangeLight : LockrColors.statusSafe;

    return InkWell(
      onTap: onOpenHub,
      borderRadius: BorderRadius.circular(14),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Container(
          decoration: _finovoCard(),
          child: Stack(
            children: [
              // Subtle top-right warm sunset ambient wash (matches Hero Card language)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(0.95, -0.85),
                        radius: 1.35,
                        colors: [
                          LockrColors.orange.withValues(alpha: 0.22),
                          LockrColors.orangeDeep.withValues(alpha: 0.08),
                          Colors.transparent,
                        ],
                        stops: const [0.0, 0.45, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Header row: Category Pill + Read Capsule
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: LockrColors.orange.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: LockrColors.orange.withValues(alpha: 0.28),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.menu_book_rounded,
                                size: 12,
                                color: LockrColors.orangeLight,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'DAILY BRIEF',
                                style: LockrText.mono(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: LockrColors.orangeLight,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: LockrColors.surfaceElevated,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: LockrColors.border),
                          ),
                          child: const Text(
                            'Read ›',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: LockrColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Grouped Headline + Summary (tight editorial rhythm)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tip?.title ??
                              'Stay ahead of phishing & reuse attacks',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: LockrColors.pureWhite,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          tip?.summary ??
                              'Open the Security Hub for curated guides and checklist steps.',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: LockrColors.textSecondary,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Recessed Crypto & Freshness Footer Strip
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: LockrColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: LockrColors.border),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.verified_user_outlined,
                            size: 13,
                            color: LockrColors.textSecondary,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              'Argon2id · AES-256-GCM',
                              overflow: TextOverflow.ellipsis,
                              style: LockrText.mono(
                                fontSize: 10.5,
                                color: LockrColors.textSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.14),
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
                                  hasAged ? '$agedCount aged' : 'All fresh',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: statusColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ROW 3 RIGHT BOTTOM: Finovo "Monthly spending limit" -> 28-Tick Security Score Meter.
class _FinovoScoreTickMeterCard extends StatelessWidget {
  const _FinovoScoreTickMeterCard({
    required this.score,
    required this.completedChecklist,
    required this.totalChecklist,
  });

  final int score;
  final int completedChecklist;
  final int totalChecklist;

  @override
  Widget build(BuildContext context) {
    const totalTicks = 28;
    final activeTicks =
        ((score / 100.0) * totalTicks).round().clamp(0, totalTicks);
    final statusColor = score >= 80
        ? LockrColors.statusSafe
        : score >= 50
            ? LockrColors.orangeLight
            : LockrColors.statusDanger;
    final statusLabel = score >= 80
        ? 'STRONG'
        : score >= 50
            ? 'FAIR'
            : 'AT RISK';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _finovoCard(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Balanced Header matching all Dashboard cards
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Security Score Meter',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: LockrColors.pureWhite,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$completedChecklist of $totalChecklist checklist tasks done',
                      style: const TextStyle(
                        fontSize: 12,
                        color: LockrColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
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
                      '$statusLabel · $score%',
                      style: LockrText.mono(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Recessed Precision Meter Well
          Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 9),
            decoration: BoxDecoration(
              color: LockrColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: LockrColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 20,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(totalTicks, (i) {
                      final lit = i < activeTicks;
                      final isLead = lit && i == activeTicks - 1;
                      return Expanded(
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 1.6),
                          decoration: BoxDecoration(
                            gradient: lit ? LockrColors.orangeGradient : null,
                            color: lit
                                ? null
                                : LockrColors.border.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(3.5),
                            boxShadow: isLead
                                ? [
                                    BoxShadow(
                                      color: LockrColors.orange
                                          .withValues(alpha: 0.45),
                                      blurRadius: 8,
                                    ),
                                  ]
                                : null,
                          ),
                        ),
                      );
                    }),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '0',
                      style: LockrText.mono(
                        fontSize: 9.5,
                        color: LockrColors.textMuted,
                      ),
                    ),
                    Text(
                      score >= 85 ? 'TARGET MET' : 'TARGET 85+',
                      style: LockrText.mono(
                        fontSize: 9.5,
                        color: score >= 85
                            ? LockrColors.statusSafe
                            : LockrColors.textSecondary,
                        letterSpacing: 0.6,
                      ),
                    ),
                    Text(
                      '100',
                      style: LockrText.mono(
                        fontSize: 9.5,
                        color: LockrColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OrangeMiniSparklinePainter extends CustomPainter {
  _OrangeMiniSparklinePainter({required this.score});

  final int score;

  @override
  void paint(Canvas canvas, Size size) {
    final peak = (score / 100.0).clamp(0.35, 0.96);
    final raw = [
      peak * 0.14,
      peak * 0.28,
      peak * 0.20,
      peak * 0.42,
      peak * 0.34,
      peak * 0.62,
      peak * 0.54,
      peak * 0.80,
      peak * 0.72,
      peak,
    ];
    final pts = <Offset>[];
    for (var i = 0; i < raw.length; i++) {
      final x = (i / (raw.length - 1)) * (size.width - 6);
      final y = size.height - 6 - (raw[i] * (size.height - 16));
      pts.add(Offset(x, y));
    }

    final linePath = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 0; i < pts.length - 1; i++) {
      final midX = (pts[i].dx + pts[i + 1].dx) / 2;
      linePath.cubicTo(
        midX,
        pts[i].dy,
        midX,
        pts[i + 1].dy,
        pts[i + 1].dx,
        pts[i + 1].dy,
      );
    }

    // Soft downward orange area fade underneath the sparkline (Finovo signature!)
    final fillPath = Path.from(linePath)
      ..lineTo(pts.last.dx, size.height)
      ..lineTo(pts.first.dx, size.height)
      ..close();
    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            LockrColors.orange.withValues(alpha: 0.28),
            LockrColors.orange.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    canvas.drawPath(
      linePath,
      Paint()
        ..color = LockrColors.orange.withValues(alpha: 0.4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawPath(
      linePath,
      Paint()
        ..color = LockrColors.orangeLight
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round,
    );

    // Bright glowing tip dot
    canvas.drawCircle(
      pts.last,
      8,
      Paint()
        ..color = LockrColors.orange.withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawCircle(pts.last, 3.2, Paint()..color = LockrColors.pureWhite);
  }

  @override
  bool shouldRepaint(covariant _OrangeMiniSparklinePainter oldDelegate) =>
      oldDelegate.score != score;
}

class _OrangeDonutPainter extends CustomPainter {
  _OrangeDonutPainter({required this.counts, required this.colors});

  final List<int> counts;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width / 2) - 10;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // Subtle inner hairline ring for crisp depth
    canvas.drawCircle(
      center,
      radius - 11,
      Paint()
        ..color = LockrColors.border.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    final total = counts.fold<int>(0, (a, b) => a + b);
    if (total == 0) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = LockrColors.border
          ..style = PaintingStyle.stroke
          ..strokeWidth = 15,
      );
      return;
    }

    var start = -math.pi / 2;
    const gap = 0.07;
    for (var i = 0; i < counts.length; i++) {
      final sweep = ((counts[i] / total) * 2 * math.pi) - gap;
      if (sweep <= 0) continue;
      canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..color = colors[i % colors.length]
          ..style = PaintingStyle.stroke
          ..strokeWidth = 15
          ..strokeCap = StrokeCap.butt,
      );
      start += sweep + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _OrangeDonutPainter oldDelegate) =>
      oldDelegate.counts != counts;
}
