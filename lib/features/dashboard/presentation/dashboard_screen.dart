import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../core/security/clipboard_manager.dart';
import '../../../core/security/vault_session_controller.dart';
import '../../../core/theme/lockr_theme.dart';
import '../../checklist/data/security_hub_repository.dart';
import '../../vault/data/vault_repository.dart';
import '../../vault/presentation/vault_filter_provider.dart';

/// Asymmetric Swiss-bento Security Command Dashboard (inspired by Image 2 & 4).
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(vaultSessionProvider);
    final db = session.database;
    final header = session.header;
    final repo = ref.watch(vaultRepositoryProvider);
    final hubRepo = ref.watch(securityHubRepositoryProvider);

    if (db == null) {
      return const SizedBox.shrink();
    }

    return StreamBuilder<List<Credential>>(
      stream: db.watchActiveCredentials(),
      builder: (context, credSnap) {
        final creds = credSnap.data ?? const <Credential>[];
        return StreamBuilder<List<ChecklistItem>>(
          stream: db.watchChecklistItems(),
          builder: (context, checkSnap) {
            final checklist = checkSnap.data ?? const <ChecklistItem>[];
            return StreamBuilder<List<AwarenessTip>>(
              stream: db.watchAwarenessTips(),
              builder: (context, tipSnap) {
                final tips = tipSnap.data ?? const <AwarenessTip>[];
                return StreamBuilder<List<ActivityLog>>(
                  stream: db.watchRecentActivity(limit: 4),
                  builder: (context, logSnap) {
                    final logs = logSnap.data ?? const <ActivityLog>[];
                    return _RedesignedDashboardBody(
                      credentials: creds,
                      checklist: checklist,
                      tips: tips,
                      logs: logs,
                      autoLockMinutes: header?.autoLockMinutes ?? 5,
                      vaultRepo: repo,
                      hubRepo: hubRepo,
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
  }
}

class _RedesignedDashboardBody extends ConsumerStatefulWidget {
  const _RedesignedDashboardBody({
    required this.credentials,
    required this.checklist,
    required this.tips,
    required this.logs,
    required this.autoLockMinutes,
    required this.vaultRepo,
    required this.hubRepo,
    required this.clipboardSeconds,
    required this.onSelectAuditFilter,
    required this.onOpenCredential,
  });

  final List<Credential> credentials;
  final List<ChecklistItem> checklist;
  final List<AwarenessTip> tips;
  final List<ActivityLog> logs;
  final int autoLockMinutes;
  final VaultRepository? vaultRepo;
  final SecurityHubRepository? hubRepo;
  final int clipboardSeconds;
  final ValueChanged<VaultAuditFilter> onSelectAuditFilter;
  final ValueChanged<String> onOpenCredential;

  @override
  ConsumerState<_RedesignedDashboardBody> createState() =>
      _RedesignedDashboardBodyState();
}

class _RedesignedDashboardBodyState
    extends ConsumerState<_RedesignedDashboardBody> {
  String? _copiedCredId;
  Timer? _copiedTimer;

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  Future<void> _quickCopy(Credential cred) async {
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
      setState(() => _copiedCredId = cred.id);
      _copiedTimer = Timer(const Duration(milliseconds: 1400), () {
        if (mounted) setState(() => _copiedCredId = null);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final creds = widget.credentials;
    final checklist = widget.checklist;
    final tips = widget.tips;
    final totalAccounts = creds.length;

    final completedChecklist = checklist.where((c) => c.isCompleted).length;
    final totalChecklist = checklist.length;
    final nextTask = checklist.where((c) => !c.isCompleted).firstOrNull;

    final veryStrongCount = creds.where((c) => c.strengthScore >= 85).length;
    final strongCount = creds
        .where((c) => c.strengthScore >= 70 && c.strengthScore < 85)
        .length;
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

    // Score & sub-factor breakdown
    final checklistRatio =
        totalChecklist == 0 ? 0.0 : completedChecklist / totalChecklist;
    double strengthFactor = 0;
    double uniqueFactor = 0;
    double twoFaFreshFactor = 0;
    int? score;

    if (totalAccounts > 0) {
      final avgStrength =
          creds.map((c) => c.strengthScore).fold<int>(0, (a, b) => a + b) /
              totalAccounts;
      strengthFactor = avgStrength / 100.0;
      uniqueFactor = (totalAccounts - reusedCount) / totalAccounts;
      final freshRatio = (totalAccounts - agedCount) / totalAccounts;
      final twoFaRatio = (totalAccounts - no2faCount) / totalAccounts;
      twoFaFreshFactor = (freshRatio + twoFaRatio) / 2;

      final raw = (strengthFactor * 40) +
          (uniqueFactor * 25) +
          (twoFaFreshFactor * 15) +
          (checklistRatio * 20);
      score = raw.round().clamp(0, 100);
    }

    final twoFaRatio =
        totalAccounts == 0 ? 0.0 : (totalAccounts - no2faCount) / totalAccounts;

    // Contextual awareness nudge
    AwarenessTip? featuredTip;
    String? nudgeReason;
    if (reusedCount > 0) {
      featuredTip =
          tips.where((t) => t.id == 'tip-credential-stuffing').firstOrNull;
      nudgeReason = 'ALERT · $reusedCount REUSED';
    } else if (weakCount > 0) {
      featuredTip = tips.where((t) => t.id == 'tip-passphrases').firstOrNull;
      nudgeReason = 'RECOMMENDED · $weakCount WEAK';
    } else if (no2faCount > 0 && totalAccounts > 0) {
      featuredTip = tips.where((t) => t.id == 'tip-2fa-hierarchy').firstOrNull;
      nudgeReason = 'RECOMMENDED · $no2faCount NO 2FA';
    }
    featuredTip ??= tips.where((t) => !t.isRead).firstOrNull ??
        (tips.isNotEmpty ? tips.first : null);

    // Quick-access accounts: Favorites first, then most recently updated (max 4)
    final quickAccounts = [...creds]..sort((a, b) {
        if (a.isFavorite != b.isFavorite) return a.isFavorite ? -1 : 1;
        return b.updatedAt.compareTo(a.updatedAt);
      });
    final topQuick = quickAccounts.take(4).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Editorial Command Header
          Wrap(
            spacing: 16,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Security Command',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.4,
                      color: LockrColors.pureWhite,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: LockrColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: LockrColors.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: LockrColors.statusSafe,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          widget.autoLockMinutes == 0
                              ? 'ENCRYPTED · LOCK ON MINIMIZE'
                              : 'ENCRYPTED · AUTO-LOCK ${widget.autoLockMinutes}M',
                          style: LockrText.mono(
                            fontSize: 9.5,
                            color: LockrColors.textSecondary,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => context.go('/generator'),
                    icon: const Icon(Icons.auto_awesome_outlined, size: 15),
                    label: const Text('Generate'),
                  ),
                  FilledButton.icon(
                    onPressed: () => context.go('/vault'),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Add Account'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),

          // 2. Asymmetric 3-Column Swiss Bento Grid (Desktop) / Stacked (Mobile)
          LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = constraints.maxWidth >= 980;
              final isTablet =
                  constraints.maxWidth >= 640 && constraints.maxWidth < 980;

              final scoreHero = _SlateScoreHeroCard(
                score: score,
                strengthFactor: strengthFactor,
                uniqueFactor: uniqueFactor,
                twoFaFreshFactor: twoFaFreshFactor,
                checklistFactor: checklistRatio,
              );

              final kpiQuad = _MicroKpiQuad(
                totalAccounts: totalAccounts,
                twoFaRatio: twoFaRatio,
                completedChecklist: completedChecklist,
                totalChecklist: totalChecklist,
                reusedCount: reusedCount,
              );

              final histogramCard = _StrengthHistogramCard(
                veryStrong: veryStrongCount,
                strong: strongCount,
                fair: fairCount,
                weak: weakCount,
                onTapWeak: () =>
                    widget.onSelectAuditFilter(VaultAuditFilter.weak),
              );

              final quickAccessCard = _QuickAccessVaultCard(
                accounts: topQuick,
                copiedId: _copiedCredId,
                onCopy: _quickCopy,
                onOpen: widget.onOpenCredential,
                onAddFirst: () => context.go('/vault'),
              );

              final auditMatrix = _AuditAlertMatrix(
                weakCount: weakCount,
                reusedCount: reusedCount,
                agedCount: agedCount,
                no2faCount: no2faCount,
                onSelect: widget.onSelectAuditFilter,
              );

              final nextStepCard = _InteractiveNextStepCard(
                nextTask: nextTask,
                completed: completedChecklist,
                total: totalChecklist,
                onOpenHub: () => context.go('/hub'),
                onToggleComplete: nextTask != null && widget.hubRepo != null
                    ? () => widget.hubRepo!.toggleChecklistItem(nextTask)
                    : null,
              );

              final warmStoneTip = _CompactWarmStoneTip(
                tip: featuredTip,
                badgeOverride: nudgeReason,
                onOpenHub: () => context.go('/hub'),
              );

              if (isDesktop) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Left Column (4 cols): Slate Score Hero + 2x2 Micro-KPI Quad
                    Expanded(
                      flex: 4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          scoreHero,
                          const SizedBox(height: 12),
                          kpiQuad,
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Center Column (5 cols): Histogram + Quick-Access Accounts
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          histogramCard,
                          const SizedBox(height: 12),
                          quickAccessCard,
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Right Column (3 cols): 2x2 Audit Matrix + Next Step + Warm Stone Tip
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          auditMatrix,
                          const SizedBox(height: 12),
                          nextStepCard,
                          const SizedBox(height: 12),
                          warmStoneTip,
                        ],
                      ),
                    ),
                  ],
                );
              }

              if (isTablet) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: scoreHero),
                        const SizedBox(width: 12),
                        Expanded(child: auditMatrix),
                      ],
                    ),
                    const SizedBox(height: 12),
                    kpiQuad,
                    const SizedBox(height: 12),
                    histogramCard,
                    const SizedBox(height: 12),
                    quickAccessCard,
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: nextStepCard),
                        const SizedBox(width: 12),
                        Expanded(child: warmStoneTip),
                      ],
                    ),
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  scoreHero,
                  const SizedBox(height: 12),
                  kpiQuad,
                  const SizedBox(height: 12),
                  auditMatrix,
                  const SizedBox(height: 12),
                  histogramCard,
                  const SizedBox(height: 12),
                  quickAccessCard,
                  const SizedBox(height: 12),
                  nextStepCard,
                  const SizedBox(height: 12),
                  warmStoneTip,
                ],
              );
            },
          ),
          const SizedBox(height: 12),

          // 3. Compact Bottom Activity Timeline Strip
          _ActivityStripCard(
            logs: widget.logs,
            onViewAll: () => context.go('/logs'),
          ),
        ],
      ),
    );
  }
}

