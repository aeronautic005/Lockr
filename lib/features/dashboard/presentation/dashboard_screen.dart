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

/// Flux OS–inspired sculptural pitch-black Security Dashboard.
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
                  stream: db.watchRecentActivity(limit: 120),
                  builder: (context, logSnap) {
                    final logs = logSnap.data ?? const <ActivityLog>[];
                    return _FluxDashboardBody(
                      credentials: creds,
                      checklist: checklist,
                      tips: tips,
                      logs: logs,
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

class _FluxDashboardBody extends ConsumerStatefulWidget {
  const _FluxDashboardBody({
    required this.credentials,
    required this.checklist,
    required this.tips,
    required this.logs,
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
  final VaultRepository? vaultRepo;
  final SecurityHubRepository? hubRepo;
  final int clipboardSeconds;
  final ValueChanged<VaultAuditFilter> onSelectAuditFilter;
  final ValueChanged<String> onOpenCredential;

  @override
  ConsumerState<_FluxDashboardBody> createState() => _FluxDashboardBodyState();
}

class _FluxDashboardBodyState extends ConsumerState<_FluxDashboardBody> {
  String? _copiedCredId;
  Timer? _copiedTimer;
  int _hubTab = 0; // 0 = Checklist, 1 = Daily Tip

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
    final logs = widget.logs;
    final totalAccounts = creds.length;

    final completedChecklist = checklist.where((c) => c.isCompleted).length;
    final totalChecklist = checklist.length;
    final pendingTasks = checklist.where((c) => !c.isCompleted).take(3).toList();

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

    final checklistRatio =
        totalChecklist == 0 ? 0.0 : completedChecklist / totalChecklist;
    final avgStrength = totalAccounts == 0
        ? 0.0
        : creds.map((c) => c.strengthScore).fold<int>(0, (a, b) => a + b) /
            totalAccounts;

    final double securityScore;
    if (totalAccounts == 0) {
      securityScore = 0;
    } else {
      final uniqueRatio = (totalAccounts - reusedCount) / totalAccounts;
      final freshRatio = (totalAccounts - agedCount) / totalAccounts;
      final twoFaRatio = (totalAccounts - no2faCount) / totalAccounts;
      securityScore = ((avgStrength * 0.40) +
              (uniqueRatio * 100 * 0.25) +
              (((freshRatio + twoFaRatio) / 2) * 100 * 0.15) +
              (checklistRatio * 100 * 0.20))
          .clamp(0.0, 100.0);
    }

    final twoFaPct = totalAccounts == 0
        ? 0
        : (((totalAccounts - no2faCount) / totalAccounts) * 100).round();

    // Contextual awareness tip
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

    // Top 3 Pinned / Recent accounts for the "Your Vault" hero card
    final topAccounts = ([...creds]..sort((a, b) {
          if (a.isFavorite != b.isFavorite) return a.isFavorite ? -1 : 1;
          return b.updatedAt.compareTo(a.updatedAt);
        }))
        .take(3)
        .toList();

    // Last 7 days activity counts for the right-rail wave sparkline
    final now = DateTime.now();
    final dayLabels = <String>[];
    final dayCounts = <int>[];
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    for (var offset = 6; offset >= 0; offset--) {
      final d = now.subtract(Duration(days: offset));
      dayLabels.add(weekdays[d.weekday - 1]);
      final count = logs
          .where((l) =>
              l.createdAt.year == d.year &&
              l.createdAt.month == d.month &&
              l.createdAt.day == d.day)
          .length;
      dayCounts.add(count);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isDesktop = constraints.maxWidth >= 980;

          final yourVaultCard = _YourVaultHeroCard(
            totalAccounts: totalAccounts,
            securityScore: securityScore.round(),
            twoFaPct: twoFaPct,
            completedChecklist: completedChecklist,
            totalChecklist: totalChecklist,
            accounts: topAccounts,
            copiedId: _copiedCredId,
            onCopy: _quickCopy,
            onOpenAccount: widget.onOpenCredential,
            onAddAccount: () => context.go('/vault'),
          );

          final utilizationCard = _VaultHealthArcCard(
            score: securityScore,
            totalAccounts: totalAccounts,
            weakCount: weakCount,
            reusedCount: reusedCount,
            agedCount: agedCount,
            no2faCount: no2faCount,
            onSelectAudit: widget.onSelectAuditFilter,
          );

          final hubCard = _SecurityHubCard(
            activeTab: _hubTab,
            onTabChanged: (t) => setState(() => _hubTab = t),
            pendingTasks: pendingTasks,
            completedChecklist: completedChecklist,
            totalChecklist: totalChecklist,
            featuredTip: featuredTip,
            onToggleTask: widget.hubRepo == null
                ? null
                : (item) => widget.hubRepo!.toggleChecklistItem(item),
            onOpenHub: () => context.go('/hub'),
          );

          final rightRailCard = _RightTelemetryRail(
            dayLabels: dayLabels,
            dayCounts: dayCounts,
            avgStrength: avgStrength,
            totalAccounts: totalAccounts,
            strongCount: strongCount,
            fairCount: fairCount,
            weakCount: weakCount,
            onOpenLogs: () => context.go('/logs'),
          );

          if (isDesktop) {
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Main Stage (Left 7 cols)
                  Expanded(
                    flex: 7,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        yourVaultCard,
                        const SizedBox(height: 16),
                        Expanded(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: utilizationCard),
                              const SizedBox(width: 16),
                              Expanded(child: hubCard),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),

                  // Sculptural Right Rail (Right 4 cols)
                  Expanded(
                    flex: 4,
                    child: rightRailCard,
                  ),
                ],
              ),
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              yourVaultCard,
              const SizedBox(height: 14),
              utilizationCard,
              const SizedBox(height: 14),
              hubCard,
              const SizedBox(height: 14),
              rightRailCard,
            ],
          );
        },
      ),
    );
  }
}

