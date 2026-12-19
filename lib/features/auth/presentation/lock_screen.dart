import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/security/vault_session_controller.dart';
import '../../../core/theme/lockr_theme.dart';
import '../../../core/widgets/lockr_logo.dart';
import '../../audit/domain/password_strength_engine.dart';

/// Distraction-free Master Password onboarding & unlock screen featuring the
/// official Lockr Brand Identity mark, ambient sunset obsidian backdrop, and
/// crisp top-aligned zero-knowledge authentication form.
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

  InputDecoration _fieldDecoration({
    required String hint,
    required IconData prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        fontSize: 13,
        color: LockrColors.textMuted,
      ),
      filled: true,
      fillColor: LockrColors.surfaceSubtle,
      prefixIcon: Icon(prefixIcon, size: 17, color: LockrColors.textSecondary),
      suffixIcon: suffixIcon,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: LockrColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: LockrColors.orange, width: 1.2),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: BorderSide(
          color: LockrColors.border.withValues(alpha: 0.5),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(vaultSessionProvider);
    final isSetup = session.status == VaultStatus.needsSetup;
    final isLoading = session.status == VaultStatus.loading;
    final cooldown = session.header?.remainingCooldown ?? Duration.zero;
    final isCoolingDown = cooldown > Duration.zero;
    final error = _localValidationError ?? session.errorMessage;

    final setupStrength = isSetup && _passwordController.text.isNotEmpty
        ? PasswordStrengthEngine.evaluate(_passwordController.text)
        : null;
    final setupStrengthColor = setupStrength == null
        ? LockrColors.textMuted
        : setupStrength.score >= 75
            ? LockrColors.statusSafe
            : setupStrength.score >= 50
                ? LockrColors.orangeLight
                : LockrColors.statusDanger;

    return Scaffold(
      backgroundColor: LockrColors.canvas,
      body: Stack(
        children: [
          // Ambient Warm Sunset Obsidian Backdrop Glow
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.0, -0.55),
                    radius: 1.05,
                    colors: [
                      LockrBrand.signalOrange.withValues(alpha: 0.14),
                      LockrColors.orangeDeep.withValues(alpha: 0.05),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.42, 1.0],
                  ),
                ),
              ),
            ),
          ),

          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 1. Official Stacked Lockr Brand Lockup
                    const LockrLogoMark(
                      size: 66,
                      showAppIconBox: true,
                      showGlow: true,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Lockr',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        color: LockrBrand.crispOffWhite,
                        letterSpacing: -0.5,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'PERSONAL DIGITAL SECURITY',
                      style: LockrText.mono(
                        fontSize: 10,
                        color: LockrColors.textSecondary,
                        letterSpacing: 1.8,
                      ),
                    ),
                    const SizedBox(height: 28),

                    // 2. Matte-Obsidian Authentication Card
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        decoration: BoxDecoration(
                          color: LockrColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: LockrColors.borderStrong),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.5),
                              blurRadius: 32,
                              offset: const Offset(0, 14),
                            ),
                          ],
                        ),
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: RadialGradient(
                                      center: const Alignment(0.95, -0.95),
                                      radius: 1.2,
                                      colors: [
                                        LockrColors.orange
                                            .withValues(alpha: 0.12),
                                        Colors.transparent,
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(26),
                              child: isLoading
                                  ? const SizedBox(
                                      height: 160,
                                      child: Center(
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: LockrColors.orangeLight,
                                        ),
                                      ),
                                    )
                                  : Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Text(
                                          isSetup
                                              ? 'Create your Master Password'
                                              : 'Unlock your vault',
                                          style: const TextStyle(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w700,
                                            color: LockrColors.pureWhite,
                                            letterSpacing: -0.2,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          isSetup
                                              ? 'Derives your local Argon2id encryption key. Because Lockr is zero-knowledge, this password cannot be reset.'
                                              : session.hasUnlockedThisSession
                                                  ? 'Vault locked. Enter your Master Password or use biometrics.'
                                                  : 'Enter your Master Password to decrypt your local vault.',
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            color: LockrColors.textSecondary,
                                            height: 1.45,
                                          ),
                                        ),
                                        const SizedBox(height: 20),

                                        // Master Password Field
                                        const Text(
                                          'Master Password',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                            color: LockrColors.textSecondary,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        TextField(
                                          controller: _passwordController,
                                          obscureText: _obscurePassword,
                                          autofocus: true,
                                          enabled:
                                              !session.isBusy && !isCoolingDown,
                                          style: LockrText.mono(
                                            fontSize: 14,
                                            color: LockrColors.pureWhite,
                                          ),
                                          onChanged: isSetup
                                              ? (_) => setState(() {})
                                              : null,
                                          onSubmitted: (_) => _submit(session),
                                          decoration: _fieldDecoration(
                                            hint: isSetup
                                                ? 'Create a strong master passphrase'
                                                : 'Enter master password',
                                            prefixIcon: Icons.key_outlined,
                                            suffixIcon: IconButton(
                                              tooltip: _obscurePassword
                                                  ? 'Show password'
                                                  : 'Hide password',
                                              onPressed: () => setState(
                                                () => _obscurePassword =
                                                    !_obscurePassword,
                                              ),
                                              icon: Icon(
                                                _obscurePassword
                                                    ? Icons.visibility_outlined
                                                    : Icons
                                                        .visibility_off_outlined,
                                                size: 17,
                                                color:
                                                    LockrColors.textSecondary,
                                              ),
                                            ),
                                          ),
                                        ),

                                        // Live Strength Meter during initial setup
                                        if (setupStrength != null) ...[
                                          const SizedBox(height: 8),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: ClipRRect(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                          999),
                                                  child:
                                                      LinearProgressIndicator(
                                                    value:
                                                        (setupStrength.score /
                                                                100.0)
                                                            .clamp(0.05, 1.0),
                                                    minHeight: 4,
                                                    backgroundColor:
                                                        LockrColors.border,
                                                    color: setupStrengthColor,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Text(
                                                '${setupStrength.tierLabel} · ${setupStrength.score}/100',
                                                style: LockrText.mono(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w600,
                                                  color: setupStrengthColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],

                                        if (isSetup) ...[
                                          const SizedBox(height: 14),
                                          const Text(
                                            'Confirm Master Password',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                              color: LockrColors.textSecondary,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          TextField(
                                            controller: _confirmController,
                                            obscureText: _obscurePassword,
                                            enabled: !session.isBusy,
                                            style: LockrText.mono(
                                              fontSize: 14,
                                              color: LockrColors.pureWhite,
                                            ),
                                            onSubmitted: (_) =>
                                                _submit(session),
                                            decoration: _fieldDecoration(
                                              hint: 'Re-enter master password',
                                              prefixIcon:
                                                  Icons.check_circle_outline,
                                            ),
                                          ),
                                          if (session.biometricsAvailable) ...[
                                            const SizedBox(height: 14),
                                            Container(
                                              padding:
                                                  const EdgeInsets.fromLTRB(
                                                12,
                                                6,
                                                8,
                                                6,
                                              ),
                                              decoration: BoxDecoration(
                                                color: LockrColors.surfaceSubtle,
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                border: Border.all(
                                                  color: LockrColors.border,
                                                ),
                                              ),
                                              child: Row(
                                                children: [
                                                  const Icon(
                                                    Icons.fingerprint_rounded,
                                                    size: 18,
                                                    color: LockrColors
                                                        .orangeLight,
                                                  ),
                                                  const SizedBox(width: 10),
                                                  const Expanded(
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Text(
                                                          'Biometric quick re-unlock',
                                                          style: TextStyle(
                                                            fontSize: 12.5,
                                                            fontWeight:
                                                                FontWeight.w500,
                                                            color: LockrColors
                                                                .pureWhite,
                                                          ),
                                                        ),
                                                        Text(
                                                          'Password still required on cold start',
                                                          style: TextStyle(
                                                            fontSize: 11,
                                                            color: LockrColors
                                                                .textSecondary,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  Switch.adaptive(
                                                    value: _enableBiometrics,
                                                    activeTrackColor:
                                                        LockrColors.orange,
                                                    onChanged: session.isBusy
                                                        ? null
                                                        : (v) => setState(() =>
                                                            _enableBiometrics =
                                                                v),
                                                  ),
                                                ],
                                              ),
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
                                              color: LockrColors.statusDanger
                                                  .withValues(alpha: 0.12),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              border: Border.all(
                                                color: LockrColors.statusDanger
                                                    .withValues(alpha: 0.38),
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                const Icon(
                                                  Icons.warning_amber_rounded,
                                                  size: 16,
                                                  color:
                                                      LockrColors.statusDanger,
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Text(
                                                    error,
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      color: LockrColors
                                                          .pureWhite,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],

                                        const SizedBox(height: 20),

                                        // Radiant Sunset-Orange Primary CTA
                                        InkWell(
                                          onTap: (session.isBusy ||
                                                  isCoolingDown)
                                              ? null
                                              : () => _submit(session),
                                          borderRadius:
                                              BorderRadius.circular(11),
                                          child: Opacity(
                                            opacity: (session.isBusy ||
                                                    isCoolingDown)
                                                ? 0.65
                                                : 1.0,
                                            child: Container(
                                              height: 44,
                                              alignment: Alignment.center,
                                              decoration: BoxDecoration(
                                                gradient: LockrColors
                                                    .orangeButtonGradient,
                                                borderRadius:
                                                    BorderRadius.circular(11),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: LockrColors.orange
                                                        .withValues(
                                                            alpha: 0.28),
                                                    blurRadius: 14,
                                                    offset: const Offset(0, 3),
                                                  ),
                                                ],
                                              ),
                                              child: session.isBusy
                                                  ? const SizedBox(
                                                      width: 18,
                                                      height: 18,
                                                      child:
                                                          CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                        color: LockrColors
                                                            .warmStoneDark,
                                                      ),
                                                    )
                                                  : Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Icon(
                                                          isCoolingDown
                                                              ? Icons
                                                                  .timer_outlined
                                                              : (isSetup
                                                                  ? Icons
                                                                      .shield_outlined
                                                                  : Icons
                                                                      .lock_open_rounded),
                                                          size: 16,
                                                          color: LockrColors
                                                              .warmStoneDark,
                                                        ),
                                                        const SizedBox(
                                                            width: 8),
                                                        Text(
                                                          isCoolingDown
                                                              ? 'Cooldown ${cooldown.inSeconds + 1}s'
                                                              : (isSetup
                                                                  ? 'Create Encrypted Vault'
                                                                  : 'Unlock Vault'),
                                                          style:
                                                              const TextStyle(
                                                            fontSize: 13.5,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: LockrColors
                                                                .warmStoneDark,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                            ),
                                          ),
                                        ),

                                        // Optional Biometric Quick Re-Unlock
                                        if (session.canUseBiometricUnlock) ...[
                                          const SizedBox(height: 10),
                                          InkWell(
                                            onTap: session.isBusy
                                                ? null
                                                : () => ref
                                                    .read(vaultSessionProvider
                                                        .notifier)
                                                    .unlockWithBiometrics(),
                                            borderRadius:
                                                BorderRadius.circular(11),
                                            child: Container(
                                              height: 42,
                                              alignment: Alignment.center,
                                              decoration: BoxDecoration(
                                                color:
                                                    LockrColors.surfaceSubtle,
                                                borderRadius:
                                                    BorderRadius.circular(11),
                                                border: Border.all(
                                                  color: LockrColors.border,
                                                ),
                                              ),
                                              child: const Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.fingerprint_rounded,
                                                    size: 17,
                                                    color: LockrColors
                                                        .orangeLight,
                                                  ),
                                                  SizedBox(width: 8),
                                                  Text(
                                                    'Unlock with Biometrics',
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      color:
                                                          LockrColors.pureWhite,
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
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    // 3. Minimal Zero-Knowledge Security Strip
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: LockrColors.statusSafe,
                            shape: BoxShape.circle,
                          ),
                        ),
                        Text(
                          'ARGON2ID · AES-256-GCM · OFFLINE',
                          textAlign: TextAlign.center,
                          style: LockrText.mono(
                            fontSize: 9.5,
                            color: LockrColors.textMuted,
                            letterSpacing: 0.9,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
