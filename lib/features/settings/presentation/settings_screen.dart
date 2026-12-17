import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/security/vault_session_controller.dart';
import '../../../core/theme/lockr_theme.dart';

/// Phase 1 Security & Vault Settings screen.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(vaultSessionProvider);
    final header = session.header;
    final notifier = ref.read(vaultSessionProvider.notifier);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'SECURITY & VAULT SETTINGS',
              style: LockrText.mono(
                fontSize: 11,
                color: LockrColors.textSecondary,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 16),

            // Auto-Lock & Clipboard Timers
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: LockrColors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: LockrColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Vault Protection',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Auto-Lock Timeout',
                              style: TextStyle(fontSize: 14),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Lock vault automatically after inactivity',
                              style: TextStyle(
                                fontSize: 12,
                                color: LockrColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      DropdownButton<int>(
                        value: header?.autoLockMinutes ?? 5,
                        dropdownColor: LockrColors.surfaceElevated,
                        underline: const SizedBox.shrink(),
                        style: LockrText.mono(fontSize: 13),
                        items: const [
                          DropdownMenuItem(value: 0, child: Text('On Minimize')),
                          DropdownMenuItem(value: 1, child: Text('1 min')),
                          DropdownMenuItem(value: 5, child: Text('5 min')),
                          DropdownMenuItem(value: 15, child: Text('15 min')),
                          DropdownMenuItem(value: 30, child: Text('30 min')),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            notifier.updateSecuritySettings(autoLockMinutes: v);
                          }
                        },
                      ),
                    ],
                  ),
                  const Divider(height: 28),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Clipboard Auto-Clear',
                              style: TextStyle(fontSize: 14),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Clear copied passwords from the system clipboard',
                              style: TextStyle(
                                fontSize: 12,
                                color: LockrColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      DropdownButton<int>(
                        value: header?.clipboardClearSeconds ?? 30,
                        dropdownColor: LockrColors.surfaceElevated,
                        underline: const SizedBox.shrink(),
                        style: LockrText.mono(fontSize: 13),
                        items: const [
                          DropdownMenuItem(value: 15, child: Text('15 sec')),
                          DropdownMenuItem(value: 30, child: Text('30 sec')),
                          DropdownMenuItem(value: 60, child: Text('60 sec')),
                          DropdownMenuItem(value: 0, child: Text('Off')),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            notifier.updateSecuritySettings(
                              clipboardClearSeconds: v,
                            );
                          }
                        },
                      ),
                    ],
                  ),
                  if (session.biometricsAvailable) ...[
                    const Divider(height: 28),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      value: header?.biometricsEnabled ?? false,
                      activeTrackColor: LockrColors.slateBlue,
                      title: const Text(
                        'Biometric Quick Re-Unlock',
                        style: TextStyle(fontSize: 14),
                      ),
                      subtitle: const Text(
                        'Allow biometrics after initial Master Password unlock',
                        style: TextStyle(
                          fontSize: 12,
                          color: LockrColors.textSecondary,
                        ),
                      ),
                      onChanged: (v) =>
                          notifier.updateSecuritySettings(biometricsEnabled: v),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Session Actions
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: LockrColors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: LockrColors.border),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Lock Vault Immediately',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Closes SQLCipher DB and wipes all decryption keys from memory',
                        style: TextStyle(
                          fontSize: 12,
                          color: LockrColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  OutlinedButton.icon(
                    onPressed: () => notifier.lockVault(),
                    icon: const Icon(Icons.lock_outline, size: 16),
                    label: const Text('Lock Now'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