/// FLUX CARD DECORATION HELPER
BoxDecoration _fluxCardDecoration({Color color = const Color(0xFF141418)}) {
  return BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: const Color(0xFF23232A), width: 1),
  );
}

/// 1. TOP-LEFT WIDE CARD ("Your Nodes" -> "Your Vault")
class _YourVaultHeroCard extends StatelessWidget {
  const _YourVaultHeroCard({
    required this.totalAccounts,
    required this.securityScore,
    required this.twoFaPct,
    required this.completedChecklist,
    required this.totalChecklist,
    required this.accounts,
    required this.copiedId,
    required this.onCopy,
    required this.onOpenAccount,
    required this.onAddAccount,
  });

  final int totalAccounts;
  final int securityScore;
  final int twoFaPct;
  final int completedChecklist;
  final int totalChecklist;
  final List<Credential> accounts;
  final String? copiedId;
  final ValueChanged<Credential> onCopy;
  final ValueChanged<String> onOpenAccount;
  final VoidCallback onAddAccount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: _fluxCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Row
          Row(
            children: [
              const Text(
                'Your Vault',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                  color: LockrColors.pureWhite,
                  letterSpacing: -0.3,
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: onAddAccount,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E1E24),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFF2E2E36)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add, size: 14, color: LockrColors.pureWhite),
                      SizedBox(width: 5),
                      Text(
                        'Add Account',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: LockrColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Sculpted Badge + 3 Headline KPI Metrics (Flux top strip)
          Wrap(
            spacing: 24,
            runSpacing: 16,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Sculpted Dark Metallic Shield Badge with Count Pill
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color(0xFF3A3A44),
                              Color(0xFF1A1A20),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: LockrColors.pureWhite.withValues(alpha: 0.16),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.45),
                              blurRadius: 12,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.shield_outlined,
                          size: 26,
                          color: LockrColors.pureWhite,
                        ),
                      ),
                      Positioned(
                        right: -5,
                        bottom: -5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF101014),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFF32323C)),
                          ),
                          child: Text(
                            '$totalAccounts',
                            style: LockrText.mono(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: LockrColors.pureWhite,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 22),
                  _FluxHeadlineMetric(
                    label: 'Security Score',
                    value: totalAccounts == 0 ? '—' : '$securityScore',
                    unit: '/100',
                  ),
                  const SizedBox(width: 28),
                  _FluxHeadlineMetric(
                    label: '2FA Coverage',
                    value: '$twoFaPct%',
                    unit: 'protected',
                  ),
                ],
              ),
              _FluxHeadlineMetric(
                label: 'Hygiene Checklist',
                value: '$completedChecklist/$totalChecklist',
                unit: 'done',
                alignEnd: true,
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Inner Dark Glass List of Accounts (Flux's Stratus / Nimbus rows)
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF0E0E12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF1E1E25)),
            ),
            child: accounts.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(22),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.key_outlined,
                          size: 20,
                          color: LockrColors.textSecondary,
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'Your encrypted vault is ready — add your first account to populate live health telemetry.',
                            style: TextStyle(
                              fontSize: 13,
                              color: LockrColors.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        FilledButton(
                          onPressed: onAddAccount,
                          child: const Text('Add First'),
                        ),
                      ],
                    ),
                  )
                : Column(
                    children: accounts.asMap().entries.map((entry) {
                      final i = entry.key;
                      final cred = entry.value;
                      final isCopied = copiedId == cred.id;
                      final score = cred.strengthScore;
                      final pillBg = score >= 70
                          ? const Color(0xFF173A26)
                          : score >= 50
                              ? const Color(0xFF3A3017)
                              : const Color(0xFF3D1A1E);
                      final pillFg = score >= 70
                          ? const Color(0xFF6EE7A0)
                          : score >= 50
                              ? const Color(0xFFE5C068)
                              : const Color(0xFFF07B7B);
                      final pillText = score >= 70
                          ? 'STRONG · $score'
                          : score >= 50
                              ? 'FAIR · $score'
                              : 'WEAK · $score';

                      return Column(
                        children: [
                          if (i > 0)
                            const Divider(height: 1, color: Color(0xFF1C1C23)),
                          InkWell(
                            onTap: () => onOpenAccount(cred.id),
                            borderRadius: BorderRadius.circular(12),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 13,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 28,
                                    height: 28,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: LockrColors.pureWhite,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      cred.title.isNotEmpty
                                          ? cred.title
                                              .substring(0, 1)
                                              .toUpperCase()
                                          : '?',
                                      style: LockrText.mono(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: LockrColors.canvas,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                cred.title,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600,
                                                  color: LockrColors.pureWhite,
                                                ),
                                              ),
                                            ),
                                            if (cred.isFavorite) ...[
                                              const SizedBox(width: 6),
                                              const Icon(
                                                Icons.star_rounded,
                                                size: 13,
                                                color: LockrColors.warmStone,
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          cred.username,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: LockrColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  // Flux-style glowing status pill
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: pillBg,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 6,
                                          height: 6,
                                          decoration: BoxDecoration(
                                            color: pillFg,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          pillText,
                                          style: LockrText.mono(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                            color: pillFg,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    tooltip: 'Copy password',
                                    onPressed: () => onCopy(cred),
                                    icon: Icon(
                                      isCopied
                                          ? Icons.check_rounded
                                          : Icons.copy_rounded,
                                      size: 16,
                                      color: isCopied
                                          ? const Color(0xFF6EE7A0)
                                          : LockrColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    }).toList(),
                  ),
          ),
        ],
      ),
    );
  }
}

