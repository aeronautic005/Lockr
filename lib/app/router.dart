import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/security/vault_session_controller.dart';
import '../core/theme/lockr_theme.dart';
import '../features/auth/presentation/lock_screen.dart';
import '../features/dashboard/presentation/dashboard_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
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
            builder: (context, state) => const _PhaseStubView(
              title: 'ACCOUNT VAULT',
              phaseLabel: 'PHASE 2',
              description:
                  '3-pane encrypted credential vault with categories, tags, masking, one-tap copy, clipboard auto-clear, and password history.',
            ),
          ),
          GoRoute(
            path: '/generator',
            builder: (context, state) => const _PhaseStubView(
              title: 'PASSWORD GENERATOR',
              phaseLabel: 'PHASE 3',
              description:
                  'Cryptographically secure random password & passphrase generator with offline zxcvbn-style live strength meter.',
            ),
          ),
          GoRoute(
            path: '/hub',
            builder: (context, state) => const _PhaseStubView(
              title: 'SECURITY HUB',
              phaseLabel: 'PHASE 4–5',
              description:
                  'Interactive Security Checklist (13 seeded tasks) and Curated Awareness Tips library (10 seeded guides).',
            ),
          ),
          GoRoute(
            path: '/logs',
            builder: (context, state) => const _PhaseStubView(
              title: 'SECURITY ACTIVITY LOG',
              phaseLabel: 'PHASE 5',
              description:
                  'Filterable audit trail of unlocks, failed attempts, credential changes, and vault exports.',
            ),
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

class _PhaseStubView extends StatelessWidget {
  const _PhaseStubView({
    required this.title,
    required this.phaseLabel,
    required this.description,
  });

  final String title;
  final String phaseLabel;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Container(
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: LockrColors.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: LockrColors.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$phaseLabel · READY FOR IMPLEMENTATION',
                style: LockrText.mono(
                  fontSize: 10,
                  color: LockrColors.slateBlue,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                title,
                style: LockrText.mono(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                description,
                style: const TextStyle(
                  fontSize: 13,
                  color: LockrColors.textSecondary,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
