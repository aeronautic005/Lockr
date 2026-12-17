import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../core/security/clipboard_manager.dart';
import '../../../core/security/vault_session_controller.dart';
import '../../../core/theme/lockr_theme.dart';
import '../data/vault_repository.dart';
import 'credential_detail_pane.dart';
import 'credential_form_dialog.dart';
import 'vault_filter_provider.dart';

/// Account Vault screen:
/// - Desktop (>= 900px): Center searchable list (~360px) + Right Detail Inspector
///   (forming the 3-pane layout alongside AppShell's left sidebar).
/// - Mobile (< 900px): Full-screen searchable list -> taps into Detail Inspector.
class VaultScreen extends ConsumerStatefulWidget {
  const VaultScreen({super.key});

  @override
  ConsumerState<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends ConsumerState<VaultScreen> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openCreateDialog(
    VaultRepository repo,
    List<Category> categories,
  ) async {
    final draft = await showDialog<CredentialDraft>(
      context: context,
      builder: (_) => CredentialFormDialog(categories: categories),
    );
    if (draft == null) return;
    final newId = await repo.createCredential(draft);
    ref.read(vaultFilterProvider.notifier).selectCredential(newId);
  }

  Future<void> _openEditDialog(
    VaultRepository repo,
    List<Category> categories,
    Credential existing,
    List<Tag> currentTags,
  ) async {
    final clearPassword = await repo.decryptPassword(existing);
    final clearNotes = await repo.decryptNotes(existing);
    if (!mounted) return;

    final draft = await showDialog<CredentialDraft>(
      context: context,
      builder: (_) => CredentialFormDialog(
        categories: categories,
        existing: existing,
        initialPassword: clearPassword,
        initialNotes: clearNotes,
        initialTags: currentTags.map((t) => t.name).toList(),
      ),
    );
    if (draft == null) return;
    await repo.updateCredential(existing: existing, draft: draft);
  }

