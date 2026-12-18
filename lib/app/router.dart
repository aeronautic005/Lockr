import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/security/vault_session_controller.dart';
import '../features/activity_log/presentation/activity_log_screen.dart';
import '../features/auth/presentation/lock_screen.dart';
import '../features/checklist/presentation/security_hub_screen.dart';
import '../features/dashboard/presentation/dashboard_screen.dart';
import '../features/generator/presentation/generator_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/vault/presentation/vault_screen.dart';
import 'shell/app_shell.dart';

/// Persistent GoRouter instance driven by [refreshListenable] so session
/// updates and Hot Reloads never tear down the active route tree.
final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = ValueNotifier<int>(0);
  ref.listen<VaultSessionState>(vaultSessionProvider, (prev, next) {
    if (prev?.status != next.status) {
      refreshNotifier.value++;
    }
  });

  final router = GoRouter(
    initialLocation: '/lock',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final sessionState = ref.read(vaultSessionProvider);
      final unlocked = sessionState.status == VaultStatus.unlocked;
      final onLockRoute = state.matchedLocation == '/lock';

      if (!unlocked && !onLockRoute) {
        return '/lock';
      }
      if (unlocked && onLockRoute) {
        return '/dashboard';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/lock',
        builder: (context, state) => const LockScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => AppShell(child: child),
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (context, state) => const DashboardScreen(),
          ),
          GoRoute(
            path: '/vault',
            builder: (context, state) => const VaultScreen(),
          ),
          GoRoute(
            path: '/generator',
            builder: (context, state) => const GeneratorScreen(),
          ),
          GoRoute(
            path: '/hub',
            builder: (context, state) => const SecurityHubScreen(),
          ),
          GoRoute(
            path: '/logs',
            builder: (context, state) => const ActivityLogScreen(),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) => const SettingsScreen(),
          ),
        ],
      ),
    ],
  );

  ref.onDispose(() {
    refreshNotifier.dispose();
    router.dispose();
  });

  return router;
});
