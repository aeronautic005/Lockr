import 'dart:async';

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

/// Account Vault screen in Lockr's Black & Sunset Orange Finovo design:
/// - Unified top bar with title, live health subtitle, full-pill search, & radiant "+ Add Login" CTA.
/// - Segmented audit filter bar with live counts (never clipped).
/// - Desktop (>= 960px): Bento 2-column split (370px obsidian Accounts Card + Right Detail Inspector).
/// - Mobile (< 960px): Full-screen Accounts list -> taps into Detail Inspector.
class VaultScreen extends ConsumerStatefulWidget {
  const VaultScreen({super.key});

  @override
  ConsumerState<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends ConsumerState<VaultScreen> {
  final _searchController = TextEditingController();
  String? _quickCopiedId;
  Timer? _quickCopiedTimer;
  int _sortMode = 0; // 0 = A-Z, 1 = Recent, 2 = Weakest first

  @override
  void dispose() {
    _searchController.dispose();
    _quickCopiedTimer?.cancel();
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
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: LockrColors.borderStrong),
        ),
        title: const Text(
          'Delete Account',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: LockrColors.pureWhite,
          ),
        ),
        content: Text(
          'Permanently delete "${credential.title}" and its encrypted password history? This cannot be undone.',
          style: const TextStyle(
            fontSize: 13,
            color: LockrColors.textSecondary,
            height: 1.45,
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
    _quickCopiedTimer?.cancel();
    if (mounted) {
      setState(() => _quickCopiedId = credential.id);
      _quickCopiedTimer = Timer(const Duration(milliseconds: 1500), () {
        if (mounted) setState(() => _quickCopiedId = null);
      });
    }
  }

  String _resolveHeaderTitle(
    VaultFilterState filter,
    Map<String, String> categoryNames,
  ) {
    if (filter.viewMode == VaultViewMode.favorites) return 'Favorites';
    if (filter.viewMode == VaultViewMode.archive) return 'Archived Vault';
    if (filter.selectedCategoryId != null) {
      return categoryNames[filter.selectedCategoryId] ?? 'Category';
    }
    if (filter.selectedTagId != null) return 'Tagged Accounts';
    return 'Account Vault';
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(vaultRepositoryProvider);
    final filter = ref.watch(vaultFilterProvider);
    final isDesktop = MediaQuery.sizeOf(context).width >= 960;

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

                // Compute audit metrics across active credentials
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

                final weakCount =
                    activeCreds.where((c) => c.strengthScore < 50).length;
                final reusedCount = activeCreds
                    .where((c) => (fpCounts[c.passwordHashFingerprint] ?? 0) > 1)
                    .length;
                final agedCount = activeCreds
                    .where((c) => c.passwordUpdatedAt.isBefore(agedCutoff))
                    .length;
                final no2faCount =
                    activeCreds.where((c) => !c.has2faEnabled).length;
                final strongCount =
                    activeCreds.where((c) => c.strengthScore >= 75).length;

                // Apply active filters
                final filtered = allCredentials.where((c) {
                  switch (filter.viewMode) {
                    case VaultViewMode.all:
                      if (c.isArchived) return false;
                    case VaultViewMode.favorites:
                      if (c.isArchived || !c.isFavorite) return false;
                    case VaultViewMode.archive:
                      if (!c.isArchived) return false;
                  }

                  if (filter.selectedCategoryId != null &&
                      c.categoryId != filter.selectedCategoryId) {
                    return false;
                  }

                  if (filter.selectedTagId != null) {
                    final credTags = tagsMap[c.id] ?? const <Tag>[];
                    if (!credTags.any((t) => t.id == filter.selectedTagId)) {
                      return false;
                    }
                  }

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

                // Apply selected sort order
                filtered.sort((a, b) {
                  if (_sortMode == 1) {
                    return b.updatedAt.compareTo(a.updatedAt);
                  }
                  if (_sortMode == 2) {
                    final scoreCmp = a.strengthScore.compareTo(b.strengthScore);
                    if (scoreCmp != 0) return scoreCmp;
                  }
                  return a.title.toLowerCase().compareTo(b.title.toLowerCase());
                });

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

                final hasActiveFilter = filter.searchQuery.trim().isNotEmpty ||
                    filter.viewMode != VaultViewMode.all ||
                    filter.selectedCategoryId != null ||
                    filter.selectedTagId != null ||
                    filter.auditFilter != VaultAuditFilter.none;

                final headerTitle = _resolveHeaderTitle(filter, categoryNames);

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
                      // 1. Unified Top Header Bar (Matches Dashboard Aesthetic)
                      Wrap(
                        spacing: 14,
                        runSpacing: 12,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    headerTitle,
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                      color: LockrColors.pureWhite,
                                      letterSpacing: -0.4,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: LockrColors.surfaceElevated,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: LockrColors.border,
                                      ),
                                    ),
                                    child: Text(
                                      '${filtered.length} ${filtered.length == 1 ? 'account' : 'accounts'}',
                                      style: LockrText.mono(
                                        fontSize: 10.5,
                                        color: LockrColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                  if (hasActiveFilter) ...[
                                    const SizedBox(width: 8),
                                    InkWell(
                                      onTap: () {
                                        _searchController.clear();
                                        ref
                                            .read(vaultFilterProvider.notifier)
                                            .resetAll();
                                      },
                                      borderRadius: BorderRadius.circular(999),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: LockrColors.orange
                                              .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          border: Border.all(
                                            color: LockrColors.orange
                                                .withValues(alpha: 0.35),
                                          ),
                                        ),
                                        child: Text(
                                          'Reset filters ✕',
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
                              const SizedBox(height: 3),
                              Text(
                                '${activeCreds.length} encrypted logins · $strongCount strong · $weakCount weak',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: LockrColors.textSecondary,
                                ),
                              ),
                            ],
                          ),

                          // Search Pill + Radiant Orange "+ Add Login" CTA
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              SizedBox(
                                width: isDesktop ? 280 : 220,
                                height: 40,
                                child: TextField(
                                  controller: _searchController,
                                  onChanged: (q) => ref
                                      .read(vaultFilterProvider.notifier)
                                      .setSearchQuery(q),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: LockrColors.pureWhite,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: 'Search accounts, emails, tags...',
                                    hintStyle: const TextStyle(
                                      fontSize: 12.5,
                                      color: LockrColors.textMuted,
                                    ),
                                    filled: true,
                                    fillColor: LockrColors.surface,
                                    prefixIcon: const Icon(
                                      Icons.search_rounded,
                                      size: 17,
                                      color: LockrColors.textSecondary,
                                    ),
                                    suffixIcon: filter.searchQuery.isNotEmpty
                                        ? IconButton(
                                            onPressed: () {
                                              _searchController.clear();
                                              ref
                                                  .read(vaultFilterProvider
                                                      .notifier)
                                                  .setSearchQuery('');
                                            },
                                            icon: const Icon(
                                              Icons.close_rounded,
                                              size: 15,
                                              color: LockrColors.textMuted,
                                            ),
                                          )
                                        : null,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 0,
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(999),
                                      borderSide: const BorderSide(
                                        color: LockrColors.border,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(999),
                                      borderSide: const BorderSide(
                                        color: LockrColors.orange,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: () => _openCreateDialog(repo, categories),
                                borderRadius: BorderRadius.circular(999),
                                child: Container(
                                  height: 40,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: LockrColors.orangeButtonGradient,
                                    borderRadius: BorderRadius.circular(999),
                                    boxShadow: [
                                      BoxShadow(
                                        color: LockrColors.orange
                                            .withValues(alpha: 0.28),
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
                                        size: 17,
                                        color: LockrColors.warmStoneDark,
                                      ),
                                      SizedBox(width: 6),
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
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // 2. Segmented Audit Filter Bar (Full-Width, Zero Clipping)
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
                                children: [
                                  _AuditSegmentPill(
                                    label: 'All',
                                    count: activeCreds.length,
                                    active: filter.auditFilter ==
                                        VaultAuditFilter.none,
                                    onTap: () => ref
                                        .read(vaultFilterProvider.notifier)
                                        .selectAuditFilter(
                                            VaultAuditFilter.none),
                                  ),
                                  _AuditSegmentPill(
                                    label: 'Weak',
                                    count: weakCount,
                                    dotColor: LockrColors.statusDanger,
                                    active: filter.auditFilter ==
                                        VaultAuditFilter.weak,
                                    onTap: () => ref
                                        .read(vaultFilterProvider.notifier)
                                        .selectAuditFilter(
                                            VaultAuditFilter.weak),
                                  ),
                                  _AuditSegmentPill(
                                    label: 'Reused',
                                    count: reusedCount,
                                    dotColor: LockrColors.statusDanger,
                                    active: filter.auditFilter ==
                                        VaultAuditFilter.reused,
                                    onTap: () => ref
                                        .read(vaultFilterProvider.notifier)
                                        .selectAuditFilter(
                                            VaultAuditFilter.reused),
                                  ),
                                  _AuditSegmentPill(
                                    label: 'Aged 6m+',
                                    count: agedCount,
                                    dotColor: LockrColors.orangeLight,
                                    active: filter.auditFilter ==
                                        VaultAuditFilter.aged,
                                    onTap: () => ref
                                        .read(vaultFilterProvider.notifier)
                                        .selectAuditFilter(
                                            VaultAuditFilter.aged),
                                  ),
                                  _AuditSegmentPill(
                                    label: 'No 2FA',
                                    count: no2faCount,
                                    dotColor: LockrColors.orangeLight,
                                    active: filter.auditFilter ==
                                        VaultAuditFilter.missing2fa,
                                    onTap: () => ref
                                        .read(vaultFilterProvider.notifier)
                                        .selectAuditFilter(
                                            VaultAuditFilter.missing2fa),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (isDesktop)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 6,
                              ),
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
                                    decoration: const BoxDecoration(
                                      color: LockrColors.statusSafe,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Text(
                                    'AES-256-GCM · ZERO-KNOWLEDGE',
                                    style: LockrText.mono(
                                      fontSize: 9.5,
                                      color: LockrColors.textSecondary,
                                      letterSpacing: 0.7,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // 3. Bento 2-Column Workspace (Accounts List Card + Detail Inspector)
                      Expanded(
                        child: isDesktop
                            ? Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  SizedBox(
                                    width: 360,
                                    child: _VaultAccountsCard(
                                      credentials: filtered,
                                      categoryNames: categoryNames,
                                      selectedId: selected?.id,
                                      quickCopiedId: _quickCopiedId,
                                      sortMode: _sortMode,
                                      onCycleSort: () => setState(
                                        () => _sortMode = (_sortMode + 1) % 3,
                                      ),
                                      onSelectCredential: (c) => ref
                                          .read(vaultFilterProvider.notifier)
                                          .selectCredential(c.id),
                                      onQuickCopy: (c) =>
                                          _quickCopyPassword(repo, c),
                                      onAddNew: () =>
                                          _openCreateDialog(repo, categories),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: selected == null
                                        ? _EmptyDetailState(
                                            hasAnyItems:
                                                allCredentials.isNotEmpty,
                                            onAddNew: () => _openCreateDialog(
                                                repo, categories),
                                          )
                                        : CredentialDetailPane(
                                            credential: selected,
                                            categoryName: categoryNames[
                                                selected.categoryId],
                                            tags: tagsMap[selected.id] ??
                                                const <Tag>[],
                                            isReused: (fpCounts[selected
                                                        .passwordHashFingerprint] ??
                                                    0) >
                                                1,
                                            onEdit: () => _openEditDialog(
                                              repo,
                                              categories,
                                              selected!,
                                              tagsMap[selected.id] ??
                                                  const <Tag>[],
                                            ),
                                            onDelete: () =>
                                                _confirmDelete(repo, selected!),
                                          ),
                                  ),
                                ],
                              )
                            : _VaultAccountsCard(
                                credentials: filtered,
                                categoryNames: categoryNames,
                                selectedId: selected?.id,
                                quickCopiedId: _quickCopiedId,
                                sortMode: _sortMode,
                                onCycleSort: () => setState(
                                  () => _sortMode = (_sortMode + 1) % 3,
                                ),
                                onSelectCredential: (c) => ref
                                    .read(vaultFilterProvider.notifier)
                                    .selectCredential(c.id),
                                onQuickCopy: (c) => _quickCopyPassword(repo, c),
                                onAddNew: () =>
                                    _openCreateDialog(repo, categories),
                              ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

class _VaultAccountsCard extends StatelessWidget {
  const _VaultAccountsCard({
    required this.credentials,
    required this.categoryNames,
    required this.selectedId,
    required this.quickCopiedId,
    required this.sortMode,
    required this.onCycleSort,
    required this.onSelectCredential,
    required this.onQuickCopy,
    required this.onAddNew,
  });

  final List<Credential> credentials;
  final Map<String, String> categoryNames;
  final String? selectedId;
  final String? quickCopiedId;
  final int sortMode;
  final VoidCallback onCycleSort;
  final ValueChanged<Credential> onSelectCredential;
  final ValueChanged<Credential> onQuickCopy;
  final VoidCallback onAddNew;

  String get _sortLabel {
    switch (sortMode) {
      case 1:
        return 'Recent';
      case 2:
        return 'Weakest';
      default:
        return 'A–Z';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: LockrColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: LockrColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Clean Header with Count Pill + Clickable Sort Pill
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 14, 14),
            child: Row(
              children: [
                const Text(
                  'Saved Accounts',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: LockrColors.pureWhite,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: LockrColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: LockrColors.border),
                  ),
                  child: Text(
                    '${credentials.length}',
                    style: LockrText.mono(
                      fontSize: 10,
                      color: LockrColors.textSecondary,
                    ),
                  ),
                ),
                const Spacer(),
                Tooltip(
                  message: 'Change sort order',
                  child: InkWell(
                    onTap: onCycleSort,
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: LockrColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: LockrColors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.swap_vert_rounded,
                            size: 13,
                            color: LockrColors.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _sortLabel,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: LockrColors.textPrimary,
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
          Divider(
            height: 1,
            color: LockrColors.border.withValues(alpha: 0.8),
          ),

          // Minimal, Borderless Account Rows (Zero Box-in-Box Clutter)
          Expanded(
            child: credentials.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: LockrColors.surfaceElevated,
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(color: LockrColors.border),
                            ),
                            child: const Icon(
                              Icons.key_off_outlined,
                              size: 20,
                              color: LockrColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'No matching accounts',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: LockrColors.pureWhite,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Add a login or clear active filters.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: LockrColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    itemCount: credentials.length,
                    separatorBuilder: (_, index) {
                      final currSel = credentials[index].id == selectedId;
                      final nextSel = index + 1 < credentials.length &&
                          credentials[index + 1].id == selectedId;
                      if (currSel || nextSel) {
                        return const SizedBox(height: 4);
                      }
                      return Divider(
                        height: 1,
                        indent: 12,
                        endIndent: 12,
                        color: LockrColors.border.withValues(alpha: 0.45),
                      );
                    },
                    itemBuilder: (context, index) {
                      final cred = credentials[index];
                      final isSelected = cred.id == selectedId;
                      final justCopied = cred.id == quickCopiedId;
                      final catName = categoryNames[cred.categoryId];
                      final dotColor = cred.strengthScore >= 75
                          ? LockrColors.statusSafe
                          : cred.strengthScore >= 50
                              ? LockrColors.orangeLight
                              : LockrColors.statusDanger;
                      final initials = cred.title.length >= 2
                          ? cred.title.substring(0, 2).toUpperCase()
                          : (cred.title.isNotEmpty
                              ? cred.title.toUpperCase()
                              : '?');

                      return InkWell(
                        onTap: () => onSelectCredential(cred),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(8, 11, 10, 11),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? LockrColors.surfaceElevated
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              // Sleek Left Accent Pill on Active Row
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                width: 3,
                                height: isSelected ? 24 : 0,
                                margin: const EdgeInsets.only(right: 9),
                                decoration: BoxDecoration(
                                  gradient: LockrColors.orangeGradient,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                              ),
                              // Clean Circular Monogram Avatar
                              Container(
                                width: 36,
                                height: 36,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  gradient: isSelected
                                      ? LockrColors.orangeGradient
                                      : null,
                                  color: isSelected
                                      ? null
                                      : LockrColors.surfaceSubtle,
                                  shape: BoxShape.circle,
                                  border: isSelected
                                      ? null
                                      : Border.all(color: LockrColors.border),
                                ),
                                child: Text(
                                  initials,
                                  style: LockrText.mono(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: isSelected
                                        ? LockrColors.warmStoneDark
                                        : LockrColors.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 11),
                              // Title + Username / Category
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            cred.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: isSelected
                                                  ? FontWeight.w700
                                                  : FontWeight.w600,
                                              color: isSelected
                                                  ? LockrColors.pureWhite
                                                  : LockrColors.textPrimary,
                                            ),
                                          ),
                                        ),
                                        if (cred.isFavorite) ...[
                                          const SizedBox(width: 5),
                                          const Icon(
                                            Icons.star_rounded,
                                            size: 13,
                                            color: LockrColors.orangeLight,
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      catName != null
                                          ? '${cred.username} · $catName'
                                          : cred.username,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: LockrColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              // Minimal Strength Dot
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: dotColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 4),
                              // Borderless Minimal Copy Action
                              IconButton(
                                tooltip: justCopied
                                    ? 'Copied password'
                                    : 'Copy password',
                                onPressed: () => onQuickCopy(cred),
                                constraints: const BoxConstraints(
                                  minWidth: 30,
                                  minHeight: 30,
                                ),
                                padding: EdgeInsets.zero,
                                icon: Icon(
                                  justCopied
                                      ? Icons.check_rounded
                                      : Icons.copy_rounded,
                                  size: 15,
                                  color: justCopied
                                      ? LockrColors.statusSafe
                                      : (isSelected
                                          ? LockrColors.textPrimary
                                          : LockrColors.textMuted),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),

          // Grounded Bottom Action Footer
          Divider(
            height: 1,
            color: LockrColors.border.withValues(alpha: 0.8),
          ),
          InkWell(
            onTap: onAddNew,
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: LockrColors.orange.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: const Icon(
                      Icons.add_rounded,
                      size: 15,
                      color: LockrColors.orangeLight,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'Add new login',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: LockrColors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'Ctrl+K',
                    style: LockrText.mono(
                      fontSize: 10,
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

class _AuditSegmentPill extends StatelessWidget {
  const _AuditSegmentPill({
    required this.label,
    required this.count,
    required this.active,
    required this.onTap,
    this.dotColor,
  });

  final String label;
  final int count;
  final bool active;
  final VoidCallback onTap;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
            if (dotColor != null) ...[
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
                fontSize: 12,
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                color: active
                    ? LockrColors.pureWhite
                    : LockrColors.textSecondary,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '$count',
              style: LockrText.mono(
                fontSize: 10.5,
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

class _EmptyDetailState extends StatelessWidget {
  const _EmptyDetailState({
    required this.hasAnyItems,
    required this.onAddNew,
  });

  final bool hasAnyItems;
  final VoidCallback onAddNew;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: LockrColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: LockrColors.border),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: LockrColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: LockrColors.border),
                ),
                child: const Icon(
                  Icons.key_outlined,
                  color: LockrColors.orangeLight,
                  size: 24,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                hasAnyItems ? 'Select an Account' : 'Your Vault is Empty',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: LockrColors.pureWhite,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                hasAnyItems
                    ? 'Choose an entry from the list to inspect credentials, 2FA status, and password history.'
                    : 'Add your first login credential to start tracking password health and your Security Score.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: LockrColors.textSecondary,
                  height: 1.5,
                ),
              ),
              if (!hasAnyItems) ...[
                const SizedBox(height: 18),
                InkWell(
                  onTap: onAddNew,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    decoration: BoxDecoration(
                      gradient: LockrColors.orangeButtonGradient,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.add_rounded,
                          size: 16,
                          color: LockrColors.warmStoneDark,
                        ),
                        SizedBox(width: 6),
                        Text(
                          'Add First Account',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: LockrColors.warmStoneDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