/// Image 2–inspired Slate-Blue Hero Card displaying oversized Security Score,
/// animated radial arc, geometric wireframe lines, and 4-factor score breakdown.
class _SlateScoreHeroCard extends StatelessWidget {
  const _SlateScoreHeroCard({
    required this.score,
    required this.strengthFactor,
    required this.uniqueFactor,
    required this.twoFaFreshFactor,
    required this.checklistFactor,
  });

  final int? score;
  final double strengthFactor;
  final double uniqueFactor;
  final double twoFaFreshFactor;
  final double checklistFactor;

  @override
  Widget build(BuildContext context) {
    final progress = score != null ? score! / 100.0 : 0.0;
    final tierLabel = score == null
        ? 'BASELINE'
        : score! >= 80
            ? 'STRONG POSTURE'
            : score! >= 50
                ? 'FAIR POSTURE'
                : 'AT RISK';

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF566D92),
              Color(0xFF425472),
            ],
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _HeroWireframePainter()),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'SECURITY SCORE',
                        style: LockrText.mono(
                          fontSize: 10.5,
                          color: LockrColors.pureWhite.withValues(alpha: 0.78),
                          letterSpacing: 1.2,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: LockrColors.canvas.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          tierLabel,
                          style: LockrText.mono(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                            color: LockrColors.pureWhite,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Score Readout + Animated Ring side-by-side (zero wasted void!)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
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
                                  score?.toString() ?? '—',
                                  style: LockrText.mono(
                                    fontSize: 52,
                                    fontWeight: FontWeight.w700,
                                    color: LockrColors.pureWhite,
                                    height: 1.0,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '/ 100',
                                  style: LockrText.mono(
                                    fontSize: 14,
                                    color: LockrColors.pureWhite
                                        .withValues(alpha: 0.65),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              score == null
                                  ? 'Add accounts to compute live vault health'
                                  : 'Live posture across passwords, 2FA & hygiene',
                              style: TextStyle(
                                fontSize: 12,
                                color: LockrColors.pureWhite
                                    .withValues(alpha: 0.8),
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 84,
                        height: 84,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween<double>(begin: 0, end: progress),
                          duration: const Duration(milliseconds: 700),
                          curve: Curves.easeOutCubic,
                          builder: (context, val, _) => CustomPaint(
                            painter: _WhiteArcRingPainter(progress: val),
                            child: Center(
                              child: Text(
                                '${(val * 100).round()}%',
                                style: LockrText.mono(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: LockrColors.pureWhite,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // 4-Factor Live Breakdown Mini-Bars
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: LockrColors.canvas.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      children: [
                        _FactorMiniBar(
                          label: 'STRENGTH',
                          weight: '40%',
                          value: strengthFactor,
                        ),
                        const SizedBox(height: 7),
                        _FactorMiniBar(
                          label: 'UNIQUENESS',
                          weight: '25%',
                          value: uniqueFactor,
                        ),
                        const SizedBox(height: 7),
                        _FactorMiniBar(
                          label: '2FA & FRESHNESS',
                          weight: '15%',
                          value: twoFaFreshFactor,
                        ),
                        const SizedBox(height: 7),
                        _FactorMiniBar(
                          label: 'CHECKLIST',
                          weight: '20%',
                          value: checklistFactor,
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
    );
  }
}

class _FactorMiniBar extends StatelessWidget {
  const _FactorMiniBar({
    required this.label,
    required this.weight,
    required this.value,
  });

  final String label;
  final String weight;
  final double value;

  @override
  Widget build(BuildContext context) {
    final pct = (value.clamp(0.0, 1.0) * 100).round();
    return Row(
      children: [
        SizedBox(
          width: 108,
          child: Text(
            label,
            style: LockrText.mono(
              fontSize: 9.5,
              color: LockrColors.pureWhite.withValues(alpha: 0.8),
            ),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: value.clamp(0.0, 1.0),
              minHeight: 4,
              backgroundColor: LockrColors.pureWhite.withValues(alpha: 0.16),
              color: LockrColors.pureWhite,
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 34,
          child: Text(
            '$pct%',
            textAlign: TextAlign.right,
            style: LockrText.mono(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: LockrColors.pureWhite,
            ),
          ),
        ),
      ],
    );
  }
}

/// 2x2 Micro-KPI Bento Quad (Image 2 style: oversized monospace numerals + hairline underline).
class _MicroKpiQuad extends StatelessWidget {
  const _MicroKpiQuad({
    required this.totalAccounts,
    required this.twoFaRatio,
    required this.completedChecklist,
    required this.totalChecklist,
    required this.reusedCount,
  });

  final int totalAccounts;
  final double twoFaRatio;
  final int completedChecklist;
  final int totalChecklist;
  final int reusedCount;

  @override
  Widget build(BuildContext context) {
    final checkRatio =
        totalChecklist == 0 ? 0.0 : completedChecklist / totalChecklist;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _MicroKpiTile(
                label: 'ACCOUNTS',
                value: totalAccounts.toString().padLeft(2, '0'),
                subLabel: 'ACTIVE VAULT',
                progress: totalAccounts > 0 ? 1.0 : 0.0,
                barColor: LockrColors.pureWhite,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _MicroKpiTile(
                label: '2FA COVERAGE',
                value: '${(twoFaRatio * 100).round()}%',
                subLabel: 'PROTECTED',
                progress: twoFaRatio,
                barColor: twoFaRatio >= 0.7
                    ? LockrColors.statusSafe
                    : LockrColors.statusWarning,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _MicroKpiTile(
                label: 'HYGIENE',
                value: '$completedChecklist/$totalChecklist',
                subLabel: 'TASKS DONE',
                progress: checkRatio,
                barColor: LockrColors.slateBlue,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _MicroKpiTile(
                label: 'REUSED',
                value: reusedCount.toString().padLeft(2, '0'),
                subLabel: reusedCount == 0 ? 'ALL UNIQUE' : 'DUPLICATES',
                progress: totalAccounts == 0
                    ? 0.0
                    : (reusedCount == 0 ? 1.0 : reusedCount / totalAccounts),
                barColor: reusedCount == 0
                    ? LockrColors.statusSafe
                    : LockrColors.statusDanger,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _MicroKpiTile extends StatelessWidget {
  const _MicroKpiTile({
    required this.label,
    required this.value,
    required this.subLabel,
    required this.progress,
    required this.barColor,
  });

  final String label;
  final String value;
  final String subLabel;
  final double progress;
  final Color barColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: LockrColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: LockrColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: LockrText.mono(
              fontSize: 9.5,
              color: LockrColors.textMuted,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: LockrText.mono(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: LockrColors.pureWhite,
              height: 1.05,
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              minHeight: 3,
              backgroundColor: LockrColors.border,
              color: barColor,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subLabel,
            style: LockrText.mono(
              fontSize: 9,
              color: LockrColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Editorial Vertical Strength Histogram + Segmented Health Proportion Bar.
class _StrengthHistogramCard extends StatelessWidget {
  const _StrengthHistogramCard({
    required this.veryStrong,
    required this.strong,
    required this.fair,
    required this.weak,
    required this.onTapWeak,
  });

  final int veryStrong;
  final int strong;
  final int fair;
  final int weak;
  final VoidCallback onTapWeak;

  @override
  Widget build(BuildContext context) {
    final total = veryStrong + strong + fair + weak;
    final maxBand = [veryStrong, strong, fair, weak, 1].reduce(math.max);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: LockrColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: LockrColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'PASSWORD ENTROPY DISTRIBUTION',
                    style: LockrText.mono(
                      fontSize: 10.5,
                      color: LockrColors.textSecondary,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    total == 0
                        ? 'No credentials analyzed yet'
                        : '$total credentials across 4 strength tiers',
                    style: const TextStyle(
                      fontSize: 12,
                      color: LockrColors.textMuted,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              if (weak > 0)
                InkWell(
                  onTap: onTapWeak,
                  borderRadius: BorderRadius.circular(5),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: LockrColors.statusDanger.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: LockrColors.statusDanger.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      'FIX $weak WEAK →',
                      style: LockrText.mono(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: LockrColors.statusDanger,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),

          // Vertical Columns (Image 2 & 4 proportioned bars, centered max width!)
          SizedBox(
            height: 126,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: _HistogramBar(
                    label: '85–100',
                    tier: 'ELITE',
                    count: veryStrong,
                    ratio: veryStrong / maxBand,
                    color: LockrColors.pureWhite,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _HistogramBar(
                    label: '70–84',
                    tier: 'STRONG',
                    count: strong,
                    ratio: strong / maxBand,
                    color: LockrColors.slateBlue,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _HistogramBar(
                    label: '50–69',
                    tier: 'FAIR',
                    count: fair,
                    ratio: fair / maxBand,
                    color: LockrColors.warmStone,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _HistogramBar(
                    label: '0–49',
                    tier: 'WEAK',
                    count: weak,
                    ratio: weak / maxBand,
                    color: LockrColors.statusDanger,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Crisp Horizontal Proportion Bar
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: SizedBox(
              height: 5,
              child: total == 0
                  ? Container(color: LockrColors.border)
                  : Row(
                      children: [
                        if (veryStrong > 0)
                          Expanded(
                            flex: veryStrong,
                            child: Container(color: LockrColors.pureWhite),
                          ),
                        if (strong > 0)
                          Expanded(
                            flex: strong,
                            child: Container(color: LockrColors.slateBlue),
                          ),
                        if (fair > 0)
                          Expanded(
                            flex: fair,
                            child: Container(color: LockrColors.warmStone),
                          ),
                        if (weak > 0)
                          Expanded(
                            flex: weak,
                            child: Container(color: LockrColors.statusDanger),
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

class _HistogramBar extends StatelessWidget {
  const _HistogramBar({
    required this.label,
    required this.tier,
    required this.count,
    required this.ratio,
    required this.color,
  });

  final String label;
  final String tier;
  final int count;
  final double ratio;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final targetHeight = count == 0 ? 6.0 : (ratio.clamp(0.15, 1.0) * 76.0);
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text(
          '$count',
          style: LockrText.mono(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: count == 0 ? LockrColors.textMuted : LockrColors.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 4, end: targetHeight),
          duration: const Duration(milliseconds: 550),
          curve: Curves.easeOutCubic,
          builder: (context, h, _) => Container(
            width: 38,
            height: h,
            decoration: BoxDecoration(
              color: count == 0 ? LockrColors.border : color,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(5),
                bottom: Radius.circular(2),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          tier,
          style: LockrText.mono(
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
            color: LockrColors.textSecondary,
          ),
        ),
        Text(
          label,
          style: LockrText.mono(
            fontSize: 8.5,
            color: LockrColors.textMuted,
          ),
        ),
      ],
    );
  }
}

/// Quick-Access Pinned & Recent Accounts Card with 1-Click Copy right on Home.
class _QuickAccessVaultCard extends StatelessWidget {
  const _QuickAccessVaultCard({
    required this.accounts,
    required this.copiedId,
    required this.onCopy,
    required this.onOpen,
    required this.onAddFirst,
  });

  final List<Credential> accounts;
  final String? copiedId;
  final ValueChanged<Credential> onCopy;
  final ValueChanged<String> onOpen;
  final VoidCallback onAddFirst;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: LockrColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: LockrColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'QUICK ACCESS · PINNED & RECENT',
                style: LockrText.mono(
                  fontSize: 10.5,
                  color: LockrColors.textSecondary,
                  letterSpacing: 1.1,
                ),
              ),
              const Spacer(),
              Text(
                '1-CLICK COPY',
                style: LockrText.mono(
                  fontSize: 9.5,
                  color: LockrColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (accounts.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: LockrColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: LockrColors.border),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.key_outlined,
                    size: 20,
                    color: LockrColors.textMuted,
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Add your first account to pin daily logins right here.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: LockrColors.textSecondary,
                      ),
                    ),
                  ),
                  FilledButton(
                    onPressed: onAddFirst,
                    child: const Text('Add'),
                  ),
                ],
              ),
            )
          else
            ...accounts.map((cred) {
              final isCopied = copiedId == cred.id;
              final dotColor = cred.strengthScore >= 70
                  ? LockrColors.statusSafe
                  : cred.strengthScore >= 50
                      ? LockrColors.statusWarning
                      : LockrColors.statusDanger;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  onTap: () => onOpen(cred.id),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: LockrColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: LockrColors.border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: LockrColors.surfaceElevated,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: LockrColors.borderStrong),
                          ),
                          child: Text(
                            cred.title.isNotEmpty
                                ? cred.title.substring(0, 1).toUpperCase()
                                : '?',
                            style: LockrText.mono(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      cred.title,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  if (cred.isFavorite) ...[
                                    const SizedBox(width: 5),
                                    const Icon(
                                      Icons.star_rounded,
                                      size: 12,
                                      color: LockrColors.warmStone,
                                    ),
                                  ],
                                ],
                              ),
                              Text(
                                cred.username,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: LockrColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: dotColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton.icon(
                          onPressed: () => onCopy(cred),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            minimumSize: Size.zero,
                            side: BorderSide(
                              color: isCopied
                                  ? LockrColors.statusSafe
                                  : LockrColors.borderStrong,
                            ),
                          ),
                          icon: Icon(
                            isCopied ? Icons.check_rounded : Icons.copy_rounded,
                            size: 13,
                            color: isCopied
                                ? LockrColors.statusSafe
                                : LockrColors.textPrimary,
                          ),
                          label: Text(
                            isCopied ? 'COPIED' : 'COPY',
                            style: LockrText.mono(
                              fontSize: 10,
                              color: isCopied
                                  ? LockrColors.statusSafe
                                  : LockrColors.textPrimary,
                            ),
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

/// 2x2 Tactile Vulnerability Audit Matrix (replaces sparse vertical rows).
class _AuditAlertMatrix extends StatelessWidget {
  const _AuditAlertMatrix({
    required this.weakCount,
    required this.reusedCount,
    required this.agedCount,
    required this.no2faCount,
    required this.onSelect,
  });

  final int weakCount;
  final int reusedCount;
  final int agedCount;
  final int no2faCount;
  final ValueChanged<VaultAuditFilter> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _AuditCell(
                label: 'WEAK',
                count: weakCount,
                alertColor: LockrColors.statusDanger,
                onTap: () => onSelect(VaultAuditFilter.weak),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _AuditCell(
                label: 'REUSED',
                count: reusedCount,
                alertColor: LockrColors.statusDanger,
                onTap: () => onSelect(VaultAuditFilter.reused),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _AuditCell(
                label: 'AGED 6M+',
                count: agedCount,
                alertColor: LockrColors.statusWarning,
                onTap: () => onSelect(VaultAuditFilter.aged),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _AuditCell(
                label: 'NO 2FA',
                count: no2faCount,
                alertColor: LockrColors.statusWarning,
                onTap: () => onSelect(VaultAuditFilter.missing2fa),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _AuditCell extends StatelessWidget {
  const _AuditCell({
    required this.label,
    required this.count,
    required this.alertColor,
    required this.onTap,
  });

  final String label;
  final int count;
  final Color alertColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final active = count > 0;
    final accent = active ? alertColor : LockrColors.statusSafe;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: LockrColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active
                ? alertColor.withValues(alpha: 0.45)
                : LockrColors.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                ),
                const Icon(
                  Icons.north_east_rounded,
                  size: 13,
                  color: LockrColors.textMuted,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '$count',
              style: LockrText.mono(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: active ? LockrColors.pureWhite : LockrColors.textMuted,
                height: 1.0,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: LockrText.mono(
                fontSize: 9.5,
                color: LockrColors.textSecondary,
                letterSpacing: 0.7,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact Interactive Next Security Step card with inline 1-click Complete.
class _InteractiveNextStepCard extends StatelessWidget {
  const _InteractiveNextStepCard({
    required this.nextTask,
    required this.completed,
    required this.total,
    required this.onOpenHub,
    required this.onToggleComplete,
  });

  final ChecklistItem? nextTask;
  final int completed;
  final int total;
  final VoidCallback onOpenHub;
  final VoidCallback? onToggleComplete;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: LockrColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: LockrColors.borderStrong),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'NEXT HYGIENE STEP',
                style: LockrText.mono(
                  fontSize: 10,
                  color: LockrColors.slateBlue,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.0,
                ),
              ),
              const Spacer(),
              Text(
                '$completed/$total',
                style: LockrText.mono(
                  fontSize: 10,
                  color: LockrColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            nextTask?.title ?? 'All security tasks completed!',
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              height: 1.3,
            ),
          ),
          if (nextTask?.description != null) ...[
            const SizedBox(height: 6),
            Text(
              nextTask!.description!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: LockrColors.textSecondary,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              if (onToggleComplete != null)
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onToggleComplete,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    icon: const Icon(Icons.check_rounded, size: 15),
                    label: const Text('Mark Done'),
                  ),
                ),
              if (onToggleComplete != null) const SizedBox(width: 8),
              OutlinedButton(
                onPressed: onOpenHub,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
                child: const Text('All'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Proportionally tight Warm Stone Awareness Tip Card (Image 2 bottom-right style).
class _CompactWarmStoneTip extends StatelessWidget {
  const _CompactWarmStoneTip({
    required this.tip,
    required this.onOpenHub,
    this.badgeOverride,
  });

  final AwarenessTip? tip;
  final VoidCallback onOpenHub;
  final String? badgeOverride;

  @override
  Widget build(BuildContext context) {
    final badgeText = badgeOverride ??
        'DAILY TIP · ${tip?.category.toUpperCase() ?? 'SECURITY'}';
    return InkWell(
      onTap: onOpenHub,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: LockrColors.warmStone,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    badgeText,
                    overflow: TextOverflow.ellipsis,
                    style: LockrText.mono(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: LockrColors.warmStoneDark.withValues(alpha: 0.7),
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                Container(
                  width: 26,
                  height: 26,
                  decoration: const BoxDecoration(
                    color: LockrColors.warmStoneDark,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.north_east_rounded,
                    size: 14,
                    color: LockrColors.warmStone,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              tip?.title ?? 'Stay sharp online',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: LockrColors.warmStoneDark,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              tip?.summary ??
                  'Explore curated guides on phishing, suspicious links, and 2FA.',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: LockrColors.warmStoneDark.withValues(alpha: 0.78),
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sleek Full-Width Recent Activity Timeline Strip.
class _ActivityStripCard extends StatelessWidget {
  const _ActivityStripCard({
    required this.logs,
    required this.onViewAll,
  });

  final List<ActivityLog> logs;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 14, 14),
      decoration: BoxDecoration(
        color: LockrColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: LockrColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'RECENT SECURITY ACTIVITY',
                style: LockrText.mono(
                  fontSize: 10.5,
                  color: LockrColors.textSecondary,
                  letterSpacing: 1.1,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: onViewAll,
                child: Text(
                  'FULL AUDIT LOG →',
                  style: LockrText.mono(
                    fontSize: 10,
                    color: LockrColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          if (logs.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Text(
                'No security events recorded yet.',
                style: TextStyle(color: LockrColors.textMuted, fontSize: 12.5),
              ),
            )
          else
            ...logs.map(
              (log) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: LockrColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: LockrColors.border),
                      ),
                      child: Text(
                        log.eventType,
                        style: LockrText.mono(
                          fontSize: 9.5,
                          color: log.eventType == 'UNLOCK_FAIL'
                              ? LockrColors.statusDanger
                              : LockrColors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        log.description,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: LockrColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${log.createdAt.hour.toString().padLeft(2, '0')}:${log.createdAt.minute.toString().padLeft(2, '0')}',
                      style: LockrText.mono(
                        fontSize: 11,
                        color: LockrColors.textMuted,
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

class _HeroWireframePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = LockrColors.pureWhite.withValues(alpha: 0.11)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final center = Offset(size.width * 0.94, size.height * 0.06);
    canvas.drawCircle(center, size.width * 0.42, paint);
    canvas.drawCircle(center, size.width * 0.25, paint);
    canvas.drawLine(
      Offset(size.width * 0.48, 0),
      Offset(size.width, size.height * 0.5),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _WhiteArcRingPainter extends CustomPainter {
  _WhiteArcRingPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 5;

    final trackPaint = Paint()
      ..color = LockrColors.pureWhite.withValues(alpha: 0.2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5;

    final activePaint = Paint()
      ..color = LockrColors.pureWhite
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 5;

    canvas.drawCircle(center, radius, trackPaint);
    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        activePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WhiteArcRingPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
