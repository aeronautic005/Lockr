import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/app_database.dart';
import '../../core/security/clipboard_manager.dart';
import '../../core/security/vault_session_controller.dart';
import '../../core/theme/lockr_theme.dart';
import '../../features/vault/data/vault_repository.dart';
import '../../features/vault/presentation/vault_filter_provider.dart';
import 'quick_search_dialog.dart';

/// Responsive application shell:
/// - Desktop (>= 900px): Collapsible matte-obsidian left rail (248px <-> 70px)
///   with full-pill Ctrl+K search, left-accent nav items, collapsible Vault Tree
///   (Favorites, Archive, Categories | Tags with tailored icons), and bottom
///   Settings & Lock Vault.
/// - Mobile (< 900px): Compact top bar + 5-tab bottom navigation bar.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  bool _showTagsInTree = false;
  bool _sidebarCollapsed = false;
  bool _vaultTreeExpanded = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    ref.read(vaultSessionProvider.notifier).handleLifecycleChange(state);
  }

  static const _navItems = [
    _NavDestination(
      path: '/dashboard',
      label: 'Dashboard',
      icon: Icons.grid_view_outlined,
    ),
    _NavDestination(
      path: '/vault',
      label: 'Vault',
      icon: Icons.key_outlined,
    ),
    _NavDestination(
      path: '/generator',
      label: 'Generator',
      icon: Icons.auto_awesome_outlined,
    ),
    _NavDestination(
      path: '/hub',
      label: 'Security Hub',
      icon: Icons.verified_user_outlined,
    ),
    _NavDestination(
      path: '/logs',
      label: 'Activity Log',
      icon: Icons.show_chart_rounded,
    ),
  ];

  int _selectedIndex(String location) {
    final idx = _navItems.indexWhere((e) => location.startsWith(e.path));
    return idx < 0 ? 0 : idx;
  }

  void _openQuickSearch() {
    showDialog<void>(
      context: context,
      builder: (_) => const QuickSearchDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    final isDesktop = MediaQuery.sizeOf(context).width >= 900;
    final repo = ref.watch(vaultRepositoryProvider);
    final filter = ref.watch(vaultFilterProvider);
    final clipboard = ref.watch(clipboardManagerProvider);

    final contentWithClipboardBanner = Column(
      children: [
        Expanded(child: widget.child),
        if (clipboard.isCountdownActive)
          _ClipboardCountdownBar(
            state: clipboard,
            onClearNow: () =>
                ref.read(clipboardManagerProvider.notifier).clearNow(),
          ),
      ],
    );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true):
            _openQuickSearch,
        const SingleActivator(LogicalKeyboardKey.keyL, control: true): () =>
            ref.read(vaultSessionProvider.notifier).lockVault(),
      },
      child: Focus(
        autofocus: true,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) =>
              ref.read(vaultSessionProvider.notifier).recordUserActivity(),
          child: isDesktop
              ? Scaffold(
                  backgroundColor: LockrColors.canvas,
                  body: Row(
                    children: [
                      _DesktopSidebar(
                        location: location,
                        navItems: _navItems,
                        repo: repo,
                        filter: filter,
                        collapsed: _sidebarCollapsed,
                        vaultTreeExpanded: _vaultTreeExpanded,
                        showTags: _showTagsInTree,
                        onToggleCollapsed: () => setState(
                          () => _sidebarCollapsed = !_sidebarCollapsed,
                        ),
                        onToggleVaultTree: () => setState(
                          () => _vaultTreeExpanded = !_vaultTreeExpanded,
                        ),
                        onOpenQuickSearch: _openQuickSearch,
                        onToggleTags: (v) =>
                            setState(() => _showTagsInTree = v),
                        onSelectVaultAll: () {
                          ref.read(vaultFilterProvider.notifier).resetAll();
                          context.go('/vault');
                        },
                        onSelectViewMode: (mode) {
                          ref
                              .read(vaultFilterProvider.notifier)
                              .selectViewMode(mode);
                          context.go('/vault');
                        },
                        onSelectCategory: (id) {
                          ref
                              .read(vaultFilterProvider.notifier)
                              .selectCategory(id);
                          context.go('/vault');
                        },
                        onSelectTag: (id) {
                          ref
                              .read(vaultFilterProvider.notifier)
                              .selectTag(id);
                          context.go('/vault');
                        },
                        onLock: () =>
                            ref.read(vaultSessionProvider.notifier).lockVault(),
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(child: contentWithClipboardBanner),
                    ],
                  ),
                )
              : Scaffold(
                  backgroundColor: LockrColors.canvas,
                  appBar: AppBar(
                    title: Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            gradient: LockrColors.orangeGradient,
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: const Icon(
                            Icons.shield_outlined,
                            color: LockrColors.warmStoneDark,
                            size: 16,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Text(
                          'Lockr',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: LockrColors.pureWhite,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ],
                    ),
                    actions: [
                      IconButton(
                        tooltip: 'Quick Search',
                        onPressed: _openQuickSearch,
                        icon: const Icon(Icons.search_rounded, size: 20),
                      ),
                      IconButton(
                        tooltip: 'Settings',
                        onPressed: () => context.go('/settings'),
                        icon: const Icon(Icons.settings_outlined, size: 19),
                      ),
                      IconButton(
                        tooltip: 'Lock Vault',
                        onPressed: () =>
                            ref.read(vaultSessionProvider.notifier).lockVault(),
                        icon: const Icon(Icons.lock_outline, size: 19),
                      ),
                    ],
                    bottom: const PreferredSize(
                      preferredSize: Size.fromHeight(1),
                      child: Divider(height: 1),
                    ),
                  ),
                  body: contentWithClipboardBanner,
                  bottomNavigationBar: Container(
                    decoration: const BoxDecoration(
                      border: Border(
                        top: BorderSide(color: LockrColors.border, width: 1),
                      ),
                    ),
                    child: NavigationBar(
                      height: 64,
                      selectedIndex: _selectedIndex(location),
                      onDestinationSelected: (idx) =>
                          context.go(_navItems[idx].path),
                      destinations: _navItems
                          .map(
                            (item) => NavigationDestination(
                              icon: Icon(
                                item.icon,
                                size: 20,
                                color: LockrColors.textSecondary,
                              ),
                              selectedIcon: Icon(
                                item.icon,
                                size: 20,
                                color: LockrColors.orange,
                              ),
                              label: item.label == 'Security Hub'
                                  ? 'Hub'
                                  : item.label == 'Activity Log'
                                      ? 'Logs'
                                      : item.label,
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class _ClipboardCountdownBar extends StatelessWidget {
  const _ClipboardCountdownBar({
    required this.state,
    required this.onClearNow,
  });

  final ClipboardClearState state;
  final VoidCallback onClearNow;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
      decoration: const BoxDecoration(
        color: LockrColors.surface,
        border: Border(
          top: BorderSide(color: LockrColors.borderStrong),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: const BoxDecoration(
              color: LockrColors.orange,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${(state.copiedLabel ?? 'SECRET').toUpperCase()} COPIED · AUTO-CLEARING CLIPBOARD IN ${state.remainingSeconds}S',
              overflow: TextOverflow.ellipsis,
              style: LockrText.mono(
                fontSize: 11,
                color: LockrColors.textPrimary,
                letterSpacing: 0.5,
              ),
            ),
          ),
          const SizedBox(width: 10),
          InkWell(
            onTap: onClearNow,
            borderRadius: BorderRadius.circular(999),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
              decoration: BoxDecoration(
                color: LockrColors.orange.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: LockrColors.orange.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                'Clear Now',
                style: LockrText.mono(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: LockrColors.orangeLight,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.location,
    required this.navItems,
    required this.repo,
    required this.filter,
    required this.collapsed,
    required this.vaultTreeExpanded,
    required this.showTags,
    required this.onToggleCollapsed,
    required this.onToggleVaultTree,
    required this.onOpenQuickSearch,
    required this.onToggleTags,
    required this.onSelectVaultAll,
    required this.onSelectViewMode,
    required this.onSelectCategory,
    required this.onSelectTag,
    required this.onLock,
  });

  final String location;
  final List<_NavDestination> navItems;
  final VaultRepository? repo;
  final VaultFilterState filter;
  final bool collapsed;
  final bool vaultTreeExpanded;
  final bool showTags;
  final VoidCallback onToggleCollapsed;
  final VoidCallback onToggleVaultTree;
  final VoidCallback onOpenQuickSearch;
  final ValueChanged<bool> onToggleTags;
  final VoidCallback onSelectVaultAll;
  final ValueChanged<VaultViewMode> onSelectViewMode;
  final ValueChanged<String?> onSelectCategory;
  final ValueChanged<String?> onSelectTag;
  final VoidCallback onLock;

  IconData _categoryIcon(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('bank') || lower.contains('finan')) {
      return Icons.account_balance_outlined;
    }
    if (lower.contains('email') || lower.contains('mail')) {
      return Icons.mail_outline_rounded;
    }
    if (lower.contains('social')) return Icons.people_outline_rounded;
    if (lower.contains('shop')) return Icons.shopping_bag_outlined;
    if (lower.contains('work') || lower.contains('dev')) {
      return Icons.work_outline_rounded;
    }
    if (lower.contains('personal')) return Icons.person_outline_rounded;
    return Icons.folder_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final onVault = location.startsWith('/vault');
    final onSettings = location.startsWith('/settings');

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      width: collapsed ? 70 : 248,
      color: LockrColors.surfaceSubtle,
      padding: EdgeInsets.symmetric(
        horizontal: collapsed ? 10 : 14,
        vertical: 18,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Brand Header + Collapse Rail Toggle
          if (collapsed)
            Column(
              children: [
                Tooltip(
                  message: 'Expand sidebar',
                  child: InkWell(
                    onTap: onToggleCollapsed,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        gradient: LockrColors.orangeGradient,
                        borderRadius: BorderRadius.circular(9),
                        boxShadow: [
                          BoxShadow(
                            color: LockrColors.orange.withValues(alpha: 0.3),
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.shield_outlined,
                        color: LockrColors.warmStoneDark,
                        size: 18,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Tooltip(
                  message: 'Expand sidebar',
                  child: InkWell(
                    onTap: onToggleCollapsed,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      width: 32,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: LockrColors.surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: LockrColors.border),
                      ),
                      child: const Icon(
                        Icons.keyboard_double_arrow_right_rounded,
                        size: 15,
                        color: LockrColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    gradient: LockrColors.orangeGradient,
                    borderRadius: BorderRadius.circular(9),
                    boxShadow: [
                      BoxShadow(
                        color: LockrColors.orange.withValues(alpha: 0.3),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.shield_outlined,
                    color: LockrColors.warmStoneDark,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'Lockr',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: LockrColors.pureWhite,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(width: 7),
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: LockrColors.statusSafe,
                    shape: BoxShape.circle,
                  ),
                ),
                const Spacer(),
                Tooltip(
                  message: 'Collapse sidebar',
                  child: InkWell(
                    onTap: onToggleCollapsed,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: LockrColors.surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: LockrColors.border),
                      ),
                      child: const Icon(
                        Icons.keyboard_double_arrow_left_rounded,
                        size: 15,
                        color: LockrColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 16),

          // 2. Full-Pill Quick Search Trigger (Ctrl+K)
          if (collapsed)
            Tooltip(
              message: 'Quick Search (Ctrl+K)',
              child: InkWell(
                onTap: onOpenQuickSearch,
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: LockrColors.canvas,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: LockrColors.border),
                  ),
                  child: const Icon(
                    Icons.search_rounded,
                    size: 17,
                    color: LockrColors.textSecondary,
                  ),
                ),
              ),
            )
          else
            InkWell(
              onTap: onOpenQuickSearch,
              borderRadius: BorderRadius.circular(999),
              child: Container(
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: LockrColors.canvas,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: LockrColors.border),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.search_rounded,
                      size: 15,
                      color: LockrColors.textMuted,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Search vault...',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: LockrColors.textMuted,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: LockrColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: LockrColors.border),
                      ),
                      child: Text(
                        'Ctrl+K',
                        style: LockrText.mono(
                          fontSize: 9,
                          color: LockrColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 18),

          // 3. Primary Navigation
          if (!collapsed) ...[
            Padding(
              padding: const EdgeInsets.only(left: 8, bottom: 8),
              child: Text(
                'WORKSPACE',
                style: LockrText.mono(
                  fontSize: 9.5,
                  color: LockrColors.textMuted,
                  letterSpacing: 1.1,
                ),
              ),
            ),
          ],
          ...navItems.map((item) {
            final active = item.path == '/vault'
                ? (onVault &&
                    filter.viewMode == VaultViewMode.all &&
                    filter.selectedCategoryId == null &&
                    filter.selectedTagId == null)
                : location.startsWith(item.path);
            return _SidebarNavTile(
              icon: item.icon,
              label: item.label,
              active: active,
              collapsed: collapsed,
              onTap: item.path == '/vault'
                  ? onSelectVaultAll
                  : () => context.go(item.path),
            );
          }),

          const SizedBox(height: 12),
          Divider(height: 1, color: LockrColors.border.withValues(alpha: 0.7)),
          const SizedBox(height: 10),

          // 4. Collapsible Live Vault Tree (Hidden when mini-rail collapsed)
          Expanded(
            child: (collapsed || repo == null)
                ? const SizedBox.shrink()
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InkWell(
                        onTap: onToggleVaultTree,
                        borderRadius: BorderRadius.circular(7),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          child: Row(
                            children: [
                              Text(
                                'VAULT FILTERS',
                                style: LockrText.mono(
                                  fontSize: 9.5,
                                  color: LockrColors.textMuted,
                                  letterSpacing: 1.1,
                                ),
                              ),
                              const Spacer(),
                              Icon(
                                vaultTreeExpanded
                                    ? Icons.expand_less_rounded
                                    : Icons.expand_more_rounded,
                                size: 16,
                                color: LockrColors.textMuted,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (vaultTreeExpanded) ...[
                        const SizedBox(height: 6),
                        Expanded(
                          child: StreamBuilder<List<Credential>>(
                            stream: repo!.watchAllCredentials(),
                            builder: (context, credSnap) {
                              final allCreds =
                                  credSnap.data ?? const <Credential>[];
                              final activeCreds = allCreds
                                  .where((c) => !c.isArchived)
                                  .toList();
                              final favCount =
                                  activeCreds.where((c) => c.isFavorite).length;
                              final archiveCount =
                                  allCreds.where((c) => c.isArchived).length;

                              final catCounts = <String, int>{};
                              for (final c in activeCreds) {
                                if (c.categoryId != null) {
                                  catCounts[c.categoryId!] =
                                      (catCounts[c.categoryId!] ?? 0) + 1;
                                }
                              }

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _TreeItem(
                                    icon: Icons.star_outline_rounded,
                                    label: 'Favorites',
                                    count: favCount,
                                    active: onVault &&
                                        filter.viewMode ==
                                            VaultViewMode.favorites,
                                    onTap: () => onSelectViewMode(
                                      VaultViewMode.favorites,
                                    ),
                                  ),
                                  _TreeItem(
                                    icon: Icons.archive_outlined,
                                    label: 'Archive',
                                    count: archiveCount,
                                    active: onVault &&
                                        filter.viewMode ==
                                            VaultViewMode.archive,
                                    onTap: () => onSelectViewMode(
                                      VaultViewMode.archive,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  // Full-Pill Categories | Tags Switch
                                  Container(
                                    padding: const EdgeInsets.all(3),
                                    decoration: BoxDecoration(
                                      color: LockrColors.canvas,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: LockrColors.border,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: _SegmentButton(
                                            label: 'Categories',
                                            active: !showTags,
                                            onTap: () => onToggleTags(false),
                                          ),
                                        ),
                                        Expanded(
                                          child: _SegmentButton(
                                            label: 'Tags',
                                            active: showTags,
                                            onTap: () => onToggleTags(true),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Expanded(
                                    child: showTags
                                        ? _TagTreeList(
                                            repo: repo!,
                                            activeCredIds: activeCreds
                                                .map((c) => c.id)
                                                .toSet(),
                                            selectedTagId: onVault
                                                ? filter.selectedTagId
                                                : null,
                                            onSelectTag: onSelectTag,
                                          )
                                        : StreamBuilder<List<Category>>(
                                            stream: repo!.watchCategories(),
                                            builder: (context, catSnap) {
                                              final cats = catSnap.data ??
                                                  const <Category>[];
                                              return ListView(
                                                children: cats
                                                    .map(
                                                      (c) => _TreeItem(
                                                        icon: _categoryIcon(
                                                          c.name,
                                                        ),
                                                        label: c.name,
                                                        count:
                                                            catCounts[c.id] ??
                                                                0,
                                                        active: onVault &&
                                                            filter.selectedCategoryId ==
                                                                c.id,
                                                        onTap: () =>
                                                            onSelectCategory(
                                                          c.id,
                                                        ),
                                                      ),
                                                    )
                                                    .toList(),
                                              );
                                            },
                                          ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
          ),

          Divider(height: 1, color: LockrColors.border.withValues(alpha: 0.7)),
          const SizedBox(height: 10),

          // 5. Bottom-Pinned Settings & Lock Vault (Matching Left-Accent Style)
          _SidebarNavTile(
            icon: Icons.settings_outlined,
            label: 'Settings',
            active: onSettings,
            collapsed: collapsed,
            onTap: () => context.go('/settings'),
          ),
          _SidebarNavTile(
            icon: Icons.lock_outline_rounded,
            label: 'Lock Vault',
            shortcut: 'Ctrl+L',
            active: false,
            collapsed: collapsed,
            onTap: onLock,
          ),
        ],
      ),
    );
  }
}

class _SidebarNavTile extends StatelessWidget {
  const _SidebarNavTile({
    required this.icon,
    required this.label,
    required this.active,
    required this.collapsed,
    required this.onTap,
    this.shortcut,
  });

  final IconData icon;
  final String label;
  final bool active;
  final bool collapsed;
  final VoidCallback onTap;
  final String? shortcut;

  @override
  Widget build(BuildContext context) {
    final child = Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 38,
          padding: EdgeInsets.symmetric(horizontal: collapsed ? 0 : 8),
          alignment: collapsed ? Alignment.center : Alignment.centerLeft,
          decoration: BoxDecoration(
            color: active ? LockrColors.surfaceElevated : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: collapsed
              ? Icon(
                  icon,
                  size: 18,
                  color:
                      active ? LockrColors.orange : LockrColors.textSecondary,
                )
              : Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 3,
                      height: active ? 18 : 0,
                      margin: const EdgeInsets.only(right: 9),
                      decoration: BoxDecoration(
                        gradient: LockrColors.orangeGradient,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    Icon(
                      icon,
                      size: 16.5,
                      color: active
                          ? LockrColors.orangeLight
                          : LockrColors.textSecondary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              active ? FontWeight.w600 : FontWeight.w500,
                          color: active
                              ? LockrColors.pureWhite
                              : LockrColors.textSecondary,
                        ),
                      ),
                    ),
                    if (shortcut != null)
                      Text(
                        shortcut!,
                        style: LockrText.mono(
                          fontSize: 9.5,
                          color: LockrColors.textMuted,
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );

    if (collapsed) {
      return Tooltip(
        message: shortcut != null ? '$label ($shortcut)' : label,
        child: child,
      );
    }
    return child;
  }
}

class _TagTreeList extends StatelessWidget {
  const _TagTreeList({
    required this.repo,
    required this.activeCredIds,
    required this.selectedTagId,
    required this.onSelectTag,
  });

  final VaultRepository repo;
  final Set<String> activeCredIds;
  final String? selectedTagId;
  final ValueChanged<String?> onSelectTag;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Tag>>(
      stream: repo.watchTags(),
      builder: (context, tagSnap) {
        final tags = tagSnap.data ?? const <Tag>[];
        if (tags.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Text(
              'No tags yet',
              style: TextStyle(
                fontSize: 11.5,
                color: LockrColors.textMuted,
              ),
            ),
          );
        }
        return StreamBuilder<Map<String, List<Tag>>>(
          stream: repo.watchCredentialTagsMap(),
          builder: (context, mapSnap) {
            final tagCounts = <String, int>{};
            final map = mapSnap.data ?? const <String, List<Tag>>{};
            for (final entry in map.entries) {
              if (!activeCredIds.contains(entry.key)) continue;
              for (final t in entry.value) {
                tagCounts[t.id] = (tagCounts[t.id] ?? 0) + 1;
              }
            }
            return ListView(
              children: tags
                  .map(
                    (t) => _TreeItem(
                      icon: Icons.tag_rounded,
                      label: t.name,
                      count: tagCounts[t.id] ?? 0,
                      active: selectedTagId == t.id,
                      onTap: () => onSelectTag(t.id),
                    ),
                  )
                  .toList(),
            );
          },
        );
      },
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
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
        padding: const EdgeInsets.symmetric(vertical: 5),
        alignment: Alignment.center,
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
            fontSize: 11,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            color: active ? LockrColors.pureWhite : LockrColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _TreeItem extends StatelessWidget {
  const _TreeItem({
    required this.icon,
    required this.label,
    required this.count,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final int count;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: active ? LockrColors.surfaceElevated : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 14.5,
                color: active
                    ? LockrColors.orangeLight
                    : LockrColors.textMuted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    color: active
                        ? LockrColors.pureWhite
                        : LockrColors.textSecondary,
                  ),
                ),
              ),
              Text(
                '$count',
                style: LockrText.mono(
                  fontSize: 10.5,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: active
                      ? LockrColors.orangeLight
                      : LockrColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavDestination {
  const _NavDestination({
    required this.path,
    required this.label,
    required this.icon,
  });

  final String path;
  final String label;
  final IconData icon;
}
