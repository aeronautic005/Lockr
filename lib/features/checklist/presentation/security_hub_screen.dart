import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../core/theme/lockr_theme.dart';
import '../data/security_hub_repository.dart';

/// Tabbed Security Hub in Lockr's Black & Sunset Orange Finovo style:
/// 1. Interactive Security Checklist (tied live to the Dashboard Security Score)
/// 2. Curated Security Awareness Tips Library (bento grid + editorial reader)
class SecurityHubScreen extends ConsumerStatefulWidget {
  const SecurityHubScreen({super.key});

  @override
  ConsumerState<SecurityHubScreen> createState() => _SecurityHubScreenState();
}

class _SecurityHubScreenState extends ConsumerState<SecurityHubScreen> {
  int _activeTab = 0; // 0 = Checklist, 1 = Awareness Tips
  String _checklistCategory = 'All';
  int _checklistStatus = 0; // 0 = All, 1 = Pending, 2 = Done
  String _tipCategory = 'All';

  Color _categoryAccent(String category) {
    switch (category) {
      case 'Passwords':
        return LockrColors.orange;
      case 'Accounts':
        return LockrColors.orangeLight;
      case 'Device':
        return const Color(0xFF7FA0D1);
      case 'Backups':
        return LockrColors.statusSafe;
      default:
        return LockrColors.textSecondary;
    }
  }

