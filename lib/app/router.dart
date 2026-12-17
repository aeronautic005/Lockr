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

final appRouterProvider = Provider<GoRouter>((ref) {
  final sessionState = ref.watch(vaultSessionProvider);

  return GoRouter(
    initialLocation: '/lock',
    redirect: (context, state) {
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
});
