import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/app_database.dart';
import '../../core/security/vault_session_controller.dart';
import '../../core/theme/lockr_theme.dart';

/// Responsive application shell:
/// - Desktop (>= 900px): Pitch-black left rail with primary nav + collapsible
///   Categories | Tags tree (Image 1 & 5) + bottom-pinned Settings & Lock.
/// - Mobile (< 900px): Compact top bar + 5-tab bottom navigation bar.
/// Also observes pointer activity and app lifecycle for auto-lock.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  bool _showTagsInTree = false;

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

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    final isDesktop = MediaQuery.sizeOf(context).width >= 900;
    final db = ref.watch(vaultSessionProvider).database;

    return Listener(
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
                    database: db,
                    showTags: _showTagsInTree,
                    onToggleTags: (v) => setState(() => _showTagsInTree = v),
                    onLock: () =>
                        ref.read(vaultSessionProvider.notifier).lockVault(),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: widget.child),
                ],
              ),
            )
          : Scaffold(
              backgroundColor: LockrColors.canvas,
              appBar: AppBar(
                title: Row(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: LockrColors.pureWhite,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(
                        Icons.shield_outlined,
                        color: LockrColors.canvas,
                        size: 15,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'LOCKR',
                      style: LockrText.mono(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.8,
                      ),
                    ),
                  ],
                ),
                actions: [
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
              body: widget.child,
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
                            color: LockrColors.pureWhite,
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
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.location,
    required this.navItems,
    required this.database,
    required this.showTags,
    required this.onToggleTags,
    required this.onLock,
  });

  final String location;
  final List<_NavDestination> navItems;
  final AppDatabase? database;
  final bool showTags;
  final ValueChanged<bool> onToggleTags;
  final VoidCallback onLock;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 244,
      color: LockrColors.surfaceSubtle,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Brand Header
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: LockrColors.pureWhite,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: const Icon(
                  Icons.shield_outlined,
                  color: LockrColors.canvas,
                  size: 17,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'LOCKR',
                style: LockrText.mono(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2.0,
                ),
              ),
              const Spacer(),
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: LockrColors.statusSafe,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Primary Navigation
          Text(
            'WORKSPACE',
            style: LockrText.mono(
              fontSize: 10,
              color: LockrColors.textMuted,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          ...navItems.map((item) {
            final active = location.startsWith(item.path);
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: InkWell(
                onTap: () => context.go(item.path),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: active ? LockrColors.pureWhite : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        item.icon,
                        size: 16,
                        color: active
                            ? LockrColors.canvas
                            : LockrColors.textSecondary,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        item.label,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              active ? FontWeight.w600 : FontWeight.w500,
                          color: active
                              ? LockrColors.canvas
                              : LockrColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),

          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 14),

          // Image 5-inspired Categories | Tags segmented filter tree
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: LockrColors.canvas,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: LockrColors.border),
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
          const SizedBox(height: 10),

          Expanded(
            child: database == null
                ? const SizedBox.shrink()
                : showTags
                    ? StreamBuilder<List<Tag>>(
                        stream: database!.watchTags(),
                        builder: (context, snap) {
                          final tags = snap.data ?? const <Tag>[];
                          if (tags.isEmpty) {
                            return Padding(
                              padding: const EdgeInsets.all(8),
                              child: Text(
                                'No tags yet',
                                style: LockrText.mono(
                                  fontSize: 11,
                                  color: LockrColors.textMuted,
                                ),
                              ),
                            );
                          }
                          return ListView(
                            children: tags
                                .map(
                                  (t) => _TreeItem(
                                    icon: Icons.tag_outlined,
                                    label: t.name,
                                    onTap: () => context.go('/vault'),
                                  ),
                                )
                                .toList(),
                          );
                        },
                      )
                    : StreamBuilder<List<Category>>(
                        stream: database!.watchCategories(),
                        builder: (context, snap) {
                          final cats = snap.data ?? const <Category>[];
                          return ListView(
                            children: cats
                                .map(
                                  (c) => _TreeItem(
                                    icon: Icons.folder_outlined,
                                    label: c.name,
                                    onTap: () => context.go('/vault'),
                                  ),
                                )
                                .toList(),
                          );
                        },
                      ),
          ),

          const Divider(),
          const SizedBox(height: 10),

          // Bottom-pinned Settings & Lock
          InkWell(
            onTap: () => context.go('/settings'),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: location.startsWith('/settings')
                    ? LockrColors.surfaceElevated
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.settings_outlined,
                    size: 16,
                    color: LockrColors.textSecondary,
                  ),
                  SizedBox(width: 10),
                  Text(
                    'Settings',
                    style: TextStyle(
                      fontSize: 13,
                      color: LockrColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          InkWell(
            onTap: onLock,
            borderRadius: BorderRadius.circular(8),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                children: [
                  Icon(
                    Icons.lock_outline,
                    size: 16,
                    color: LockrColors.textSecondary,
                  ),
                  SizedBox(width: 10),
                  Text(
                    'Lock Vault',
                    style: TextStyle(
                      fontSize: 13,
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
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? LockrColors.surfaceElevated : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            color:
                active ? LockrColors.textPrimary : LockrColors.textSecondary,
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
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          children: [
            Icon(icon, size: 14, color: LockrColors.textMuted),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: LockrColors.textSecondary,
                ),
              ),
            ),
          ],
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
