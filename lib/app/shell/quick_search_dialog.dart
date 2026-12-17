import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/app_database.dart';
import '../../core/security/clipboard_manager.dart';
import '../../core/security/vault_session_controller.dart';
import '../../core/theme/lockr_theme.dart';
import '../../features/vault/data/vault_repository.dart';
import '../../features/vault/presentation/vault_filter_provider.dart';

/// Ctrl+K Command & Quick Vault Search Palette (inspired by Image 1's sidebar search).
/// Allows instant credential lookup, 1-click password copy, and quick navigation.
class QuickSearchDialog extends ConsumerStatefulWidget {
  const QuickSearchDialog({super.key});

  @override
  ConsumerState<QuickSearchDialog> createState() => _QuickSearchDialogState();
}

class _QuickSearchDialogState extends ConsumerState<QuickSearchDialog> {
  final _queryCtrl = TextEditingController();

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  Future<void> _copyPassword(VaultRepository repo, Credential cred) async {
    final clear = await repo.decryptPassword(cred);
    final clearSec =
        ref.read(vaultSessionProvider).header?.clipboardClearSeconds ?? 30;
    await ref.read(clipboardManagerProvider.notifier).copySensitive(
          clear,
          label: '${cred.title} password',
          clearAfterSeconds: clearSec,
        );
    if (mounted) Navigator.of(context).pop();
  }

  void _openCredential(Credential cred) {
    ref.read(vaultFilterProvider.notifier)
      ..resetAll()
      ..selectCredential(cred.id);
    Navigator.of(context).pop();
    context.go('/vault');
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(vaultRepositoryProvider);
    final query = _queryCtrl.text.trim().toLowerCase();

    final quickActions = [
      (
        label: 'Go to Security Dashboard',
        hint: 'HOME',
        icon: Icons.grid_view_outlined,
        onTap: () {
          Navigator.of(context).pop();
          context.go('/dashboard');
        },
      ),
      (
        label: 'Open Password Generator',
        hint: 'TOOL',
        icon: Icons.auto_awesome_outlined,
        onTap: () {
          Navigator.of(context).pop();
          context.go('/generator');
        },
      ),
      (
        label: 'Open Security Hub (Checklist & Tips)',
        hint: 'HUB',
        icon: Icons.verified_user_outlined,
        onTap: () {
          Navigator.of(context).pop();
          context.go('/hub');
        },
      ),
      (
        label: 'Lock Vault Immediately',
        hint: 'CTRL+L',
        icon: Icons.lock_outline,
        onTap: () {
          Navigator.of(context).pop();
          ref.read(vaultSessionProvider.notifier).lockVault();
        },
      ),
    ];

    return Dialog(
      backgroundColor: LockrColors.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: LockrColors.borderStrong),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Search Input Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
              child: Row(
                children: [
                  const Icon(
                    Icons.search_rounded,
                    size: 19,
                    color: LockrColors.textSecondary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _queryCtrl,
                      autofocus: true,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(
                        fontSize: 14.5,
                        color: LockrColors.textPrimary,
                      ),
                      decoration: const InputDecoration(
                        hintText: 'Search vault accounts or jump to screen...',
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: LockrColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: LockrColors.border),
                    ),
                    child: Text(
                      'ESC',
                      style: LockrText.mono(
                        fontSize: 10,
                        color: LockrColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Results List
            Flexible(
              child: repo == null
                  ? const SizedBox.shrink()
                  : StreamBuilder<List<Credential>>(
                      stream: repo.watchAllCredentials(),
                      builder: (context, snap) {
                        final all = (snap.data ?? const <Credential>[])
                            .where((c) => !c.isArchived)
                            .toList();
                        final matches = query.isEmpty
                            ? all.take(5).toList()
                            : all
                                .where((c) =>
                                    c.title.toLowerCase().contains(query) ||
                                    c.username.toLowerCase().contains(query) ||
                                    (c.websiteUrl ?? '')
                                        .toLowerCase()
                                        .contains(query))
                                .take(8)
                                .toList();

                        final matchedActions = query.isEmpty
                            ? quickActions
                            : quickActions
                                .where((a) =>
                                    a.label.toLowerCase().contains(query))
                                .toList();

                        return ListView(
                          shrinkWrap: true,
                          padding: const EdgeInsets.all(10),
                          children: [
                            if (matches.isNotEmpty) ...[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
                                child: Text(
                                  query.isEmpty
                                      ? 'RECENT ACCOUNTS'
                                      : 'MATCHING ACCOUNTS (${matches.length})',
                                  style: LockrText.mono(
                                    fontSize: 10,
                                    color: LockrColors.textMuted,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                              ),
                              ...matches.map(
                                (c) => InkWell(
                                  onTap: () => _openCredential(c),
                                  borderRadius: BorderRadius.circular(8),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 30,
                                          height: 30,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            color: LockrColors.canvas,
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            border: Border.all(
                                              color: LockrColors.border,
                                            ),
                                          ),
                                          child: Text(
                                            c.title.isNotEmpty
                                                ? c.title
                                                    .substring(0, 1)
                                                    .toUpperCase()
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
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                c.title,
                                                style: const TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                              Text(
                                                c.username,
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                  color:
                                                      LockrColors.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        OutlinedButton.icon(
                                          onPressed: () =>
                                              _copyPassword(repo, c),
                                          style: OutlinedButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 6,
                                            ),
                                            minimumSize: Size.zero,
                                          ),
                                          icon: const Icon(
                                            Icons.copy_rounded,
                                            size: 13,
                                          ),
                                          label: Text(
                                            'COPY',
                                            style: LockrText.mono(fontSize: 10),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],
                            if (matchedActions.isNotEmpty) ...[
                              Padding(
                                padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
                                child: Text(
                                  'QUICK ACTIONS',
                                  style: LockrText.mono(
                                    fontSize: 10,
                                    color: LockrColors.textMuted,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                              ),
                              ...matchedActions.map(
                                (a) => InkWell(
                                  onTap: a.onTap,
                                  borderRadius: BorderRadius.circular(8),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 9,
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          a.icon,
                                          size: 16,
                                          color: LockrColors.textSecondary,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            a.label,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              color: LockrColors.textPrimary,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          a.hint,
                                          style: LockrText.mono(
                                            fontSize: 10,
                                            color: LockrColors.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                            if (matches.isEmpty && matchedActions.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(24),
                                child: Center(
                                  child: Text(
                                    'NO MATCHING ACCOUNTS OR ACTIONS',
                                    style: LockrText.mono(
                                      fontSize: 11,
                                      color: LockrColors.textMuted,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
