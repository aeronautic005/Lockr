import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../core/theme/lockr_theme.dart';
import '../data/security_hub_repository.dart';

/// Tabbed Security Hub combining:
/// 1. Interactive Security Checklist (tied live to the Dashboard Security Score)
/// 2. Curated Security Awareness Tips Library (Image 1 Docs-style bento grid)
class SecurityHubScreen extends ConsumerStatefulWidget {
  const SecurityHubScreen({super.key});

  @override
  ConsumerState<SecurityHubScreen> createState() => _SecurityHubScreenState();
}

class _SecurityHubScreenState extends ConsumerState<SecurityHubScreen> {
  int _activeTab = 0; // 0 = Checklist, 1 = Awareness Tips
  String _checklistCategory = 'All';
  String _tipCategory = 'All';

  Future<void> _openAddTaskDialog(SecurityHubRepository repo) async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    var category = 'Passwords';

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: LockrColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: LockrColors.borderStrong),
          ),
          title: Text(
            'NEW SECURITY TASK',
            style: LockrText.mono(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Task Title *',
                    hintText: 'e.g., Rotate Wi-Fi router admin password',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  dropdownColor: LockrColors.surfaceElevated,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: const ['Passwords', 'Accounts', 'Device', 'Backups']
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => category = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Notes (optional)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (titleCtrl.text.trim().isEmpty) return;
                Navigator.of(ctx).pop(true);
              },
              child: const Text('Add Task'),
            ),
          ],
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
        backgroundColor: LockrColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: LockrColors.borderStrong),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.all(26),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: LockrColors.slateBlue.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        tip.category.toUpperCase(),
                        style: LockrText.mono(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: LockrColors.pureWhite,
                        ),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(
                        Icons.close,
                        size: 18,
                        color: LockrColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  tip.title,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  tip.summary,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: LockrColors.warmStone,
                    height: 1.45,
                  ),
                ),
                const Divider(height: 24),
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
                  child: FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Got it'),
                  ),
                ),
              ],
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

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Header + Segmented Switch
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
                    'SECURITY HUB',
                    style: LockrText.mono(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'HYGIENE CHECKLIST & AWARENESS KNOWLEDGE BASE',
                    style: LockrText.mono(
                      fontSize: 10,
                      color: LockrColors.textMuted,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: LockrColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: LockrColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _HubTabButton(
                      label: 'Security Checklist',
                      active: _activeTab == 0,
                      onTap: () => setState(() => _activeTab = 0),
                    ),
                    _HubTabButton(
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
        final scoreBoost = (ratio * 20).round();

        final categories = ['All', 'Passwords', 'Accounts', 'Device', 'Backups'];
        final filtered = _checklistCategory == 'All'
            ? items
            : items.where((i) => i.category == _checklistCategory).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Progress Hero Card
            Container(
              padding: const EdgeInsets.all(18),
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
                        '$completed / $total COMPLETED',
                        style: LockrText.mono(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: LockrColors.slateBlue.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          '+$scoreBoost / 20 SCORE POINTS',
                          style: LockrText.mono(
                            fontSize: 10,
                            color: LockrColors.pureWhite,
                          ),
                        ),
                      ),
                      const Spacer(),
                      OutlinedButton.icon(
                        onPressed: () => _openAddTaskDialog(repo),
                        icon: const Icon(Icons.add, size: 15),
                        label: const Text('Add Task'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 5,
                      backgroundColor: LockrColors.border,
                      color: LockrColors.slateBlue,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Category Filter Chips
            SizedBox(
              height: 32,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: categories.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (context, idx) {
                  final cat = categories[idx];
                  final active = _checklistCategory == cat;
                  return InkWell(
                    onTap: () => setState(() => _checklistCategory = cat),
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: active
                            ? LockrColors.pureWhite
                            : LockrColors.surface,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: active
                              ? LockrColors.pureWhite
                              : LockrColors.border,
                        ),
                      ),
                      child: Text(
                        cat,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              active ? FontWeight.w600 : FontWeight.w400,
                          color: active
                              ? LockrColors.canvas
                              : LockrColors.textSecondary,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),

            // Checklist Items
            Expanded(
              child: ListView.separated(
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, idx) {
                  final item = filtered[idx];
                  return InkWell(
                    onTap: () => repo.toggleChecklistItem(item),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: LockrColors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: item.isCompleted
                              ? LockrColors.statusSafe.withValues(alpha: 0.35)
                              : LockrColors.border,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(
                              item.isCompleted
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              size: 20,
                              color: item.isCompleted
                                  ? LockrColors.statusSafe
                                  : LockrColors.textMuted,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.title,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    color: item.isCompleted
                                        ? LockrColors.textSecondary
                                        : LockrColors.textPrimary,
                                    decoration: item.isCompleted
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                                if (item.description != null) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    item.description!,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: LockrColors.textSecondary,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: LockrColors.surfaceElevated,
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(color: LockrColors.border),
                            ),
                            child: Text(
                              item.category.toUpperCase(),
                              style: LockrText.mono(
                                fontSize: 9.5,
                                color: LockrColors.textSecondary,
                              ),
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
        );
      },
    );
  }

  Widget _buildAwarenessTab(SecurityHubRepository repo) {
    return StreamBuilder<List<AwarenessTip>>(
      stream: repo.watchTips(),
      builder: (context, snap) {
        final tips = snap.data ?? const <AwarenessTip>[];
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
            SizedBox(
              height: 32,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: cats.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (context, idx) {
                  final cat = cats[idx];
                  final active = _tipCategory == cat;
                  return InkWell(
                    onTap: () => setState(() => _tipCategory = cat),
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: active
                            ? LockrColors.pureWhite
                            : LockrColors.surface,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: active
                              ? LockrColors.pureWhite
                              : LockrColors.border,
                        ),
                      ),
                      child: Text(
                        cat,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              active ? FontWeight.w600 : FontWeight.w400,
                          color: active
                              ? LockrColors.canvas
                              : LockrColors.textSecondary,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),

            // Image 1 Docs-style Bento Grid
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
                      crossAxisSpacing: 14,
                      mainAxisSpacing: 14,
                      childAspectRatio: cols == 1 ? 2.4 : 1.55,
                    ),
                    itemCount: filtered.length,
                    itemBuilder: (context, idx) {
                      final tip = filtered[idx];
                      return InkWell(
                        onTap: () => _openTipReader(repo, tip),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: LockrColors.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: LockrColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: LockrColors.surfaceElevated,
                                      borderRadius: BorderRadius.circular(5),
                                      border: Border.all(
                                        color: LockrColors.border,
                                      ),
                                    ),
                                    child: Text(
                                      tip.category.toUpperCase(),
                                      style: LockrText.mono(
                                        fontSize: 9.5,
                                        color: LockrColors.textSecondary,
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  if (tip.isRead)
                                    Text(
                                      'READ',
                                      style: LockrText.mono(
                                        fontSize: 9.5,
                                        color: LockrColors.statusSafe,
                                      ),
                                    )
                                  else
                                    Container(
                                      width: 7,
                                      height: 7,
                                      decoration: const BoxDecoration(
                                        color: LockrColors.slateBlue,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                tip.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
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
                                    height: 1.4,
                                  ),
                                ),
                              ),
                              Text(
                                'READ GUIDE →',
                                style: LockrText.mono(
                                  fontSize: 10,
                                  color: LockrColors.pureWhite,
                                ),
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

class _HubTabButton extends StatelessWidget {
  const _HubTabButton({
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
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? LockrColors.pureWhite : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            color: active ? LockrColors.canvas : LockrColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