  Future<void> _confirmDelete(
    VaultRepository repo,
    Credential credential,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: LockrColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: LockrColors.borderStrong),
        ),
        title: Text(
          'DELETE CREDENTIAL',
          style: LockrText.mono(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Permanently delete "${credential.title}" and its password history? This cannot be undone.',
          style: const TextStyle(
            fontSize: 13,
            color: LockrColors.textSecondary,
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: LockrColors.statusDanger,
              foregroundColor: LockrColors.pureWhite,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await repo.deleteCredential(credential);
      ref.read(vaultFilterProvider.notifier).selectCredential(null);
    }
  }

  Future<void> _quickCopyPassword(
    VaultRepository repo,
    Credential credential,
  ) async {
    final clear = await repo.decryptPassword(credential);
    final clearSec =
        ref.read(vaultSessionProvider).header?.clipboardClearSeconds ?? 30;
    await ref.read(clipboardManagerProvider.notifier).copySensitive(
          clear,
          label: '${credential.title} password',
          clearAfterSeconds: clearSec,
        );
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(vaultRepositoryProvider);
    final filter = ref.watch(vaultFilterProvider);
    final isDesktop = MediaQuery.sizeOf(context).width >= 900;

    if (repo == null) return const SizedBox.shrink();

    return StreamBuilder<List<Credential>>(
      stream: repo.watchAllCredentials(),
      builder: (context, credSnap) {
        final allCredentials = credSnap.data ?? const <Credential>[];
        return StreamBuilder<List<Category>>(
          stream: repo.watchCategories(),
          builder: (context, catSnap) {
            final categories = catSnap.data ?? const <Category>[];
            final categoryNames = {for (final c in categories) c.id: c.name};

            return StreamBuilder<Map<String, List<Tag>>>(
              stream: repo.watchCredentialTagsMap(),
              builder: (context, tagMapSnap) {
                final tagsMap = tagMapSnap.data ?? const <String, List<Tag>>{};

                // Compute reuse map across active credentials
                final activeCreds =
                    allCredentials.where((c) => !c.isArchived).toList();
                final fpCounts = <String, int>{};
                for (final c in activeCreds) {
                  final fp = c.passwordHashFingerprint;
                  if (fp != null && fp.isNotEmpty) {
                    fpCounts[fp] = (fpCounts[fp] ?? 0) + 1;
                  }
                }
                final agedCutoff =
                    DateTime.now().subtract(const Duration(days: 180));

                // Apply active filters
                final filtered = allCredentials.where((c) {
                  // View mode (all / favorites / archive)
                  switch (filter.viewMode) {
                    case VaultViewMode.all:
                      if (c.isArchived) return false;
                    case VaultViewMode.favorites:
                      if (c.isArchived || !c.isFavorite) return false;
                    case VaultViewMode.archive:
                      if (!c.isArchived) return false;
                  }

                  // Category filter
                  if (filter.selectedCategoryId != null &&
                      c.categoryId != filter.selectedCategoryId) {
                    return false;
                  }

                  // Tag filter
                  if (filter.selectedTagId != null) {
                    final credTags = tagsMap[c.id] ?? const <Tag>[];
                    if (!credTags.any((t) => t.id == filter.selectedTagId)) {
                      return false;
                    }
                  }

                  // Audit filter
                  switch (filter.auditFilter) {
                    case VaultAuditFilter.none:
                      break;
                    case VaultAuditFilter.weak:
                      if (c.strengthScore >= 50) return false;
                    case VaultAuditFilter.reused:
                      if ((fpCounts[c.passwordHashFingerprint] ?? 0) <= 1) {
                        return false;
                      }
                    case VaultAuditFilter.aged:
                      if (!c.passwordUpdatedAt.isBefore(agedCutoff)) {
                        return false;
                      }
                    case VaultAuditFilter.missing2fa:
                      if (c.has2faEnabled) return false;
                  }

                  // Search query
                  final q = filter.searchQuery.trim().toLowerCase();
                  if (q.isNotEmpty) {
                    final inTitle = c.title.toLowerCase().contains(q);
                    final inUser = c.username.toLowerCase().contains(q);
                    final inUrl =
                        (c.websiteUrl ?? '').toLowerCase().contains(q);
                    final inTags = (tagsMap[c.id] ?? const <Tag>[])
                        .any((t) => t.name.toLowerCase().contains(q));
                    if (!inTitle && !inUser && !inUrl && !inTags) return false;
                  }

                  return true;
                }).toList();

                // Resolve selected credential
                Credential? selected;
                if (filter.selectedCredentialId != null) {
                  selected = filtered
                      .where((c) => c.id == filter.selectedCredentialId)
                      .firstOrNull;
                }
                if (selected == null && isDesktop && filtered.isNotEmpty) {
                  selected = filtered.first;
                }

                // Mobile detail-only view
                if (!isDesktop && selected != null) {
                  final sel = selected;
                  final selTags = tagsMap[sel.id] ?? const <Tag>[];
                  return CredentialDetailPane(
                    credential: sel,
                    categoryName: categoryNames[sel.categoryId],
                    tags: selTags,
                    isReused: (fpCounts[sel.passwordHashFingerprint] ?? 0) > 1,
                    showBackButton: true,
                    onBack: () => ref
                        .read(vaultFilterProvider.notifier)
                        .selectCredential(null),
                    onEdit: () =>
                        _openEditDialog(repo, categories, sel, selTags),
                    onDelete: () => _confirmDelete(repo, sel),
                  );
                }

                final listPane = _VaultListPane(
                  searchController: _searchController,
                  filter: filter,
                  credentials: filtered,
                  categoryNames: categoryNames,
                  selectedId: selected?.id,
                  onSearchChanged: (q) =>
                      ref.read(vaultFilterProvider.notifier).setSearchQuery(q),
                  onSelectAuditFilter: (f) => ref
                      .read(vaultFilterProvider.notifier)
                      .selectAuditFilter(f),
                  onClearAllFilters: () {
                    _searchController.clear();
                    ref.read(vaultFilterProvider.notifier).resetAll();
                  },
                  onSelectCredential: (c) => ref
                      .read(vaultFilterProvider.notifier)
                      .selectCredential(c.id),
                  onQuickCopy: (c) => _quickCopyPassword(repo, c),
                  onAddNew: () => _openCreateDialog(repo, categories),
                );

                if (!isDesktop) {
                  return listPane;
                }

                return Row(
                  children: [
                    SizedBox(width: 370, child: listPane),
                    const VerticalDivider(width: 1),
                    Expanded(
                      child: selected == null
                          ? _EmptyDetailState(
                              hasAnyItems: allCredentials.isNotEmpty,
                              onAddNew: () =>
                                  _openCreateDialog(repo, categories),
                            )
                          : CredentialDetailPane(
                              credential: selected,
                              categoryName: categoryNames[selected.categoryId],
                              tags: tagsMap[selected.id] ?? const <Tag>[],
                              isReused:
                                  (fpCounts[selected.passwordHashFingerprint] ??
                                          0) >
                                      1,
                              onEdit: () => _openEditDialog(
                                repo,
                                categories,
                                selected!,
                                tagsMap[selected.id] ?? const <Tag>[],
                              ),
                              onDelete: () => _confirmDelete(repo, selected!),
                            ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }
}

class _VaultListPane extends StatelessWidget {
  const _VaultListPane({
    required this.searchController,
    required this.filter,
    required this.credentials,
    required this.categoryNames,
    required this.selectedId,
    required this.onSearchChanged,
    required this.onSelectAuditFilter,
    required this.onClearAllFilters,
    required this.onSelectCredential,
    required this.onQuickCopy,
    required this.onAddNew,
  });

  final TextEditingController searchController;
  final VaultFilterState filter;
  final List<Credential> credentials;
  final Map<String, String> categoryNames;
  final String? selectedId;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<VaultAuditFilter> onSelectAuditFilter;
  final VoidCallback onClearAllFilters;
  final ValueChanged<Credential> onSelectCredential;
  final ValueChanged<Credential> onQuickCopy;
  final VoidCallback onAddNew;

  bool get _hasActiveFilter =>
      filter.searchQuery.trim().isNotEmpty ||
      filter.viewMode != VaultViewMode.all ||
      filter.selectedCategoryId != null ||
      filter.selectedTagId != null ||
      filter.auditFilter != VaultAuditFilter.none;

  String get _headerTitle {
    if (filter.viewMode == VaultViewMode.favorites) return 'FAVORITES';
    if (filter.viewMode == VaultViewMode.archive) return 'ARCHIVE';
    if (filter.selectedCategoryId != null) {
      return (categoryNames[filter.selectedCategoryId] ?? 'CATEGORY')
          .toUpperCase();
    }
    if (filter.selectedTagId != null) return 'TAGGED ACCOUNTS';
    return 'ACCOUNT VAULT';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: LockrColors.canvas,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header + Add Button
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _headerTitle,
                        style: LockrText.mono(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Text(
                            '${credentials.length} ${credentials.length == 1 ? 'ITEM' : 'ITEMS'}',
                            style: LockrText.mono(
                              fontSize: 10,
                              color: LockrColors.textMuted,
                            ),
                          ),
                          if (_hasActiveFilter) ...[
                            const SizedBox(width: 8),
                            InkWell(
                              onTap: onClearAllFilters,
                              borderRadius: BorderRadius.circular(4),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                ),
                                child: Text(
                                  'RESET',
                                  style: LockrText.mono(
                                    fontSize: 9.5,
                                    color: LockrColors.slateBlue,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                FilledButton.icon(
                  onPressed: onAddNew,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('New'),
                ),
              ],
            ),
          ),

          // Search Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: TextField(
              controller: searchController,
              onChanged: onSearchChanged,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Search accounts, emails, tags...',
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: LockrColors.textMuted,
                ),
                suffixIcon: filter.searchQuery.isNotEmpty
                    ? IconButton(
                        onPressed: () {
                          searchController.clear();
                          onSearchChanged('');
                        },
                        icon: const Icon(
                          Icons.close,
                          size: 16,
                          color: LockrColors.textMuted,
                        ),
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Audit Filter Chips
          SizedBox(
            height: 32,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              children: [
                _AuditChip(
                  label: 'All',
                  active: filter.auditFilter == VaultAuditFilter.none,
                  onTap: () => onSelectAuditFilter(VaultAuditFilter.none),
                ),
                const SizedBox(width: 6),
                _AuditChip(
                  label: 'Weak',
                  active: filter.auditFilter == VaultAuditFilter.weak,
                  dotColor: LockrColors.statusDanger,
                  onTap: () => onSelectAuditFilter(VaultAuditFilter.weak),
                ),
                const SizedBox(width: 6),
                _AuditChip(
                  label: 'Reused',
                  active: filter.auditFilter == VaultAuditFilter.reused,
                  dotColor: LockrColors.statusDanger,
                  onTap: () => onSelectAuditFilter(VaultAuditFilter.reused),
                ),
                const SizedBox(width: 6),
                _AuditChip(
                  label: 'Aged 6m+',
                  active: filter.auditFilter == VaultAuditFilter.aged,
                  dotColor: LockrColors.statusWarning,
                  onTap: () => onSelectAuditFilter(VaultAuditFilter.aged),
                ),
                const SizedBox(width: 6),
                _AuditChip(
                  label: 'No 2FA',
                  active: filter.auditFilter == VaultAuditFilter.missing2fa,
                  dotColor: LockrColors.statusWarning,
                  onTap: () => onSelectAuditFilter(VaultAuditFilter.missing2fa),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),

          // Accounts List
          Expanded(
            child: credentials.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.key_off_outlined,
                            size: 32,
                            color: LockrColors.textMuted,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'NO CREDENTIALS MATCH',
                            style: LockrText.mono(
                              fontSize: 11,
                              color: LockrColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Add an account or clear active filters.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: LockrColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: credentials.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final cred = credentials[index];
                      final isSelected = cred.id == selectedId;
                      final dotColor = cred.strengthScore >= 75
                          ? LockrColors.statusSafe
                          : cred.strengthScore >= 50
                              ? LockrColors.statusWarning
                              : LockrColors.statusDanger;

                      return InkWell(
                        onTap: () => onSelectCredential(cred),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? LockrColors.surfaceElevated
                                : LockrColors.surface,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isSelected
                                  ? LockrColors.borderStrong
                                  : LockrColors.border,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: LockrColors.canvas,
                                  borderRadius: BorderRadius.circular(7),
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
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              color: LockrColors.textPrimary,
                                            ),
                                          ),
                                        ),
                                        if (cred.isFavorite) ...[
                                          const SizedBox(width: 5),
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
                              const SizedBox(width: 8),
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: dotColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 4),
                              IconButton(
                                tooltip: 'Copy password',
                                onPressed: () => onQuickCopy(cred),
                                constraints: const BoxConstraints(
                                  minWidth: 30,
                                  minHeight: 30,
                                ),
                                padding: EdgeInsets.zero,
                                icon: const Icon(
                                  Icons.copy_rounded,
                                  size: 15,
                                  color: LockrColors.textMuted,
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
    );
  }
}

class _AuditChip extends StatelessWidget {
  const _AuditChip({
    required this.label,
    required this.active,
    required this.onTap,
    this.dotColor,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? LockrColors.pureWhite : LockrColors.surface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active ? LockrColors.pureWhite : LockrColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dotColor != null && !active) ...[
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
                fontSize: 11.5,
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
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

class _EmptyDetailState extends StatelessWidget {
  const _EmptyDetailState({
    required this.hasAnyItems,
    required this.onAddNew,
  });

  final bool hasAnyItems;
  final VoidCallback onAddNew;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: LockrColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: LockrColors.border),
              ),
              child: const Icon(
                Icons.key_outlined,
                color: LockrColors.textSecondary,
                size: 24,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              hasAnyItems ? 'SELECT AN ACCOUNT' : 'YOUR VAULT IS EMPTY',
              style: LockrText.mono(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hasAnyItems
                  ? 'Choose an entry from the list to inspect credentials, 2FA status, and password history.'
                  : 'Add your first login credential to start tracking password health and your Security Score.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: LockrColors.textSecondary,
                height: 1.5,
              ),
            ),
            if (!hasAnyItems) ...[
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: onAddNew,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add First Credential'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