class _FluxHeadlineMetric extends StatelessWidget {
  const _FluxHeadlineMetric({
    required this.label,
    required this.value,
    required this.unit,
    this.alignEnd = false,
  });

  final String label;
  final String value;
  final String unit;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: LockrColors.textSecondary,
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              value,
              style: LockrText.mono(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: LockrColors.pureWhite,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              unit,
              style: const TextStyle(
                fontSize: 12,
                color: LockrColors.textMuted,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 2. BOTTOM-LEFT CARD ("Node Utilization" -> "Vault Health")
/// Glowing white semicircular arc gauge + 2x2 mini-ring vulnerability panel.
class _VaultHealthArcCard extends StatelessWidget {
  const _VaultHealthArcCard({
    required this.score,
    required this.totalAccounts,
    required this.weakCount,
    required this.reusedCount,
    required this.agedCount,
    required this.no2faCount,
    required this.onSelectAudit,
  });

  final double score;
  final int totalAccounts;
  final int weakCount;
  final int reusedCount;
  final int agedCount;
  final int no2faCount;
  final ValueChanged<VaultAuditFilter> onSelectAudit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: _fluxCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Header
          Row(
            children: [
              _DarkMetallicCircleIcon(icon: Icons.radar_rounded),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Vault Health',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: LockrColors.pureWhite,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Security posture & vulnerability audit',
                      style: TextStyle(
                        fontSize: 12,
                        color: LockrColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Semicircular Glowing White Arc Gauge (Flux "%13.5" centerpiece)
          SizedBox(
            height: 128,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: score / 100.0),
              duration: const Duration(milliseconds: 750),
              curve: Curves.easeOutCubic,
              builder: (context, progress, _) => CustomPaint(
                painter: _GlowingSemiArcPainter(progress: progress),
                child: Align(
                  alignment: const Alignment(0, 0.55),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        totalAccounts == 0
                            ? '—'
                            : '${(progress * 100).round()}%',
                        style: LockrText.mono(
                          fontSize: 34,
                          fontWeight: FontWeight.w700,
                          color: LockrColors.pureWhite,
                          height: 1.0,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'by $totalAccounts ${totalAccounts == 1 ? 'account' : 'accounts'}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: LockrColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Inner Dark 2x2 Mini-Ring Audit Panel (Flux CPU/RAM/HDD style)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF0E0E12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF1E1E25)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _MiniRingStat(
                        count: weakCount,
                        total: totalAccounts,
                        title: 'Weak',
                        subtitle: 'Score < 50',
                        ringColor: weakCount > 0
                            ? LockrColors.statusDanger
                            : LockrColors.statusSafe,
                        onTap: () => onSelectAudit(VaultAuditFilter.weak),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _MiniRingStat(
                        count: reusedCount,
                        total: totalAccounts,
                        title: 'Reused',
                        subtitle: 'Duplicates',
                        ringColor: reusedCount > 0
                            ? LockrColors.statusDanger
                            : LockrColors.statusSafe,
                        onTap: () => onSelectAudit(VaultAuditFilter.reused),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _MiniRingStat(
                        count: agedCount,
                        total: totalAccounts,
                        title: 'Aged',
                        subtitle: '6+ months',
                        ringColor: agedCount > 0
                            ? LockrColors.statusWarning
                            : LockrColors.statusSafe,
                        onTap: () => onSelectAudit(VaultAuditFilter.aged),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _MiniRingStat(
                        count: no2faCount,
                        total: totalAccounts,
                        title: 'No 2FA',
                        subtitle: 'Unprotected',
                        ringColor: no2faCount > 0
                            ? LockrColors.statusWarning
                            : LockrColors.statusSafe,
                        onTap: () => onSelectAudit(VaultAuditFilter.missing2fa),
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

class _MiniRingStat extends StatelessWidget {
  const _MiniRingStat({
    required this.count,
    required this.total,
    required this.title,
    required this.subtitle,
    required this.ringColor,
    required this.onTap,
  });

  final int count;
  final int total;
  final String title;
  final String subtitle;
  final Color ringColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ratio = total == 0 ? 0.0 : (count / total).clamp(0.0, 1.0);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
        child: Row(
          children: [
            SizedBox(
              width: 36,
              height: 36,
              child: CustomPaint(
                painter: _MiniCirclePainter(
                  progress: count == 0 ? 0 : math.max(ratio, 0.18),
                  color: ringColor,
                ),
                child: Center(
                  child: Text(
                    '$count',
                    style: LockrText.mono(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: LockrColors.pureWhite,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: LockrColors.pureWhite,
                    ),
                  ),
                  Text(
                    subtitle,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: LockrColors.textSecondary,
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

/// 3. BOTTOM-CENTER CARD ("Rewards" -> "Security Hub")
/// Pill-tab switcher (Checklist | Daily Tip) + Flux white bottom CTA button.
class _SecurityHubCard extends StatelessWidget {
  const _SecurityHubCard({
    required this.activeTab,
    required this.onTabChanged,
    required this.pendingTasks,
    required this.completedChecklist,
    required this.totalChecklist,
    required this.featuredTip,
    required this.onToggleTask,
    required this.onOpenHub,
  });

  final int activeTab;
  final ValueChanged<int> onTabChanged;
  final List<ChecklistItem> pendingTasks;
  final int completedChecklist;
  final int totalChecklist;
  final AwarenessTip? featuredTip;
  final ValueChanged<ChecklistItem>? onToggleTask;
  final VoidCallback onOpenHub;

  @override
  Widget build(BuildContext context) {
    final boost = totalChecklist == 0
        ? 0
        : ((completedChecklist / totalChecklist) * 20).round();

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: _fluxCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  _DarkMetallicCircleIcon(icon: Icons.verified_user_outlined),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Security Hub',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: LockrColors.pureWhite,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Hygiene checklist & awareness guide',
                          style: TextStyle(
                            fontSize: 12,
                            color: LockrColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Flux-style Pill Tabs
              Row(
                children: [
                  _FluxPillTab(
                    badge: '✓',
                    label: 'Checklist',
                    active: activeTab == 0,
                    onTap: () => onTabChanged(0),
                  ),
                  const SizedBox(width: 8),
                  _FluxPillTab(
                    badge: 'i',
                    label: 'Daily Tip',
                    active: activeTab == 1,
                    onTap: () => onTabChanged(1),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              if (activeTab == 0) ...[
                if (pendingTasks.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'All security hygiene tasks completed!',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: Color(0xFF6EE7A0),
                      ),
                    ),
                  )
                else
                  ...pendingTasks.map(
                    (task) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: InkWell(
                        onTap: onToggleTask == null
                            ? null
                            : () => onToggleTask!(task),
                        borderRadius: BorderRadius.circular(8),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.radio_button_unchecked_rounded,
                              size: 16,
                              color: LockrColors.textSecondary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                task.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: LockrColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                const Divider(height: 22, color: Color(0xFF23232A)),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Score Boost',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: LockrColors.textSecondary,
                      ),
                    ),
                    Text(
                      '+$boost / 20 pts  ($completedChecklist/$totalChecklist)',
                      style: LockrText.mono(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: LockrColors.pureWhite,
                      ),
                    ),
                  ],
                ),
              ] else ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0E0E12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF22222A)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (featuredTip?.category ?? 'SECURITY').toUpperCase(),
                        style: LockrText.mono(
                          fontSize: 10,
                          color: LockrColors.warmStone,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        featuredTip?.title ?? 'Stay sharp online',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: LockrColors.pureWhite,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        featuredTip?.summary ??
                            'Explore curated guides on phishing, links, and 2FA.',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: LockrColors.textSecondary,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 18),

          // Flux-style bottom CTA dock ("Run a node in Flux network" + pure-white button)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Strengthen your personal security posture',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  color: LockrColors.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: onOpenHub,
                style: FilledButton.styleFrom(
                  backgroundColor: LockrColors.pureWhite,
                  foregroundColor: LockrColors.canvas,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Open Security Hub',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(width: 6),
                    Icon(Icons.arrow_forward_rounded, size: 16),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FluxPillTab extends StatelessWidget {
  const _FluxPillTab({
    required this.badge,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String badge;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: active ? LockrColors.pureWhite : const Color(0xFF1A1A20),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: active ? LockrColors.pureWhite : const Color(0xFF282830),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 16,
              height: 16,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active
                    ? LockrColors.canvas
                    : const Color(0xFF2C2C34),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                badge,
                style: LockrText.mono(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: LockrColors.pureWhite,
                ),
              ),
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                color: active
                    ? LockrColors.canvas
                    : LockrColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 4. RIGHT FULL-HEIGHT RAIL (Flux Node Count + Resources Ring + Total Cores Bars)
class _RightTelemetryRail extends StatelessWidget {
  const _RightTelemetryRail({
    required this.dayLabels,
    required this.dayCounts,
    required this.avgStrength,
    required this.totalAccounts,
    required this.strongCount,
    required this.fairCount,
    required this.weakCount,
    required this.onOpenLogs,
  });

  final List<String> dayLabels;
  final List<int> dayCounts;
  final double avgStrength;
  final int totalAccounts;
  final int strongCount;
  final int fairCount;
  final int weakCount;
  final VoidCallback onOpenLogs;

  @override
  Widget build(BuildContext context) {
    final todayEvents = dayCounts.isNotEmpty ? dayCounts.last : 0;
    final avgPct = avgStrength.round();
    final tierLabel = avgPct >= 80
        ? 'ELITE'
        : avgPct >= 65
            ? 'STRONG'
            : avgPct >= 45
                ? 'FAIR'
                : 'WEAK';

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: _fluxCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Top: Vault Activity 7-Day Wave Sparkline (Flux Node Count style)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Text(
                    'Vault Activity',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: LockrColors.pureWhite,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: onOpenLogs,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      'LOGS →',
                      style: LockrText.mono(
                        fontSize: 10.5,
                        color: LockrColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 92,
                child: CustomPaint(
                  painter: _FluxWaveChartPainter(counts: dayCounts),
                  child: Align(
                    alignment: const Alignment(0.92, -0.85),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0E0E12),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFF2E2E38)),
                      ),
                      child: Text(
                        '$todayEvents today',
                        style: LockrText.mono(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: LockrColors.pureWhite,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: dayLabels.asMap().entries.map((entry) {
                  final isToday = entry.key == dayLabels.length - 1;
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isToday ? LockrColors.pureWhite : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      entry.value,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight:
                            isToday ? FontWeight.w700 : FontWeight.w400,
                        color: isToday
                            ? LockrColors.canvas
                            : LockrColors.textSecondary,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),

          const Divider(height: 28, color: Color(0xFF22222A)),

          // Middle: Sculptural Circular Radial Gauge ("Resources" -> "Strength Index")
          Column(
            children: [
              Row(
                children: [
                  _DarkMetallicCircleIcon(icon: Icons.bolt_rounded),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Strength Index',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: LockrColors.pureWhite,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Average password entropy score',
                          style: TextStyle(
                            fontSize: 12,
                            color: LockrColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: 168,
                height: 168,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: avgStrength / 100.0),
                  duration: const Duration(milliseconds: 750),
                  curve: Curves.easeOutCubic,
                  builder: (context, val, _) => CustomPaint(
                    painter: _FluxBezelDialPainter(progress: val),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            tierLabel,
                            style: LockrText.mono(
                              fontSize: 10,
                              color: LockrColors.textSecondary,
                              letterSpacing: 2.0,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${(val * 100).round()}%',
                            style: LockrText.mono(
                              fontSize: 32,
                              fontWeight: FontWeight.w700,
                              color: LockrColors.pureWhite,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // Bottom: Dark Capsule Progress Bars ("Total Cores" -> "Password Tiers")
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF0E0E12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF1E1E25)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.layers_outlined,
                      size: 15,
                      color: LockrColors.textSecondary,
                    ),
                    const SizedBox(width: 7),
                    const Text(
                      'Total Accounts:',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: LockrColors.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF18181F),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFF2C2C36)),
                      ),
                      child: Text(
                        '$totalAccounts',
                        style: LockrText.mono(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: LockrColors.pureWhite,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _FluxSilverBarRow(
                  badge: 'S',
                  label: 'Strong',
                  count: strongCount,
                  total: totalAccounts,
                  fillColor: LockrColors.pureWhite,
                ),
                const SizedBox(height: 10),
                _FluxSilverBarRow(
                  badge: 'F',
                  label: 'Fair',
                  count: fairCount,
                  total: totalAccounts,
                  fillColor: LockrColors.warmStone,
                ),
                const SizedBox(height: 10),
                _FluxSilverBarRow(
                  badge: 'W',
                  label: 'Weak',
                  count: weakCount,
                  total: totalAccounts,
                  fillColor: LockrColors.statusDanger,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FluxSilverBarRow extends StatelessWidget {
  const _FluxSilverBarRow({
    required this.badge,
    required this.label,
    required this.count,
    required this.total,
    required this.fillColor,
  });

  final String badge;
  final String label;
  final int count;
  final int total;
  final Color fillColor;

  @override
  Widget build(BuildContext context) {
    final ratio = total == 0 ? 0.0 : (count / total).clamp(0.0, 1.0);
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 12,
            decoration: BoxDecoration(
              color: const Color(0xFF1B1B22),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFF282832)),
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: count == 0 ? 0.0 : math.max(ratio, 0.14),
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        fillColor.withValues(alpha: 0.55),
                        fillColor,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Container(
          width: 18,
          height: 18,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: LockrColors.pureWhite,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            badge,
            style: LockrText.mono(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: LockrColors.canvas,
            ),
          ),
        ),
        const SizedBox(width: 7),
        SizedBox(
          width: 48,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: LockrColors.textPrimary,
            ),
          ),
        ),
        SizedBox(
          width: 24,
          child: Text(
            '$count',
            textAlign: TextAlign.right,
            style: LockrText.mono(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: LockrColors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

class _DarkMetallicCircleIcon extends StatelessWidget {
  const _DarkMetallicCircleIcon({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF33333D), Color(0xFF16161C)],
        ),
        border: Border.all(
          color: LockrColors.pureWhite.withValues(alpha: 0.14),
        ),
      ),
      child: Icon(icon, size: 18, color: LockrColors.pureWhite),
    );
  }
}

/// Semicircular glowing white arc gauge with luminous knob (Flux Node Utilization).
class _GlowingSemiArcPainter extends CustomPainter {
  _GlowingSemiArcPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.92);
    final radius = math.min(size.width * 0.44, size.height * 0.82);
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = const Color(0xFF282832)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;

    final glowPaint = Paint()
      ..color = LockrColors.pureWhite.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6)
      ..strokeCap = StrokeCap.round;

    final activePaint = Paint()
      ..color = LockrColors.pureWhite
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;

    const startAngle = math.pi;
    const totalSweep = math.pi;
    canvas.drawArc(rect, startAngle, totalSweep, false, trackPaint);

    final sweep = totalSweep * progress.clamp(0.0, 1.0);
    if (sweep > 0) {
      canvas.drawArc(rect, startAngle, sweep, false, glowPaint);
      canvas.drawArc(rect, startAngle, sweep, false, activePaint);
    }

    // Glowing orb knob at arc tip
    final angle = startAngle + sweep;
    final knobCenter = Offset(
      center.dx + radius * math.cos(angle),
      center.dy + radius * math.sin(angle),
    );
    canvas.drawCircle(
      knobCenter,
      8,
      Paint()
        ..color = LockrColors.pureWhite.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawCircle(
      knobCenter,
      4.5,
      Paint()..color = LockrColors.pureWhite,
    );
  }

  @override
  bool shouldRepaint(covariant _GlowingSemiArcPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Mini circular counter ring painter.
class _MiniCirclePainter extends CustomPainter {
  _MiniCirclePainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width / 2) - 2;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0xFF282832)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 2.2,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MiniCirclePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

/// Smooth glowing white Bezier wave chart (Flux Node Count style).
class _FluxWaveChartPainter extends CustomPainter {
  _FluxWaveChartPainter({required this.counts});

  final List<int> counts;

  @override
  void paint(Canvas canvas, Size size) {
    if (counts.length < 2) return;
    final maxVal = counts.reduce(math.max);
    final normMax = maxVal == 0 ? 1.0 : maxVal.toDouble();

    final points = <Offset>[];
    for (var i = 0; i < counts.length; i++) {
      final x = (i / (counts.length - 1)) * size.width;
      final normalized = counts[i] / normMax;
      final y = size.height - 14 - (normalized * (size.height - 36));
      points.add(Offset(x, y));
    }

    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 0; i < points.length - 1; i++) {
      final p0 = points[i];
      final p1 = points[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    // Soft white gradient fill underneath the wave
    final fillPath = Path.from(linePath)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            LockrColors.pureWhite.withValues(alpha: 0.14),
            LockrColors.pureWhite.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    canvas.drawPath(
      linePath,
      Paint()
        ..color = LockrColors.pureWhite
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );

    // Active dot + vertical drop line on today (last point)
    final activePt = points.last;
    canvas.drawLine(
      activePt,
      Offset(activePt.dx, size.height),
      Paint()
        ..color = LockrColors.pureWhite.withValues(alpha: 0.35)
        ..strokeWidth = 1.2,
    );
    canvas.drawCircle(
      activePt,
      7,
      Paint()
        ..color = LockrColors.pureWhite.withValues(alpha: 0.3)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawCircle(activePt, 4, Paint()..color = LockrColors.pureWhite);
  }

  @override
  bool shouldRepaint(covariant _FluxWaveChartPainter oldDelegate) =>
      oldDelegate.counts != counts;
}

/// Concentric dark bezel circular dial with glowing white sweep arc (Flux Resources style).
class _FluxBezelDialPainter extends CustomPainter {
  _FluxBezelDialPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = (size.width / 2) - 4;
    final innerR = outerR - 18;

    // Outer subtle bezel fill
    canvas.drawCircle(
      center,
      outerR,
      Paint()..color = const Color(0xFF0E0E13),
    );
    canvas.drawCircle(
      center,
      outerR,
      Paint()
        ..color = const Color(0xFF23232C)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Subtle radial tick marks around outer bezel
    final tickPaint = Paint()
      ..color = LockrColors.pureWhite.withValues(alpha: 0.08)
      ..strokeWidth = 1;
    for (var i = 0; i < 48; i++) {
      final a = (i / 48) * 2 * math.pi;
      final p1 = Offset(
        center.dx + (outerR - 2) * math.cos(a),
        center.dy + (outerR - 2) * math.sin(a),
      );
      final p2 = Offset(
        center.dx + (outerR - 8) * math.cos(a),
        center.dy + (outerR - 8) * math.sin(a),
      );
      canvas.drawLine(p1, p2, tickPaint);
    }

    // Inner track ring
    canvas.drawCircle(
      center,
      innerR,
      Paint()
        ..color = const Color(0xFF262630)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );

    // Glowing white sweep arc
    final sweep = 2 * math.pi * progress.clamp(0.0, 1.0);
    if (sweep > 0) {
      final arcRect = Rect.fromCircle(center: center, radius: innerR);
      canvas.drawArc(
        arcRect,
        -math.pi / 2,
        sweep,
        false,
        Paint()
          ..color = LockrColors.pureWhite.withValues(alpha: 0.3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6)
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawArc(
        arcRect,
        -math.pi / 2,
        sweep,
        false,
        Paint()
          ..color = LockrColors.pureWhite
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FluxBezelDialPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
