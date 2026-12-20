import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/app_database.dart';
import '../../core/security/clipboard_manager.dart';
import '../../core/security/vault_session_controller.dart';
import '../../core/theme/lockr_theme.dart';
import '../../features/vault/data/vault_repository.dart';
import '../../features/vault/presentation/vault_filter_provider.dart';

/// Ctrl+K Command & Quick Vault Search Palette in Lockr's matte-obsidian
/// & sunset-orange aesthetic. Supports instant lookup, 1-click copy, and navigation.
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
        label: 'Open Vault Settings',
        hint: 'PREFS',
        icon: Icons.settings_outlined,
        onTap: () {
          Navigator.of(context).pop();
          context.go('/settings');
        },
      ),
      (
        label: 'Lock Vault Immediately',
        hint: 'CTRL+L',
        icon: Icons.lock_outline_rounded,
        onTap: () {
          Navigator.of(context).pop();
          ref.read(vaultSessionProvider.notifier).lockVault();
        },
      ),
    ];

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 540),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              color: LockrColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: LockrColors.borderStrong),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.55),
                  blurRadius: 32,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Search Input Bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 15, 14, 13),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.search_rounded,
                        size: 19,
                        color: LockrColors.orangeLight,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _queryCtrl,
                          autofocus: true,
                          onChanged: (_) => setState(() {}),
                          style: const TextStyle(
                            fontSize: 14.5,
                            color: LockrColors.pureWhite,
                          ),
                          decoration: const InputDecoration(
                            hintText:
                                'Search vault accounts or jump to screen...',
                            hintStyle: TextStyle(color: LockrColors.textMuted),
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
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: LockrColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: LockrColors.border),
                        ),
                        child: Text(
                          'ESC',
                          style: LockrText.mono(
                            fontSize: 9.5,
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
                                        c.username
                                            .toLowerCase()
                                            .contains(query) ||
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
                                    padding:
                                        const EdgeInsets.fromLTRB(10, 4, 10, 6),
                                    child: Text(
                                      query.isEmpty
                                          ? 'RECENT ACCOUNTS'
                                          : 'MATCHING ACCOUNTS (${matches.length})',
                                      style: LockrText.mono(
                                        fontSize: 9.5,
                                        color: LockrColors.textMuted,
                                        letterSpacing: 1.0,
                                      ),
                                    ),
                                  ),
                                  ...matches.map((c) {
                                    final initials = c.title.length >= 2
                                        ? c.title.substring(0, 2).toUpperCase()
                                        : (c.title.isNotEmpty
                                            ? c.title.toUpperCase()
                                            : '?');
                                    return InkWell(
                                      onTap: () => _openCredential(c),
                                      borderRadius: BorderRadius.circular(10),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 9,
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 34,
                                              height: 34,
                                              alignment: Alignment.center,
                                              decoration: BoxDecoration(
                                                color: LockrColors.surfaceSubtle,
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: LockrColors.border,
                                                ),
                                              ),
                                              child: Text(
                                                initials,
                                                style: LockrText.mono(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: LockrColors.pureWhite,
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
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 13.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color:
                                                          LockrColors.pureWhite,
                                                    ),
                                                  ),
                                                  Text(
                                                    c.username,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 11.5,
                                                      color: LockrColors
                                                          .textSecondary,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            InkWell(
                                              onTap: () =>
                                                  _copyPassword(repo, c),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 5,
                                                ),
                                                decoration: BoxDecoration(
                                                  color:
                                                      LockrColors.surfaceSubtle,
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          999),
                                                  border: Border.all(
                                                    color: LockrColors.border,
                                                  ),
                                                ),
                                                child: const Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      Icons.copy_rounded,
                                                      size: 12.5,
                                                      color: LockrColors
                                                          .orangeLight,
                                                    ),
                                                    SizedBox(width: 5),
                                                    Text(
                                                      'Copy',
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w500,
                                                        color: LockrColors
                                                            .textPrimary,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }),
                                  if (matchedActions.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 6,
                                      ),
                                      child: Divider(
                                        height: 1,
                                        color: LockrColors.border
                                            .withValues(alpha: 0.6),
                                      ),
                                    ),
                                ],
                                if (matchedActions.isNotEmpty) ...[
                                  Padding(
                                    padding:
                                        const EdgeInsets.fromLTRB(10, 4, 10, 6),
                                    child: Text(
                                      'QUICK ACTIONS',
                                      style: LockrText.mono(
                                        fontSize: 9.5,
                                        color: LockrColors.textMuted,
                                        letterSpacing: 1.0,
                                      ),
                                    ),
                                  ),
                                  ...matchedActions.map(
                                    (action) => InkWell(
                                      onTap: action.onTap,
                                      borderRadius: BorderRadius.circular(10),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 9,
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              action.icon,
                                              size: 16,
                                              color: LockrColors.textSecondary,
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Text(
                                                action.label,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  color:
                                                      LockrColors.textPrimary,
                                                ),
                                              ),
                                            ),
                                            Text(
                                              action.hint,
                                              style: LockrText.mono(
                                                fontSize: 9.5,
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
                                  const Padding(
                                    padding: EdgeInsets.all(28),
                                    child: Center(
                                      child: Text(
                                        'No matching accounts or commands.',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: LockrColors.textSecondary,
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
        ),
      ),
    );
  }
}
