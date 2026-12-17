import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../core/security/vault_session_controller.dart';
import '../../../core/theme/lockr_theme.dart';
import '../../vault/presentation/vault_filter_provider.dart';

/// Image 2–inspired pitch-black Bento Security Dashboard wired to live
/// encrypted Drift database streams.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(vaultSessionProvider);
    final db = session.database;
    final header = session.header;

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
                  stream: db.watchRecentActivity(limit: 5),
                  builder: (context, logSnap) {
                    final logs = logSnap.data ?? const <ActivityLog>[];
                    return _DashboardBody(
                      credentials: creds,
                      checklist: checklist,
                      tips: tips,
                      logs: logs,
                      autoLockMinutes: header?.autoLockMinutes ?? 5,
                      onSelectAuditFilter: (filter) {
                        ref
                            .read(vaultFilterProvider.notifier)
                            .selectAuditFilter(filter);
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

class _DashboardBody extends StatelessWidget {
  const _DashboardBody({
    required this.credentials,
    required this.checklist,
    required this.tips,
    required this.logs,
    required this.autoLockMinutes,
    required this.onSelectAuditFilter,
  });

  final List<Credential> credentials;
  final List<ChecklistItem> checklist;
  final List<AwarenessTip> tips;
  final List<ActivityLog> logs;
  final int autoLockMinutes;
  final ValueChanged<VaultAuditFilter> onSelectAuditFilter;

  @override
  Widget build(BuildContext context) {
    final totalAccounts = credentials.length;
    final completedChecklist = checklist.where((c) => c.isCompleted).length;
    final totalChecklist = checklist.length;
    final nextTask = checklist.where((c) => !c.isCompleted).firstOrNull;

    final weakCount = credentials.where((c) => c.strengthScore < 50).length;
    final fairCount = credentials
        .where((c) => c.strengthScore >= 50 && c.strengthScore < 70)
        .length;
    final strongCount =
        credentials.where((c) => c.strengthScore >= 70).length;
    final no2faCount = credentials.where((c) => !c.has2faEnabled).length;
    final agedCutoff = DateTime.now().subtract(const Duration(days: 180));
    final agedCount =
        credentials.where((c) => c.passwordUpdatedAt.isBefore(agedCutoff)).length;

    // Reused detection via keyed HMAC fingerprints
    final fpCounts = <String, int>{};
    for (final c in credentials) {
      final fp = c.passwordHashFingerprint;
      if (fp != null && fp.isNotEmpty) {
        fpCounts[fp] = (fpCounts[fp] ?? 0) + 1;
      }
    }
    final reusedCount = credentials
        .where((c) => (fpCounts[c.passwordHashFingerprint] ?? 0) > 1)
        .length;

    // Contextual awareness nudge based on live vault posture
    AwarenessTip? featuredTip;
    String? nudgeReason;
    if (reusedCount > 0) {
      featuredTip = tips
          .where((t) => t.id == 'tip-credential-stuffing')
          .firstOrNull;
      nudgeReason = 'RECOMMENDED · $reusedCount REUSED';
    } else if (weakCount > 0) {
      featuredTip =
          tips.where((t) => t.id == 'tip-passphrases').firstOrNull;
      nudgeReason = 'RECOMMENDED · $weakCount WEAK';
    } else if (no2faCount > 0 && totalAccounts > 0) {
      featuredTip =
          tips.where((t) => t.id == 'tip-2fa-hierarchy').firstOrNull;
      nudgeReason = 'RECOMMENDED · $no2faCount NO 2FA';
    }
    featuredTip ??= tips.where((t) => !t.isRead).firstOrNull ??
        (tips.isNotEmpty ? tips.first : null);

    // Weighted Security Score (0–100) per ARCHITECTURE.md
    final checklistRatio =
        totalChecklist == 0 ? 0.0 : completedChecklist / totalChecklist;
    final int? score;
    if (totalAccounts == 0) {
      score = null; // Empty-vault baseline state
    } else {
      final avgStrength = credentials
              .map((c) => c.strengthScore)
              .fold<int>(0, (a, b) => a + b) /
          totalAccounts;
      final uniqueRatio = (totalAccounts - reusedCount) / totalAccounts;
      final freshRatio = (totalAccounts - agedCount) / totalAccounts;
      final twoFaRatio = (totalAccounts - no2faCount) / totalAccounts;
      final raw = (avgStrength * 0.40) +
          (uniqueRatio * 100 * 0.25) +
          (((freshRatio + twoFaRatio) / 2) * 100 * 0.15) +
          (checklistRatio * 100 * 0.20);
      score = raw.round().clamp(0, 100);
    }

    final twoFaPct = totalAccounts == 0
        ? '—'
        : '${(((totalAccounts - no2faCount) / totalAccounts) * 100).round()}%';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Monospace Telemetry Strip (Image 2 style)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: LockrColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: LockrColors.border),
            ),
            child: Wrap(
              spacing: 24,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(
                  spacing: 24,
                  runSpacing: 8,
                  children: [
                    _TelemetryStat(label: 'ACCOUNTS', value: '$totalAccounts'),
                    _TelemetryStat(label: '2FA COVERAGE', value: twoFaPct),
                    _TelemetryStat(
                      label: 'CHECKLIST',
                      value: '$completedChecklist/$totalChecklist',
                    ),
                    _TelemetryStat(
                      label: 'AUTO-LOCK',
                      value: autoLockMinutes == 0
                          ? 'ON MINIMIZE'
                          : '${autoLockMinutes}M',
                    ),
                  ],
                ),
                FilledButton.icon(
                  onPressed: () => context.go('/vault'),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add Account'),
                ),
              ],
            ),
          ),
          if (totalAccounts == 0) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(
                color: LockrColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: LockrColors.borderStrong),
              ),
              child: Wrap(
                spacing: 14,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        size: 18,
                        color: LockrColors.slateBlue,
                      ),
                      SizedBox(width: 10),
                      Text(
                        'Vault ready — add your first account or import a CSV to compute your live Security Score.',
                        style: TextStyle(
                          fontSize: 13,
                          color: LockrColors.textSecondary,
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
                        label: const Text('Generate Password'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => context.go('/settings'),
                        icon: const Icon(Icons.table_chart_outlined, size: 15),
                        label: const Text('Import CSV'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),

          // Row 1: Hero Bento Row (Score Ring | Slate-Blue Next Action | Alert Stack)
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 860;
              final scoreTile = _SecurityScoreTile(score: score);
              final actionTile = _SlateActionTile(
                nextTask: nextTask,
                completed: completedChecklist,
                total: totalChecklist,
                onTap: () => context.go('/hub'),
              );
              final alertsTile = _AlertStackTile(
                weakCount: weakCount,
                reusedCount: reusedCount,
                agedCount: agedCount,
                no2faCount: no2faCount,
                onSelectFilter: onSelectAuditFilter,
              );

              if (isWide) {
                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: scoreTile),
                      const SizedBox(width: 14),
                      Expanded(child: actionTile),
                      const SizedBox(width: 14),
                      Expanded(child: alertsTile),
                    ],
                  ),
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  scoreTile,
                  const SizedBox(height: 14),
                  actionTile,
                  const SizedBox(height: 14),
                  alertsTile,
                ],
              );
            },
          ),
          const SizedBox(height: 14),

          // Row 2: Password Health Breakdown + Recent Activity (2/3) + Warm Stone Tip (1/3)
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 860;
              final healthAndActivity = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _PasswordHealthBarsTile(
                    strongCount: strongCount,
                    fairCount: fairCount,
                    weakCount: weakCount,
                  ),
                  const SizedBox(height: 14),
                  _RecentActivityTile(
                    logs: logs,
                    onViewAll: () => context.go('/logs'),
                  ),
                ],
              );
              final tipTile = _WarmStoneTipTile(
                tip: featuredTip,
                badgeOverride: nudgeReason,
                onOpenHub: () => context.go('/hub'),
              );

              if (isWide) {
                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 2, child: healthAndActivity),
                      const SizedBox(width: 14),
                      Expanded(flex: 1, child: tipTile),
                    ],
                  ),
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  healthAndActivity,
                  const SizedBox(height: 14),
                  tipTile,
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _TelemetryStat extends StatelessWidget {
  const _TelemetryStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: LockrText.mono(
            fontSize: 10,
            color: LockrColors.textMuted,
            letterSpacing: 1.0,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: LockrText.mono(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: LockrColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _SecurityScoreTile extends StatelessWidget {
  const _SecurityScoreTile({required this.score});

  final int? score;

  @override
  Widget build(BuildContext context) {
    final displayScore = score?.toString() ?? '—';
    final progress = score != null ? score! / 100.0 : 0.0;
    final tierLabel = score == null
        ? 'BASELINE · ADD ACCOUNTS'
        : score! >= 80
            ? 'STRONG POSTURE'
            : score! >= 50
                ? 'FAIR POSTURE'
                : 'ACTION REQUIRED';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: LockrColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: LockrColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'SECURITY SCORE',
            style: LockrText.mono(
              fontSize: 11,
              color: LockrColors.textSecondary,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: SizedBox(
              width: 154,
              height: 154,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: progress),
                duration: const Duration(milliseconds: 650),
                curve: Curves.easeOutCubic,
                builder: (context, animatedProgress, _) => CustomPaint(
                  painter: _ScoreRingPainter(progress: animatedProgress),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          displayScore,
                          style: LockrText.mono(
                            fontSize: 38,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tierLabel,
                          textAlign: TextAlign.center,
                          style: LockrText.mono(
                            fontSize: 9,
                            color: LockrColors.textSecondary,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Center(
            child: Text(
              'STRENGTH · UNIQUENESS · 2FA · CHECKLIST',
              style: LockrText.mono(
                fontSize: 8.5,
                color: LockrColors.textMuted,
                letterSpacing: 0.7,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScoreRingPainter extends CustomPainter {
  _ScoreRingPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 6;

    final trackPaint = Paint()
      ..color = LockrColors.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5;

    final activePaint = Paint()
      ..color = LockrColors.slateBlue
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
  bool shouldRepaint(covariant _ScoreRingPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _SlateActionTile extends StatelessWidget {
  const _SlateActionTile({
    required this.nextTask,
    required this.completed,
    required this.total,
    required this.onTap,
  });

  final ChecklistItem? nextTask;
  final int completed;
  final int total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Container(
          decoration: const BoxDecoration(
            color: LockrColors.slateBlue,
          ),
          child: Stack(
            children: [
              // Image 2–inspired subtle geometric wireframe accent
              Positioned.fill(
                child: CustomPaint(
                  painter: _GeometricArcPainter(),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'NEXT SECURITY STEP',
                          style: LockrText.mono(
                            fontSize: 11,
                            color: LockrColors.pureWhite.withValues(alpha: 0.82),
                            letterSpacing: 1.1,
                          ),
                        ),
                        const Icon(
                          Icons.north_east_rounded,
                          size: 18,
                          color: LockrColors.pureWhite,
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(
                      nextTask?.title ?? 'All checklist tasks complete',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: LockrColors.pureWhite,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      nextTask?.description ??
                          'Your security hygiene checklist is 100% complete.',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: LockrColors.pureWhite.withValues(alpha: 0.82),
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      '$completed / $total COMPLETED',
                      style: LockrText.mono(
                        fontSize: 11,
                        color: LockrColors.pureWhite.withValues(alpha: 0.9),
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

class _GeometricArcPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = LockrColors.pureWhite.withValues(alpha: 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final center = Offset(size.width * 0.92, size.height * 0.08);
    canvas.drawCircle(center, size.width * 0.44, paint);
    canvas.drawCircle(center, size.width * 0.26, paint);
    canvas.drawLine(
      Offset(size.width * 0.45, 0),
      Offset(size.width, size.height * 0.55),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _AlertStackTile extends StatelessWidget {
  const _AlertStackTile({
    required this.weakCount,
    required this.reusedCount,
    required this.agedCount,
    required this.no2faCount,
    required this.onSelectFilter,
  });

  final int weakCount;
  final int reusedCount;
  final int agedCount;
  final int no2faCount;
  final ValueChanged<VaultAuditFilter> onSelectFilter;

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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'VAULT AUDIT ALERTS',
            style: LockrText.mono(
              fontSize: 11,
              color: LockrColors.textSecondary,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 14),
          _AlertRow(
            label: 'Weak Passwords',
            count: weakCount,
            dotColor: weakCount > 0
                ? LockrColors.statusDanger
                : LockrColors.statusSafe,
            onTap: () => onSelectFilter(VaultAuditFilter.weak),
          ),
          const Divider(height: 18),
          _AlertRow(
            label: 'Reused Passwords',
            count: reusedCount,
            dotColor: reusedCount > 0
                ? LockrColors.statusDanger
                : LockrColors.statusSafe,
            onTap: () => onSelectFilter(VaultAuditFilter.reused),
          ),
          const Divider(height: 18),
          _AlertRow(
            label: 'Aged (6+ Months)',
            count: agedCount,
            dotColor: agedCount > 0
                ? LockrColors.statusWarning
                : LockrColors.statusSafe,
            onTap: () => onSelectFilter(VaultAuditFilter.aged),
          ),
          const Divider(height: 18),
          _AlertRow(
            label: 'Missing 2FA',
            count: no2faCount,
            dotColor: no2faCount > 0
                ? LockrColors.statusWarning
                : LockrColors.statusSafe,
            onTap: () => onSelectFilter(VaultAuditFilter.missing2fa),
          ),
        ],
      ),
    );
  }
}

class _AlertRow extends StatelessWidget {
  const _AlertRow({
    required this.label,
    required this.count,
    required this.dotColor,
    required this.onTap,
  });

  final String label;
  final int count;
  final Color dotColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  color: LockrColors.textPrimary,
                ),
              ),
            ),
            Text(
              '$count',
              style: LockrText.mono(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PasswordHealthBarsTile extends StatelessWidget {
  const _PasswordHealthBarsTile({
    required this.strongCount,
    required this.fairCount,
    required this.weakCount,
  });

  final int strongCount;
  final int fairCount;
  final int weakCount;

  @override
  Widget build(BuildContext context) {
    final maxCount = [strongCount, fairCount, weakCount, 1].reduce(math.max);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: LockrColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: LockrColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'PASSWORD STRENGTH DISTRIBUTION',
            style: LockrText.mono(
              fontSize: 11,
              color: LockrColors.textSecondary,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 92,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: _HealthBarColumn(
                    label: 'STRONG',
                    count: strongCount,
                    fraction: strongCount / maxCount,
                    color: LockrColors.slateBlue,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _HealthBarColumn(
                    label: 'FAIR',
                    count: fairCount,
                    fraction: fairCount / maxCount,
                    color: LockrColors.warmStone,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _HealthBarColumn(
                    label: 'WEAK',
                    count: weakCount,
                    fraction: weakCount / maxCount,
                    color: LockrColors.statusDanger,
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

class _HealthBarColumn extends StatelessWidget {
  const _HealthBarColumn({
    required this.label,
    required this.count,
    required this.fraction,
    required this.color,
  });

  final String label;
  final int count;
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final barHeight = (fraction.clamp(0.0, 1.0) * 48).clamp(4.0, 48.0);
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '$count',
          textAlign: TextAlign.center,
          style: LockrText.mono(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Container(
          height: barHeight,
          decoration: BoxDecoration(
            color: count == 0 ? LockrColors.border : color,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          textAlign: TextAlign.center,
          style: LockrText.mono(
            fontSize: 9.5,
            color: LockrColors.textMuted,
          ),
        ),
      ],
    );
  }
}

class _RecentActivityTile extends StatelessWidget {
  const _RecentActivityTile({required this.logs, required this.onViewAll});

  final List<ActivityLog> logs;
  final VoidCallback onViewAll;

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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'RECENT SECURITY ACTIVITY',
                style: LockrText.mono(
                  fontSize: 11,
                  color: LockrColors.textSecondary,
                  letterSpacing: 1.1,
                ),
              ),
              TextButton(
                onPressed: onViewAll,
                child: Text(
                  'VIEW ALL',
                  style: LockrText.mono(
                    fontSize: 11,
                    color: LockrColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (logs.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'No security events recorded yet.',
                style: TextStyle(color: LockrColors.textMuted, fontSize: 13),
              ),
            )
          else
            ...logs.map(
              (log) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: LockrColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: LockrColors.border),
                      ),
                      child: Text(
                        log.eventType,
                        style: LockrText.mono(
                          fontSize: 10,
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
                    const SizedBox(width: 8),
                    Text(
                      _formatTime(log.createdAt),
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

  String _formatTime(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }
}

class _WarmStoneTipTile extends StatelessWidget {
  const _WarmStoneTipTile({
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
        'AWARENESS TIP · ${tip?.category.toUpperCase() ?? 'SECURITY'}';
    return InkWell(
      onTap: onOpenHub,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: LockrColors.warmStone,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    badgeText,
                    overflow: TextOverflow.ellipsis,
                    style: LockrText.mono(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: LockrColors.warmStoneDark.withValues(alpha: 0.72),
                      letterSpacing: 0.9,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 28,
                  height: 28,
                  decoration: const BoxDecoration(
                    color: LockrColors.warmStoneDark,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.north_east_rounded,
                    size: 15,
                    color: LockrColors.warmStone,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              tip?.title ?? 'Stay sharp online',
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: LockrColors.warmStoneDark,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tip?.summary ??
                  'Explore curated guides on phishing, suspicious links, and 2FA hygiene.',
              style: TextStyle(
                fontSize: 12,
                color: LockrColors.warmStoneDark.withValues(alpha: 0.8),
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
