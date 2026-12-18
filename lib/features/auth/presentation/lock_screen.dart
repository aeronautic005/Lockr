import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/security/vault_session_controller.dart';
import '../../../core/theme/lockr_theme.dart';

/// Distraction-free Master Password onboarding & unlock screen.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _obscurePassword = true;
  bool _enableBiometrics = false;
  String? _localValidationError;
  Timer? _cooldownTicker;
  Duration _remainingCooldown = Duration.zero;

  @override
  void initState() {
    super.initState();
    _cooldownTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      final header = ref.read(vaultSessionProvider).header;
      final remaining = header?.remainingCooldown ?? Duration.zero;
      if (remaining != _remainingCooldown && mounted) {
        setState(() => _remainingCooldown = remaining);
      }
    });
  }

  @override
  void dispose() {
    _cooldownTicker?.cancel();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit(VaultSessionState session) async {
    setState(() => _localValidationError = null);
    final password = _passwordController.text;

    if (session.status == VaultStatus.needsSetup) {
      if (password.length < 8) {
        setState(() {
          _localValidationError =
              'Use at least 8 characters (12+ recommended).';
        });
        return;
      }
      if (password != _confirmController.text) {
        setState(() {
          _localValidationError = 'Master passwords do not match.';
        });
        return;
      }
      final ok = await ref.read(vaultSessionProvider.notifier).createVault(
            masterPassword: password,
            enableBiometrics: _enableBiometrics,
          );
      if (ok) {
        _passwordController.clear();
        _confirmController.clear();
      }
    } else {
      if (password.isEmpty) {
        setState(() => _localValidationError = 'Enter your master password.');
        return;
      }
      final ok = await ref
          .read(vaultSessionProvider.notifier)
          .unlockWithPassword(password);
      if (ok) {
        _passwordController.clear();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(vaultSessionProvider);
    final isSetup = session.status == VaultStatus.needsSetup;
    final isLoading = session.status == VaultStatus.loading;
    final cooldown = session.header?.remainingCooldown ?? Duration.zero;
    final isCoolingDown = cooldown > Duration.zero;
    final error = _localValidationError ?? session.errorMessage;

    return Scaffold(
      backgroundColor: LockrColors.canvas,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: LockrColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: LockrColors.border),
              ),
              child: isLoading
                  ? const SizedBox(
                      height: 180,
                      child: Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: LockrColors.pureWhite,
                        ),
                      ),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Emblem & Header
                        Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                gradient: LockrColors.orangeGradient,
                                borderRadius: BorderRadius.circular(10),
                                boxShadow: [
                                  BoxShadow(
                                    color: LockrColors.orange
                                        .withValues(alpha: 0.35),
                                    blurRadius: 14,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.shield_outlined,
                                color: LockrColors.warmStoneDark,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'LOCKR',
                                  style: LockrText.mono(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 2.2,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  isSetup
                                      ? 'INITIALIZE ENCRYPTED VAULT'
                                      : 'PERSONAL SECURITY VAULT',
                                  style: LockrText.mono(
                                    fontSize: 10,
                                    color: LockrColors.textSecondary,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        const Divider(),
                        const SizedBox(height: 22),

                        Text(
                          isSetup
                              ? 'Create your Master Password'
                              : 'Unlock your vault',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: LockrColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          isSetup
                              ? 'Derives your local Argon2id encryption key. Because Lockr is zero-knowledge, this password cannot be reset.'
                              : session.hasUnlockedThisSession
                                  ? 'Vault locked. Enter your Master Password or use biometrics.'
                                  : 'Enter your Master Password to decrypt your local vault.',
                          style: const TextStyle(
                            fontSize: 13,
                            color: LockrColors.textSecondary,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Master Password Field
                        TextField(
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          autofocus: true,
                          enabled: !session.isBusy && !isCoolingDown,
                          style: LockrText.mono(fontSize: 14),
                          onSubmitted: (_) => _submit(session),
                          decoration: InputDecoration(
                            labelText: 'Master Password',
                            prefixIcon: const Icon(
                              Icons.key_outlined,
                              size: 18,
                              color: LockrColors.textSecondary,
                            ),
                            suffixIcon: IconButton(
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                size: 18,
                                color: LockrColors.textSecondary,
                              ),
                            ),
                          ),
                        ),

                        if (isSetup) ...[
                          const SizedBox(height: 14),
                          TextField(
                            controller: _confirmController,
                            obscureText: _obscurePassword,
                            enabled: !session.isBusy,
                            style: LockrText.mono(fontSize: 14),
                            onSubmitted: (_) => _submit(session),
                            decoration: const InputDecoration(
                              labelText: 'Confirm Master Password',
                              prefixIcon: Icon(
                                Icons.check_circle_outline,
                                size: 18,
                                color: LockrColors.textSecondary,
                              ),
                            ),
                          ),
                          if (session.biometricsAvailable) ...[
                            const SizedBox(height: 12),
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              value: _enableBiometrics,
                              onChanged: session.isBusy
                                  ? null
                                  : (v) => setState(() => _enableBiometrics = v),
                              title: const Text(
                                'Enable biometric quick re-unlock',
                                style: TextStyle(fontSize: 13),
                              ),
                              subtitle: const Text(
                                'Master password still required on cold start',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: LockrColors.textSecondary,
                                ),
                              ),
                              activeTrackColor: LockrColors.slateBlue,
                            ),
                          ],
                        ],

                        if (error != null) ...[
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: LockrColors.statusDanger.withValues(
                                alpha: 0.12,
                              ),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: LockrColors.statusDanger.withValues(
                                  alpha: 0.4,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.warning_amber_rounded,
                                  size: 16,
                                  color: LockrColors.statusDanger,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    error,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: LockrColors.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: 20),

                        // Primary CTA
                        FilledButton(
                          onPressed: (session.isBusy || isCoolingDown)
                              ? null
                              : () => _submit(session),
                          child: session.isBusy
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: LockrColors.canvas,
                                  ),
                                )
                              : Text(
                                  isCoolingDown
                                      ? 'COOLDOWN ${cooldown.inSeconds + 1}S'
                                      : (isSetup
                                          ? 'Create Encrypted Vault'
                                          : 'Unlock Vault'),
                                ),
                        ),

                        // Optional Biometric Quick Re-Unlock
                        if (session.canUseBiometricUnlock) ...[
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: session.isBusy
                                ? null
                                : () => ref
                                    .read(vaultSessionProvider.notifier)
                                    .unlockWithBiometrics(),
                            icon: const Icon(Icons.fingerprint, size: 18),
                            label: const Text('Unlock with Biometrics'),
                          ),
                        ],

                        const SizedBox(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.lock_outline,
                              size: 12,
                              color: LockrColors.textMuted,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'ARGON2ID · AES-256-GCM · SQLCIPHER',
                              style: LockrText.mono(
                                fontSize: 10,
                                color: LockrColors.textMuted,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
