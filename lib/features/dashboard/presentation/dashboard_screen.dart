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

/// Security Command Dashboard with a strict 4-tier visual hierarchy:
/// - Tier 1 (Hero): Unified Slate-Blue Security Score + Breakdown + Audit Pills
/// - Tier 2 (Analytics): Password Entropy Distribution Histogram
/// - Tier 3 (Action): Quick-Access Accounts + Next Hygiene Step + Warm Stone Tip
/// - Tier 4 (Footer): Quiet Recent Security Activity Strip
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
                    return _HierarchyDashboardBody(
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

class _HierarchyDashboardBody extends ConsumerStatefulWidget {
  const _HierarchyDashboardBody({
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
  ConsumerState<_HierarchyDashboardBody> createState() =>
      _HierarchyDashboardBodyState();
}

class _HierarchyDashboardBodyState
    extends ConsumerState<_HierarchyDashboardBody> {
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

    final quickAccounts = [...creds]..sort((a, b) {
        if (a.isFavorite != b.isFavorite) return a.isFavorite ? -1 : 1;
        return b.updatedAt.compareTo(a.updatedAt);
      });
    final topQuick = quickAccounts.take(4).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: Quiet utility bar + single primary white CTA
          Wrap(
            spacing: 16,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Security Command',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.4,
                      color: LockrColors.pureWhite,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: LockrColors.statusSafe,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'ZERO-KNOWLEDGE VAULT · $totalAccounts ACCOUNTS · ${(twoFaRatio * 100).round()}% 2FA',
                        style: LockrText.mono(
                          fontSize: 11.5,
                          color: LockrColors.textSecondary,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => context.go('/generator'),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: LockrColors.border),
                      foregroundColor: LockrColors.textSecondary,
                    ),
                    icon: const Icon(Icons.auto_awesome_outlined, size: 15),
                    label: const Text('Generator'),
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
          const SizedBox(height: 22),

          // Main 2-Row Flush Bento Layout
          LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = constraints.maxWidth >= 960;

              final heroCard = _UnifiedSecurityHeroCard(
                score: score,
                strengthFactor: strengthFactor,
                uniqueFactor: uniqueFactor,
                twoFaFreshFactor: twoFaFreshFactor,
                checklistFactor: checklistRatio,
                weakCount: weakCount,
                reusedCount: reusedCount,
                agedCount: agedCount,
                no2faCount: no2faCount,
                isWide: isDesktop,
                onSelectAudit: widget.onSelectAuditFilter,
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
                onViewAll: () => context.go('/vault'),
              );

              final nextStepCard = _SubtleNextStepCard(
                nextTask: nextTask,
                completed: completedChecklist,
                total: totalChecklist,
                onOpenHub: () => context.go('/hub'),
                onToggleComplete: nextTask != null && widget.hubRepo != null
                    ? () => widget.hubRepo!.toggleChecklistItem(nextTask)
                    : null,
              );

              final warmStoneTip = _EditorialWarmStoneTip(
                tip: featuredTip,
                badgeOverride: nudgeReason,
                onOpenHub: () => context.go('/hub'),
              );

              if (isDesktop) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ROW 1 (Tier 1 Hero [7] + Tier 2 Histogram [5])
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: 7, child: heroCard),
                          const SizedBox(width: 14),
                          Expanded(flex: 5, child: histogramCard),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // ROW 2 (Tier 3 Workspace: Quick Access [7] + Action Stack [5])
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: 7, child: quickAccessCard),
                          const SizedBox(width: 14),
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(child: nextStepCard),
                                const SizedBox(height: 14),
                                Expanded(child: warmStoneTip),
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
                  heroCard,
                  const SizedBox(height: 14),
                  histogramCard,
                  const SizedBox(height: 14),
                  quickAccessCard,
                  const SizedBox(height: 14),
                  nextStepCard,
                  const SizedBox(height: 14),
                  warmStoneTip,
                ],
              );
            },
          ),
          const SizedBox(height: 14),

          // TIER 4: Quiet Utility Activity Footer
          _QuietActivityFooter(
            logs: widget.logs,
            onViewAll: () => context.go('/logs'),
          ),
        ],
      ),
    );
  }
}