  BoxDecoration _cardDecoration() => BoxDecoration(
        color: LockrColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: LockrColors.border),
      );

  InputDecoration _modalFieldDecoration(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 13, color: LockrColors.textMuted),
        filled: true,
        fillColor: LockrColors.surfaceSubtle,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: LockrColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: LockrColors.orange, width: 1.2),
        ),
      );

  Future<void> _openAddTaskDialog(SecurityHubRepository repo) async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    var category = 'Passwords';

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Container(
                decoration: BoxDecoration(
                  color: LockrColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: LockrColors.borderStrong),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 18, 16, 14),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'New Security Task',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: LockrColors.pureWhite,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Track custom hygiene goals in your checklist',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: LockrColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          InkWell(
                            onTap: () => Navigator.of(ctx).pop(false),
                            borderRadius: BorderRadius.circular(999),
                            child: Container(
                              width: 30,
                              height: 30,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: LockrColors.surfaceElevated,
                                shape: BoxShape.circle,
                                border: Border.all(color: LockrColors.border),
                              ),
                              child: const Icon(
                                Icons.close_rounded,
                                size: 15,
                                color: LockrColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 1,
                      color: LockrColors.border.withValues(alpha: 0.7),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Task Title *',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: LockrColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: titleCtrl,
                            autofocus: true,
                            style: const TextStyle(
                              fontSize: 13.5,
                              color: LockrColors.pureWhite,
                            ),
                            decoration: _modalFieldDecoration(
                              'e.g. Rotate Wi-Fi router admin password',
                            ),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Category',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: LockrColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          DropdownButtonFormField<String>(
                            initialValue: category,
                            dropdownColor: LockrColors.surfaceElevated,
                            style: const TextStyle(
                              fontSize: 13.5,
                              color: LockrColors.pureWhite,
                            ),
                            decoration: _modalFieldDecoration('Select'),
                            items: const [
                              'Passwords',
                              'Accounts',
                              'Device',
                              'Backups',
                            ]
                                .map((c) =>
                                    DropdownMenuItem(value: c, child: Text(c)))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setModalState(() => category = v);
                            },
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Notes (optional)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: LockrColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: descCtrl,
                            maxLines: 2,
                            style: const TextStyle(
                              fontSize: 13,
                              color: LockrColors.pureWhite,
                            ),
                            decoration: _modalFieldDecoration(
                              'Why this task matters or steps to complete it...',
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 1,
                      color: LockrColors.border.withValues(alpha: 0.7),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 14, 22, 16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          InkWell(
                            onTap: () => Navigator.of(ctx).pop(false),
                            borderRadius: BorderRadius.circular(999),
                            child: Container(
                              height: 36,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 15),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: LockrColors.surfaceElevated,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: LockrColors.border),
                              ),
                              child: const Text(
                                'Cancel',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: LockrColors.textPrimary,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          InkWell(
                            onTap: () {
                              if (titleCtrl.text.trim().isEmpty) return;
                              Navigator.of(ctx).pop(true);
                            },
                            borderRadius: BorderRadius.circular(999),
                            child: Container(
                              height: 36,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 17),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                gradient: LockrColors.orangeButtonGradient,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const Text(
                                'Add Task',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: LockrColors.warmStoneDark,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (saved == true && titleCtrl.text.trim().isNotEmpty) {
      await repo.addCustomChecklistItem(
        title: titleCtrl.text,
        category: category,
        description: descCtrl.text,
      );
    }
    titleCtrl.dispose();
    descCtrl.dispose();
  }

  Future<void> _openTipReader(
    SecurityHubRepository repo,
    AwarenessTip tip,
  ) async {
    if (!tip.isRead) {
      await repo.setTipRead(tip, isRead: true);
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Container(
              decoration: BoxDecoration(
                color: LockrColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: LockrColors.borderStrong),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: const Alignment(0.95, -0.95),
                            radius: 1.15,
                            colors: [
                              LockrColors.orange.withValues(alpha: 0.16),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(26),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    LockrColors.orange.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: LockrColors.orange
                                      .withValues(alpha: 0.3),
                                ),
                              ),
                              child: Text(
                                tip.category.toUpperCase(),
                                style: LockrText.mono(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: LockrColors.orangeLight,
                                ),
                              ),
                            ),
                            const Spacer(),
                            InkWell(
                              onTap: () => Navigator.of(ctx).pop(),
                              borderRadius: BorderRadius.circular(999),
                              child: Container(
                                width: 30,
                                height: 30,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: LockrColors.surfaceElevated,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: LockrColors.border),
                                ),
                                child: const Icon(
                                  Icons.close_rounded,
                                  size: 15,
                                  color: LockrColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          tip.title,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: LockrColors.pureWhite,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          tip.summary,
                          style: const TextStyle(
                            fontSize: 13.5,
                            color: LockrColors.orangeLight,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Divider(
                          height: 1,
                          color: LockrColors.border.withValues(alpha: 0.7),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          tip.content,
                          style: const TextStyle(
                            fontSize: 14,
                            color: LockrColors.textPrimary,
                            height: 1.65,
                          ),
                        ),
                        const SizedBox(height: 22),
                        Align(
                          alignment: Alignment.centerRight,
                          child: InkWell(
                            onTap: () => Navigator.of(ctx).pop(),
                            borderRadius: BorderRadius.circular(999),
                            child: Container(
                              height: 36,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 18),
                              decoration: BoxDecoration(
                                gradient: LockrColors.orangeButtonGradient,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const Center(
                                widthFactor: 1,
                                child: Text(
                                  'Got it',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: LockrColors.warmStoneDark,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(securityHubRepositoryProvider);
    if (repo == null) return const SizedBox.shrink();
    final isDesktop = MediaQuery.sizeOf(context).width >= 900;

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
          // 1. Unified Single-Row Top Header Bar (Matches Dashboard, Vault & Generator)
          Wrap(
            spacing: 14,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Security Hub',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: LockrColors.pureWhite,
                      letterSpacing: -0.4,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Hygiene checklist & security awareness library',
                    style: TextStyle(
                      fontSize: 12,
                      color: LockrColors.textSecondary,
                    ),
                  ),
                ],
              ),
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
                    _HubSegmentTab(
                      label: 'Security Checklist',
                      active: _activeTab == 0,
                      onTap: () => setState(() => _activeTab = 0),
                    ),
                    _HubSegmentTab(
                      label: 'Awareness Tips',
                      active: _activeTab == 1,
                      onTap: () => setState(() => _activeTab = 1),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          Expanded(
            child: _activeTab == 0
                ? _buildChecklistTab(repo)
                : _buildAwarenessTab(repo),
          ),
        ],
      ),
    );
  }

  Widget _buildChecklistTab(SecurityHubRepository repo) {
    return StreamBuilder<List<ChecklistItem>>(
      stream: repo.watchChecklist(),
      builder: (context, snap) {
        final items = snap.data ?? const <ChecklistItem>[];
        final completed = items.where((i) => i.isCompleted).length;
        final total = items.length;
        final ratio = total == 0 ? 0.0 : completed / total;
        final pct = (ratio * 100).round();
        final scoreBoost = (ratio * 20).round();

        final categoryFiltered = _checklistCategory == 'All'
            ? items
            : items.where((i) => i.category == _checklistCategory).toList();
        final filtered = switch (_checklistStatus) {
          1 => categoryFiltered.where((i) => !i.isCompleted).toList(),
          2 => categoryFiltered.where((i) => i.isCompleted).toList(),
          _ => categoryFiltered,
        };
        final pendingCount =
            categoryFiltered.where((i) => !i.isCompleted).length;
        final doneCount = categoryFiltered.where((i) => i.isCompleted).length;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Hero Progress Card (Top Score/CTA + Progress Bar + 4-Column Category Strip)
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                decoration: _cardDecoration(),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: const Alignment(0.95, -0.9),
                              radius: 1.35,
                              colors: [
                                LockrColors.orange.withValues(alpha: 0.2),
                                LockrColors.orangeDeep.withValues(alpha: 0.06),
                                Colors.transparent,
                              ],
                              stops: const [0.0, 0.44, 1.0],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Top Row: Progress Stat (Left) + Score Boost & Add Task CTA (Right)
                          Wrap(
                            spacing: 16,
                            runSpacing: 12,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text(
                                    'Checklist Progress',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: LockrColors.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.baseline,
                                    textBaseline: TextBaseline.alphabetic,
                                    children: [
                                      Text(
                                        '$completed',
                                        style: LockrText.mono(
                                          fontSize: 28,
                                          fontWeight: FontWeight.w700,
                                          color: LockrColors.pureWhite,
                                          height: 1.0,
                                        ),
                                      ),
                                      Text(
                                        ' / $total',
                                        style: LockrText.mono(
                                          fontSize: 15,
                                          color: LockrColors.textSecondary,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: (ratio >= 1.0
                                                  ? LockrColors.statusSafe
                                                  : LockrColors.orange)
                                              .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          '$pct%',
                                          style: LockrText.mono(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: ratio >= 1.0
                                                ? LockrColors.statusSafe
                                                : LockrColors.orangeLight,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              Wrap(
                                spacing: 14,
                                runSpacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Text(
                                        'Score Boost',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: LockrColors.textSecondary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '+$scoreBoost / 20 pts',
                                        style: LockrText.mono(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: LockrColors.orangeLight,
                                        ),
                                      ),
                                    ],
                                  ),
                                  InkWell(
                                    onTap: () => _openAddTaskDialog(repo),
                                    borderRadius: BorderRadius.circular(999),
                                    child: Container(
                                      height: 36,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 15,
                                      ),
                                      decoration: BoxDecoration(
                                        gradient:
                                            LockrColors.orangeButtonGradient,
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        boxShadow: [
                                          BoxShadow(
                                            color: LockrColors.orange
                                                .withValues(alpha: 0.24),
                                            blurRadius: 10,
                                            offset: const Offset(0, 2),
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
                                            'Add Task',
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
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),

                          // Full-Width Progress Bar
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: ratio,
                              minHeight: 5,
                              backgroundColor:
                                  LockrColors.border.withValues(alpha: 0.75),
                              color: ratio >= 1.0
                                  ? LockrColors.statusSafe
                                  : LockrColors.orange,
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Full-Width 4-Column Category Breakdown Strip (matches Dashboard Hero Tiers)
                          Row(
                            children: const [
                              'Passwords',
                              'Accounts',
                              'Device',
                              'Backups',
                            ].asMap().entries.map((entry) {
                              final idx = entry.key;
                              final cat = entry.value;
                              final catItems = items
                                  .where((i) => i.category == cat)
                                  .toList();
                              final catDone =
                                  catItems.where((i) => i.isCompleted).length;
                              final catAll = catItems.length;
                              final catRatio =
                                  catAll == 0 ? 0.0 : catDone / catAll;
                              final allDone = catAll > 0 && catDone == catAll;
                              final selected = _checklistCategory == cat;
                              return Expanded(
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    right: idx < 3 ? 10 : 0,
                                  ),
                                  child: InkWell(
                                    onTap: () => setState(
                                      () => _checklistCategory =
                                          selected ? 'All' : cat,
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                    child: Container(
                                      padding: const EdgeInsets.fromLTRB(
                                        12,
                                        10,
                                        12,
                                        10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: selected
                                            ? LockrColors.surfaceElevated
                                            : LockrColors.surfaceSubtle
                                                .withValues(alpha: 0.72),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: selected
                                              ? LockrColors.borderStrong
                                              : LockrColors.pureWhite
                                                  .withValues(alpha: 0.07),
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  cat,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color:
                                                        LockrColors.pureWhite,
                                                  ),
                                                ),
                                              ),
                                              Text(
                                                '$catDone/$catAll',
                                                style: LockrText.mono(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: allDone
                                                      ? LockrColors.statusSafe
                                                      : LockrColors
                                                          .textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(2),
                                            child: LinearProgressIndicator(
                                              value: catRatio,
                                              minHeight: 2.5,
                                              backgroundColor: LockrColors
                                                  .pureWhite
                                                  .withValues(alpha: 0.07),
                                              color: allDone
                                                  ? LockrColors.statusSafe
                                                  : LockrColors.orange,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Single Unified Checklist Card (Clean Header + Status Filter + Hairline Rows)
            Expanded(
              child: Container(
                decoration: _cardDecoration(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Clean Card Header with Active Category Context + Status Filter Track
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 16, 22, 14),
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _checklistCategory == 'All'
                                    ? 'All Security Tasks'
                                    : '$_checklistCategory Tasks',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: LockrColors.pureWhite,
                                ),
                              ),
                              if (_checklistCategory != 'All') ...[
                                const SizedBox(width: 10),
                                InkWell(
                                  onTap: () => setState(
                                      () => _checklistCategory = 'All'),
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
                                      'Show all ✕',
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
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: LockrColors.surfaceSubtle,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: LockrColors.border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _CategoryPill(
                                  label: 'All',
                                  count: categoryFiltered.length,
                                  active: _checklistStatus == 0,
                                  onTap: () =>
                                      setState(() => _checklistStatus = 0),
                                ),
                                _CategoryPill(
                                  label: 'Pending',
                                  count: pendingCount,
                                  active: _checklistStatus == 1,
                                  onTap: () =>
                                      setState(() => _checklistStatus = 1),
                                ),
                                _CategoryPill(
                                  label: 'Done',
                                  count: doneCount,
                                  active: _checklistStatus == 2,
                                  onTap: () =>
                                      setState(() => _checklistStatus = 2),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 1,
                      color: LockrColors.border.withValues(alpha: 0.7),
                    ),

                    // Borderless Hairline Task Rows
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(28),
                                child: Text(
                                  _checklistStatus == 2
                                      ? 'No completed tasks yet — click any task to mark it done.'
                                      : 'All tasks in this view are complete!',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: LockrColors.textSecondary,
                                  ),
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) => Divider(
                                height: 1,
                                indent: 10,
                                endIndent: 10,
                                color:
                                    LockrColors.border.withValues(alpha: 0.45),
                              ),
                              itemBuilder: (context, idx) {
                                final item = filtered[idx];
                                final done = item.isCompleted;
                                final catColor = _categoryAccent(item.category);
                                return InkWell(
                                  onTap: () => repo.toggleChecklistItem(item),
                                  borderRadius: BorderRadius.circular(10),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 14,
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        AnimatedContainer(
                                          duration:
                                              const Duration(milliseconds: 140),
                                          width: 21,
                                          height: 21,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            color: done
                                                ? LockrColors.statusSafe
                                                : Colors.transparent,
                                            shape: BoxShape.circle,
                                            border: done
                                                ? null
                                                : Border.all(
                                                    color: LockrColors
                                                        .borderStrong,
                                                    width: 1.5,
                                                  ),
                                          ),
                                          child: done
                                              ? const Icon(
                                                  Icons.check_rounded,
                                                  size: 13.5,
                                                  color: LockrColors.canvas,
                                                )
                                              : null,
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                item.title,
                                                style: TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: done
                                                      ? FontWeight.w400
                                                      : FontWeight.w500,
                                                  color: done
                                                      ? LockrColors.textMuted
                                                      : LockrColors.pureWhite,
                                                ),
                                              ),
                                              if (item.description != null &&
                                                  item.description!
                                                      .isNotEmpty) ...[
                                                const SizedBox(height: 2),
                                                Text(
                                                  item.description!,
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: done
                                                        ? LockrColors.textMuted
                                                            .withValues(
                                                                alpha: 0.7)
                                                        : LockrColors
                                                            .textSecondary,
                                                    height: 1.4,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        if (done) ...[
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: LockrColors.statusSafe
                                                  .withValues(alpha: 0.14),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              'Done',
                                              style: LockrText.mono(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w600,
                                                color: LockrColors.statusSafe,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                        ],
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 3.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: LockrColors.surfaceSubtle,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            border: Border.all(
                                              color: LockrColors.border,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                width: 5.5,
                                                height: 5.5,
                                                decoration: BoxDecoration(
                                                  color: catColor,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                item.category,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  color:
                                                      LockrColors.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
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
        );
      },
    );
  }

  Widget _buildAwarenessTab(SecurityHubRepository repo) {
    return StreamBuilder<List<AwarenessTip>>(
      stream: repo.watchTips(),
      builder: (context, snap) {
        final tips = snap.data ?? const <AwarenessTip>[];
        final readCount = tips.where((t) => t.isRead).length;
        final cats = [
          'All',
          ...tips.map((t) => t.category).toSet(),
        ];
        final filtered = _tipCategory == 'All'
            ? tips
            : tips.where((t) => t.category == _tipCategory).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top Category Segmented Bar + Read Progress Pill
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: LockrColors.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: LockrColors.border),
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: cats.map((cat) {
                        final catCount = cat == 'All'
                            ? tips.length
                            : tips.where((t) => t.category == cat).length;
                        return _CategoryPill(
                          label: cat,
                          count: catCount,
                          active: _tipCategory == cat,
                          onTap: () => setState(() => _tipCategory = cat),
                        );
                      }).toList(),
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                  decoration: BoxDecoration(
                    color: LockrColors.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: LockrColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: readCount == tips.length && tips.isNotEmpty
                              ? LockrColors.statusSafe
                              : LockrColors.orangeLight,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        '$readCount of ${tips.length} guides read',
                        style: LockrText.mono(
                          fontSize: 10.5,
                          color: LockrColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Refined Matte-Obsidian Editorial Bento Grid
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 900
                      ? 3
                      : constraints.maxWidth >= 560
                          ? 2
                          : 1;
                  return GridView.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                      childAspectRatio: cols == 1 ? 2.3 : 1.5,
                    ),
                    itemCount: filtered.length,
                    itemBuilder: (context, idx) {
                      final tip = filtered[idx];
                      return InkWell(
                        onTap: () => _openTipReader(repo, tip),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.all(20),
                          decoration: _cardDecoration(),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 3.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: LockrColors.surfaceSubtle,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: LockrColors.border,
                                      ),
                                    ),
                                    child: Text(
                                      tip.category,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: LockrColors.textSecondary,
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  if (tip.isRead)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: LockrColors.statusSafe
                                            .withValues(alpha: 0.14),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 5,
                                            height: 5,
                                            decoration: const BoxDecoration(
                                              color: LockrColors.statusSafe,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            'Read',
                                            style: LockrText.mono(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w600,
                                              color: LockrColors.statusSafe,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  else
                                    Container(
                                      width: 7,
                                      height: 7,
                                      decoration: const BoxDecoration(
                                        color: LockrColors.orange,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Text(
                                tip.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: LockrColors.pureWhite,
                                  height: 1.3,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Expanded(
                                child: Text(
                                  tip.summary,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: LockrColors.textSecondary,
                                    height: 1.45,
                                  ),
                                ),
                              ),
                              Divider(
                                height: 1,
                                color: LockrColors.border.withValues(alpha: 0.5),
                              ),
                              const SizedBox(height: 10),
                              const Row(
                                children: [
                                  Text(
                                    'Read guide',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: LockrColors.orangeLight,
                                    ),
                                  ),
                                  Spacer(),
                                  Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 14,
                                    color: LockrColors.orangeLight,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _HubSegmentTab extends StatelessWidget {
  const _HubSegmentTab({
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
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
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
            fontSize: 12,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            color: active ? LockrColors.pureWhite : LockrColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _CategoryPill extends StatelessWidget {
  const _CategoryPill({
    required this.label,
    required this.count,
    required this.active,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool active;
  final VoidCallback onTap;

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