/// TIER 1 FOCAL ANCHOR:
/// Unified Slate-Blue Security Posture Hero combining oversized Score,
/// animated radial ring, 4-factor breakdown, and clickable Audit Pills.
class _UnifiedSecurityHeroCard extends StatelessWidget {
  const _UnifiedSecurityHeroCard({
    required this.score,
    required this.strengthFactor,
    required this.uniqueFactor,
    required this.twoFaFreshFactor,
    required this.checklistFactor,
    required this.weakCount,
    required this.reusedCount,
    required this.agedCount,
    required this.no2faCount,
    required this.isWide,
    required this.onSelectAudit,
  });

  final int? score;
  final double strengthFactor;
  final double uniqueFactor;
  final double twoFaFreshFactor;
  final double checklistFactor;
  final int weakCount;
  final int reusedCount;
  final int agedCount;
  final int no2faCount;
  final bool isWide;
  final ValueChanged<VaultAuditFilter> onSelectAudit;

  @override
  Widget build(BuildContext context) {
    final progress = score != null ? score! / 100.0 : 0.0;
    final tierLabel = score == null
        ? 'BASELINE'
        : score! >= 80
            ? 'STRONG POSTURE'
            : score! >= 50
                ? 'FAIR POSTURE'
                : 'ACTION REQUIRED';

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF566E94),
              Color(0xFF3E506E),
            ],
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _HeroWireframePainter()),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Top Eyebrow + Posture Pill
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'OVERALL SECURITY POSTURE',
                        style: LockrText.mono(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: LockrColors.pureWhite.withValues(alpha: 0.88),
                          letterSpacing: 1.1,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: LockrColors.canvas.withValues(alpha: 0.34),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          tierLabel,
                          style: LockrText.mono(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: LockrColors.pureWhite,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Middle: Giant Score + Ring (Left) | 4-Factor Breakdown (Right)
                  Builder(
                    builder: (context) {
                      final scoreCluster = Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 88,
                            height: 88,
                            child: TweenAnimationBuilder<double>(
                              tween: Tween<double>(begin: 0, end: progress),
                              duration: const Duration(milliseconds: 700),
                              curve: Curves.easeOutCubic,
                              builder: (context, val, _) => CustomPaint(
                                painter: _WhiteArcRingPainter(progress: val),
                                child: Center(
                                  child: Text(
                                    score?.toString() ?? '—',
                                    style: LockrText.mono(
                                      fontSize: 28,
                                      fontWeight: FontWeight.w700,
                                      color: LockrColors.pureWhite,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 18),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  score != null ? '$score%' : 'READY',
                                  style: LockrText.mono(
                                    fontSize: 30,
                                    fontWeight: FontWeight.w700,
                                    color: LockrColors.pureWhite,
                                    height: 1.0,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  score == null
                                      ? 'Add accounts to begin audit'
                                      : 'Weighted vault health index',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: LockrColors.pureWhite
                                        .withValues(alpha: 0.88),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );

                      final breakdown = Column(
                        children: [
                          _FactorMiniBar(
                            label: 'STRENGTH',
                            value: strengthFactor,
                          ),
                          const SizedBox(height: 8),
                          _FactorMiniBar(
                            label: 'UNIQUENESS',
                            value: uniqueFactor,
                          ),
                          const SizedBox(height: 8),
                          _FactorMiniBar(
                            label: '2FA & AGE',
                            value: twoFaFreshFactor,
                          ),
                          const SizedBox(height: 8),
                          _FactorMiniBar(
                            label: 'CHECKLIST',
                            value: checklistFactor,
                          ),
                        ],
                      );

                      if (isWide) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(flex: 5, child: scoreCluster),
                            const SizedBox(width: 22),
                            Expanded(flex: 5, child: breakdown),
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          scoreCluster,
                          const SizedBox(height: 18),
                          breakdown,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 22),

                  // Bottom Dock: 4 Clickable Vault Audit Pills directly inside the Hero
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: LockrColors.canvas.withValues(alpha: 0.36),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _HeroAuditPill(
                            label: 'WEAK',
                            count: weakCount,
                            alertColor: LockrColors.statusDanger,
                            onTap: () => onSelectAudit(VaultAuditFilter.weak),
                          ),
                        ),
                        Expanded(
                          child: _HeroAuditPill(
                            label: 'REUSED',
                            count: reusedCount,
                            alertColor: LockrColors.statusDanger,
                            onTap: () => onSelectAudit(VaultAuditFilter.reused),
                          ),
                        ),
                        Expanded(
                          child: _HeroAuditPill(
                            label: 'AGED 6M+',
                            count: agedCount,
                            alertColor: LockrColors.statusWarning,
                            onTap: () => onSelectAudit(VaultAuditFilter.aged),
                          ),
                        ),
                        Expanded(
                          child: _HeroAuditPill(
                            label: 'NO 2FA',
                            count: no2faCount,
                            alertColor: LockrColors.statusWarning,
                            onTap: () =>
                                onSelectAudit(VaultAuditFilter.missing2fa),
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
    );
  }
}

class _HeroAuditPill extends StatelessWidget {
  const _HeroAuditPill({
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
    final hasIssue = count > 0;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: hasIssue ? alertColor : LockrColors.statusSafe,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                '$count $label',
                overflow: TextOverflow.ellipsis,
                style: LockrText.mono(
                  fontSize: 11.5,
                  fontWeight: hasIssue ? FontWeight.w700 : FontWeight.w500,
                  color: hasIssue
                      ? LockrColors.pureWhite
                      : LockrColors.pureWhite.withValues(alpha: 0.82),
                ),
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
    required this.value,
  });

  final String label;
  final double value;

  @override
  Widget build(BuildContext context) {
    final pct = (value.clamp(0.0, 1.0) * 100).round();
    return Row(
      children: [
        SizedBox(
          width: 86,
          child: Text(
            label,
            style: LockrText.mono(
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              color: LockrColors.pureWhite.withValues(alpha: 0.92),
            ),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: value.clamp(0.0, 1.0),
              minHeight: 5,
              backgroundColor: LockrColors.pureWhite.withValues(alpha: 0.2),
              color: LockrColors.pureWhite,
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 38,
          child: Text(
            '$pct%',
            textAlign: TextAlign.right,
            style: LockrText.mono(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: LockrColors.pureWhite,
            ),
          ),
        ),
      ],
    );
  }
}

/// TIER 2 SUPPORTING VISUAL:
/// Clean Monochrome + Semantic Password Entropy Distribution Histogram.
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
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: LockrColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: LockrColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ENTROPY DISTRIBUTION',
                    style: LockrText.mono(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: LockrColors.textPrimary,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    total == 0
                        ? 'Awaiting vault credentials'
                        : '$total credentials across 4 strength tiers',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: LockrColors.textSecondary,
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
                      color: LockrColors.statusDanger.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: LockrColors.statusDanger.withValues(alpha: 0.35),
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
          const SizedBox(height: 16),

          SizedBox(
            height: 158,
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
                const SizedBox(width: 12),
                Expanded(
                  child: _HistogramBar(
                    label: '70–84',
                    tier: 'STRONG',
                    count: strong,
                    ratio: strong / maxBand,
                    color: LockrColors.slateBlue,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _HistogramBar(
                    label: '50–69',
                    tier: 'FAIR',
                    count: fair,
                    ratio: fair / maxBand,
                    color: LockrColors.warmStone,
                  ),
                ),
                const SizedBox(width: 12),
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
          const SizedBox(height: 14),

          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: SizedBox(
              height: 4,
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
    final targetHeight = count == 0 ? 5.0 : (ratio.clamp(0.16, 1.0) * 76.0);
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text(
          '$count',
          style: LockrText.mono(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: count == 0 ? LockrColors.textMuted : LockrColors.pureWhite,
          ),
        ),
        const SizedBox(height: 6),
        TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 4, end: targetHeight),
          duration: const Duration(milliseconds: 550),
          curve: Curves.easeOutCubic,
          builder: (context, h, _) => Container(
            width: 36,
            height: h,
            decoration: BoxDecoration(
              color: count == 0 ? LockrColors.borderStrong : color,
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
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: LockrColors.textPrimary,
          ),
        ),
        Text(
          label,
          style: LockrText.mono(
            fontSize: 10,
            color: LockrColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

/// TIER 3 WORKSPACE (LEFT):
/// Clean, low-noise Quick-Access Accounts list with ghost copy buttons.
class _QuickAccessVaultCard extends StatelessWidget {
  const _QuickAccessVaultCard({
    required this.accounts,
    required this.copiedId,
    required this.onCopy,
    required this.onOpen,
    required this.onAddFirst,
    required this.onViewAll,
  });

  final List<Credential> accounts;
  final String? copiedId;
  final ValueChanged<Credential> onCopy;
  final ValueChanged<String> onOpen;
  final VoidCallback onAddFirst;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: LockrColors.surface,
        borderRadius: BorderRadius.circular(12),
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
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: LockrColors.textPrimary,
                  letterSpacing: 1.0,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: onViewAll,
                style: TextButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'OPEN VAULT →',
                  style: LockrText.mono(
                    fontSize: 11,
                    color: LockrColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (accounts.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 36),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.key_outlined,
                      size: 26,
                      color: LockrColors.textMuted,
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'No accounts saved yet',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: LockrColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: onAddFirst,
                      icon: const Icon(Icons.add, size: 15),
                      label: const Text('Add First Account'),
                    ),
                  ],
                ),
              ),
            )
          else
            ...accounts.asMap().entries.map((entry) {
              final idx = entry.key;
              final cred = entry.value;
              final isCopied = copiedId == cred.id;
              final dotColor = cred.strengthScore >= 70
                  ? LockrColors.statusSafe
                  : cred.strengthScore >= 50
                      ? LockrColors.statusWarning
                      : LockrColors.statusDanger;

              return Column(
                children: [
                  if (idx > 0)
                    const Divider(height: 1, color: LockrColors.border),
                  InkWell(
                    onTap: () => onOpen(cred.id),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 11,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: LockrColors.surfaceSubtle,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: LockrColors.border),
                            ),
                            child: Text(
                              cred.title.isNotEmpty
                                  ? cred.title.substring(0, 1).toUpperCase()
                                  : '?',
                              style: LockrText.mono(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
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
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w600,
                                          color: LockrColors.pureWhite,
                                        ),
                                      ),
                                    ),
                                    if (cred.isFavorite) ...[
                                      const SizedBox(width: 6),
                                      const Icon(
                                        Icons.star_rounded,
                                        size: 14,
                                        color: LockrColors.warmStone,
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  cred.username,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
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
                          const SizedBox(width: 12),
                          IconButton(
                            tooltip: 'Copy password',
                            onPressed: () => onCopy(cred),
                            icon: Icon(
                              isCopied
                                  ? Icons.check_rounded
                                  : Icons.copy_rounded,
                              size: 16,
                              color: isCopied
                                  ? LockrColors.statusSafe
                                  : LockrColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            }),
        ],
      ),
    );
  }
}

/// TIER 3 WORKSPACE (RIGHT TOP):
/// Refined Next Hygiene Step with subdued secondary action so it doesn't
/// compete with the primary Hero or top CTA.
class _SubtleNextStepCard extends StatelessWidget {
  const _SubtleNextStepCard({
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
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: LockrColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: LockrColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'NEXT HYGIENE STEP',
                    style: LockrText.mono(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: LockrColors.textSecondary,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '$completed/$total DONE',
                    style: LockrText.mono(
                      fontSize: 11,
                      color: LockrColors.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                nextTask?.title ?? 'All security tasks completed!',
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                  color: LockrColors.pureWhite,
                  height: 1.35,
                ),
              ),
              if (nextTask?.description != null) ...[
                const SizedBox(height: 6),
                Text(
                  nextTask!.description!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: LockrColors.textSecondary,
                    height: 1.45,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              if (onToggleComplete != null)
                FilledButton.icon(
                  onPressed: onToggleComplete,
                  style: FilledButton.styleFrom(
                    backgroundColor: LockrColors.surfaceElevated,
                    foregroundColor: LockrColors.pureWhite,
                    side: const BorderSide(color: LockrColors.borderStrong),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                  ),
                  icon: const Icon(
                    Icons.check_rounded,
                    size: 15,
                    color: LockrColors.statusSafe,
                  ),
                  label: const Text('Mark Done'),
                ),
              const Spacer(),
              TextButton(
                onPressed: onOpenHub,
                child: Text(
                  'CHECKLIST →',
                  style: LockrText.mono(
                    fontSize: 10,
                    color: LockrColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// TIER 3 WORKSPACE (RIGHT BOTTOM):
/// Editorial Warm Stone Contextual Tip (single warm accent anchoring bottom-right).
class _EditorialWarmStoneTip extends StatelessWidget {
  const _EditorialWarmStoneTip({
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
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: LockrColors.warmStone,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    badgeText,
                    overflow: TextOverflow.ellipsis,
                    style: LockrText.mono(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: LockrColors.warmStoneDark.withValues(alpha: 0.78),
                      letterSpacing: 0.9,
                    ),
                  ),
                ),
                Container(
                  width: 28,
                  height: 28,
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
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 10),
                Text(
                  tip?.title ?? 'Stay sharp online',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: LockrColors.warmStoneDark,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  tip?.summary ??
                      'Explore curated guides on phishing, suspicious links, and 2FA.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: LockrColors.warmStoneDark.withValues(alpha: 0.88),
                    height: 1.45,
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

/// TIER 4 QUIET UTILITY FOOTER:
/// Subdued surface (`#101013`) sitting calmly below the primary workspace.
class _QuietActivityFooter extends StatelessWidget {
  const _QuietActivityFooter({
    required this.logs,
    required this.onViewAll,
  });

  final List<ActivityLog> logs;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 16, 14),
      decoration: BoxDecoration(
        color: LockrColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: LockrColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'RECENT ACTIVITY',
                style: LockrText.mono(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: LockrColors.textSecondary,
                  letterSpacing: 1.0,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: onViewAll,
                style: TextButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'FULL AUDIT LOG →',
                  style: LockrText.mono(
                    fontSize: 11,
                    color: LockrColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (logs.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No security events recorded yet.',
                style:
                    TextStyle(color: LockrColors.textSecondary, fontSize: 13),
              ),
            )
          else
            ...logs.map(
              (log) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    SizedBox(
                      width: 154,
                      child: Text(
                        log.eventType,
                        overflow: TextOverflow.ellipsis,
                        style: LockrText.mono(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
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
                          fontSize: 13,
                          color: LockrColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '${log.createdAt.hour.toString().padLeft(2, '0')}:${log.createdAt.minute.toString().padLeft(2, '0')}',
                      style: LockrText.mono(
                        fontSize: 11.5,
                        color: LockrColors.textSecondary,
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
      ..color = LockrColors.pureWhite.withValues(alpha: 0.1)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final center = Offset(size.width * 0.96, size.height * 0.08);
    canvas.drawCircle(center, size.width * 0.34, paint);
    canvas.drawCircle(center, size.width * 0.20, paint);
    canvas.drawLine(
      Offset(size.width * 0.60, 0),
      Offset(size.width, size.height * 0.52),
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
