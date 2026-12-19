import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/security/clipboard_manager.dart';
import '../../../core/security/vault_session_controller.dart';
import '../../../core/theme/lockr_theme.dart';
import '../../audit/domain/password_strength_engine.dart';
import '../domain/password_generator.dart';

/// Full-page Password Generator screen in Lockr's Black & Sunset Orange Finovo
/// style (also embeddable as a sleek modal when picking a password from Add/Edit Account).
class GeneratorScreen extends ConsumerStatefulWidget {
  const GeneratorScreen({
    super.key,
    this.isModal = false,
  });

  final bool isModal;

  @override
  ConsumerState<GeneratorScreen> createState() => _GeneratorScreenState();
}

class _GeneratorScreenState extends ConsumerState<GeneratorScreen> {
  GeneratorMode _mode = GeneratorMode.random;
  RandomPasswordOptions _randomOpts = const RandomPasswordOptions();
  PassphraseOptions _phraseOpts = const PassphraseOptions();
  late String _currentPassword;
  final List<String> _recentHistory = [];
  String? _copiedValue;
  Timer? _copiedTimer;

  @override
  void initState() {
    super.initState();
    _currentPassword = PasswordGenerator.generateRandom(_randomOpts);
  }

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  void _pushHistory(String previous) {
    if (previous.isEmpty) return;
    _recentHistory.remove(previous);
    _recentHistory.insert(0, previous);
    if (_recentHistory.length > 6) {
      _recentHistory.removeLast();
    }
  }

  void _regenerate() {
    final previous = _currentPassword;
    final next = _mode == GeneratorMode.random
        ? PasswordGenerator.generateRandom(_randomOpts)
        : PasswordGenerator.generatePassphrase(_phraseOpts);
    setState(() {
      _pushHistory(previous);
      _currentPassword = next;
    });
  }

  void _applyPreset({
    required GeneratorMode mode,
    RandomPasswordOptions? randomOpts,
    PassphraseOptions? phraseOpts,
  }) {
    final previous = _currentPassword;
    setState(() {
      _pushHistory(previous);
      _mode = mode;
      if (randomOpts != null) _randomOpts = randomOpts;
      if (phraseOpts != null) _phraseOpts = phraseOpts;
      _currentPassword = _mode == GeneratorMode.random
          ? PasswordGenerator.generateRandom(_randomOpts)
          : PasswordGenerator.generatePassphrase(_phraseOpts);
    });
  }

  Future<void> _copy(
    String value, {
    String label = 'Generated Password',
  }) async {
    final clearSec =
        ref.read(vaultSessionProvider).header?.clipboardClearSeconds ?? 30;
    await ref.read(clipboardManagerProvider.notifier).copySensitive(
          value,
          label: label,
          clearAfterSeconds: clearSec,
        );
    _copiedTimer?.cancel();
    if (mounted) {
      setState(() => _copiedValue = value);
      _copiedTimer = Timer(const Duration(milliseconds: 1600), () {
        if (mounted) setState(() => _copiedValue = null);
      });
    }
  }

  void _updateRandom(RandomPasswordOptions next) {
    if (!next.includeLowercase &&
        !next.includeUppercase &&
        !next.includeNumbers &&
        !next.includeSymbols) {
      return;
    }
    setState(() {
      _randomOpts = next;
      _currentPassword = PasswordGenerator.generateRandom(_randomOpts);
    });
  }

  BoxDecoration _cardDecoration() => BoxDecoration(
        color: LockrColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: LockrColors.border),
      );

  @override
  Widget build(BuildContext context) {
    final strength = PasswordStrengthEngine.evaluate(_currentPassword);
    final strengthColor = switch (strength.tier) {
      StrengthTier.veryStrong => LockrColors.statusSafe,
      StrengthTier.strong => LockrColors.statusSafe,
      StrengthTier.fair => LockrColors.orangeLight,
      StrengthTier.weak => LockrColors.statusDanger,
    };
    final justCopiedCurrent = _copiedValue == _currentPassword;

    final modeSwitcher = Container(
      height: 40,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: LockrColors.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: LockrColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ModePillTab(
            label: 'Random Password',
            active: _mode == GeneratorMode.random,
            onTap: () {
              if (_mode == GeneratorMode.random) return;
              setState(() {
                _mode = GeneratorMode.random;
                _currentPassword =
                    PasswordGenerator.generateRandom(_randomOpts);
              });
            },
          ),
          _ModePillTab(
            label: 'Passphrase',
            active: _mode == GeneratorMode.passphrase,
            onTap: () {
              if (_mode == GeneratorMode.passphrase) return;
              setState(() {
                _mode = GeneratorMode.passphrase;
                _currentPassword =
                    PasswordGenerator.generatePassphrase(_phraseOpts);
              });
            },
          ),
        ],
      ),
    );

    final heroStageCard = ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: _cardDecoration(),
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0.95, -0.9),
                      radius: 1.35,
                      colors: [
                        LockrColors.orange.withValues(alpha: 0.2),
                        LockrColors.orangeDeep.withValues(alpha: 0.06),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.44, 1.0],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(widget.isModal ? 18 : 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top Status & Entropy Strip
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _StatusDotPill(
                        label: '${strength.tierLabel} · ${strength.score}/100',
                        color: strengthColor,
                      ),
                      Wrap(
                        spacing: 16,
                        runSpacing: 6,
                        children: [
                          _MetricChip(
                            icon: Icons.bolt_rounded,
                            text: '${strength.entropyBits} bits',
                          ),
                          _MetricChip(
                            icon: Icons.shield_outlined,
                            text: strength.crackTimeLabel,
                          ),
                          _MetricChip(
                            icon: Icons.straighten_rounded,
                            text: '${_currentPassword.length} chars',
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Clean Borderless Password Readout + Right-Aligned Primary Actions
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: SelectableText.rich(
                          _buildColoredPasswordSpan(
                            _currentPassword,
                            fontSize: widget.isModal ? 20 : 28,
                          ),
                          textAlign: TextAlign.left,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (widget.isModal)
                            _PrimaryGradientPill(
                              icon: Icons.check_rounded,
                              label: 'Use Password',
                              onTap: () =>
                                  Navigator.of(context).pop(_currentPassword),
                            )
                          else
                            _PrimaryGradientPill(
                              icon: justCopiedCurrent
                                  ? Icons.check_rounded
                                  : Icons.copy_rounded,
                              label: justCopiedCurrent ? 'Copied' : 'Copy',
                              onTap: () => _copy(_currentPassword),
                            ),
                          _GlassActionPill(
                            icon: Icons.refresh_rounded,
                            label: 'Regenerate',
                            onTap: _regenerate,
                          ),
                          if (widget.isModal)
                            _GlassActionPill(
                              icon: justCopiedCurrent
                                  ? Icons.check_rounded
                                  : Icons.copy_rounded,
                              label: justCopiedCurrent ? 'Copied' : 'Copy',
                              onTap: () => _copy(_currentPassword),
                            ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Sleek Full-Width Strength Hairline
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: (strength.score / 100.0).clamp(0.05, 1.0),
                      minHeight: 4,
                      backgroundColor:
                          LockrColors.border.withValues(alpha: 0.7),
                      color: strengthColor,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Compact Presets Footer Strip
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'PRESETS',
                        style: LockrText.mono(
                          fontSize: 10,
                          color: LockrColors.textMuted,
                          letterSpacing: 1.0,
                        ),
                      ),
                      _PresetPill(
                        label: 'Standard 20',
                        active: _mode == GeneratorMode.random &&
                            _randomOpts.length == 20 &&
                            !_randomOpts.excludeAmbiguous,
                        onTap: () => _applyPreset(
                          mode: GeneratorMode.random,
                          randomOpts: const RandomPasswordOptions(length: 20),
                        ),
                      ),
                      _PresetPill(
                        label: 'Ultra 32',
                        active: _mode == GeneratorMode.random &&
                            _randomOpts.length == 32,
                        onTap: () => _applyPreset(
                          mode: GeneratorMode.random,
                          randomOpts: const RandomPasswordOptions(length: 32),
                        ),
                      ),
                      _PresetPill(
                        label: 'Clean 16',
                        active: _mode == GeneratorMode.random &&
                            _randomOpts.length == 16 &&
                            _randomOpts.excludeAmbiguous,
                        onTap: () => _applyPreset(
                          mode: GeneratorMode.random,
                          randomOpts: const RandomPasswordOptions(
                            length: 16,
                            excludeAmbiguous: true,
                          ),
                        ),
                      ),
                      _PresetPill(
                        label: '5-Word Phrase',
                        active: _mode == GeneratorMode.passphrase &&
                            _phraseOpts.wordCount == 5,
                        onTap: () => _applyPreset(
                          mode: GeneratorMode.passphrase,
                          phraseOpts: const PassphraseOptions(wordCount: 5),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    final rulesCard = Container(
      padding: EdgeInsets.all(widget.isModal ? 18 : 22),
      decoration: _cardDecoration(),
      child: _mode == GeneratorMode.random
          ? _buildRandomControls()
          : _buildPassphraseControls(),
    );

    final historyCard = _buildSessionHistoryCard();

    if (widget.isModal) {
      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640, maxHeight: 740),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Container(
              decoration: BoxDecoration(
                color: LockrColors.canvas,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: LockrColors.borderStrong),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Password Generator',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: LockrColors.pureWhite,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Cryptographically secure CSPRNG',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: LockrColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        modeSwitcher,
                        const SizedBox(width: 10),
                        InkWell(
                          onTap: () => Navigator.of(context).pop(),
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            width: 32,
                            height: 32,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: LockrColors.surfaceElevated,
                              shape: BoxShape.circle,
                              border: Border.all(color: LockrColors.border),
                            ),
                            child: const Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: LockrColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    heroStageCard,
                    const SizedBox(height: 14),
                    rulesCard,
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 920;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            isDesktop ? 28 : 16,
            22,
            isDesktop ? 28 : 16,
            28,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Unified Single-Row Top Header (Matches Dashboard & Vault)
              Wrap(
                spacing: 14,
                runSpacing: 12,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Password Generator',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: LockrColors.pureWhite,
                          letterSpacing: -0.4,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Cryptographically secure CSPRNG · generated locally offline',
                        style: TextStyle(
                          fontSize: 12,
                          color: LockrColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  modeSwitcher,
                ],
              ),
              const SizedBox(height: 18),

              // 2. Hero Password Readout Stage
              heroStageCard,
              const SizedBox(height: 16),

              // 3. Bento 2-Column Workspace (Rules Card + Session History Card)
              if (isDesktop)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 7, child: rulesCard),
                      const SizedBox(width: 16),
                      Expanded(flex: 5, child: historyCard),
                    ],
                  ),
                )
              else ...[
                rulesCard,
                const SizedBox(height: 16),
                historyCard,
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildRandomControls() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Password Rules',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: LockrColors.pureWhite,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Tune length and character sets',
                    style: TextStyle(
                      fontSize: 12,
                      color: LockrColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: LockrColors.orange.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: LockrColors.orange.withValues(alpha: 0.3),
                ),
              ),
              child: Text(
                '${_randomOpts.length} CHARS',
                style: LockrText.mono(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: LockrColors.orangeLight,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Silky-Smooth Length Slider (flush-aligned with 8 and 64 labels)
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: LockrColors.orange,
            inactiveTrackColor: LockrColors.border,
            thumbColor: LockrColors.pureWhite,
            overlayColor: LockrColors.orange.withValues(alpha: 0.14),
            trackHeight: 4,
            tickMarkShape: SliderTickMarkShape.noTickMark,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
          ),
          child: Slider(
            padding: const EdgeInsets.symmetric(vertical: 8),
            value: _randomOpts.length.toDouble(),
            min: 8,
            max: 64,
            divisions: 56,
            onChanged: (v) {
              setState(() {
                _randomOpts = _randomOpts.copyWith(length: v.round());
                _currentPassword =
                    PasswordGenerator.generateRandom(_randomOpts);
              });
            },
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '8',
              style: LockrText.mono(fontSize: 10, color: LockrColors.textMuted),
            ),
            Text(
              'Recommended 16+',
              style: LockrText.mono(
                fontSize: 10,
                color: LockrColors.textSecondary,
              ),
            ),
            Text(
              '64',
              style: LockrText.mono(fontSize: 10, color: LockrColors.textMuted),
            ),
          ],
        ),
        const SizedBox(height: 18),

        // 2x2 Interactive Character Set Grid
        Row(
          children: [
            Expanded(
              child: _OptionToggleCard(
                title: 'Uppercase',
                sample: 'A–Z',
                value: _randomOpts.includeUppercase,
                onChanged: (v) =>
                    _updateRandom(_randomOpts.copyWith(includeUppercase: v)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _OptionToggleCard(
                title: 'Lowercase',
                sample: 'a–z',
                value: _randomOpts.includeLowercase,
                onChanged: (v) =>
                    _updateRandom(_randomOpts.copyWith(includeLowercase: v)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _OptionToggleCard(
                title: 'Numbers',
                sample: '0–9',
                value: _randomOpts.includeNumbers,
                onChanged: (v) =>
                    _updateRandom(_randomOpts.copyWith(includeNumbers: v)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _OptionToggleCard(
                title: 'Symbols',
                sample: '!@#\$%',
                value: _randomOpts.includeSymbols,
                onChanged: (v) =>
                    _updateRandom(_randomOpts.copyWith(includeSymbols: v)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Divider(height: 1, color: LockrColors.border.withValues(alpha: 0.6)),
        const SizedBox(height: 10),

        // Exclude Ambiguous Row
        Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Exclude Ambiguous Characters',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: LockrColors.pureWhite,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Omits look-alike characters (0, O, l, 1, I)',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: LockrColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Switch.adaptive(
              value: _randomOpts.excludeAmbiguous,
              activeTrackColor: LockrColors.orange,
              onChanged: (v) =>
                  _updateRandom(_randomOpts.copyWith(excludeAmbiguous: v)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPassphraseControls() {
    const separators = [
      (val: '-', label: '-'),
      (val: '_', label: '_'),
      (val: '.', label: '.'),
      (val: ' ', label: 'Space'),
    ];
    final sampleWord = _phraseOpts.capitalizeWords ? 'Word' : 'word';
    final sep = _phraseOpts.separator;
    final samplePattern = [
      sampleWord,
      sampleWord,
      sampleWord,
      if (_phraseOpts.appendNumber) '42',
    ].join(sep);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Passphrase Rules',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: LockrColors.pureWhite,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Diceware words for memorable high entropy',
                        style: TextStyle(
                          fontSize: 12,
                          color: LockrColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: LockrColors.orange.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: LockrColors.orange.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    '${_phraseOpts.wordCount} WORDS',
                    style: LockrText.mono(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: LockrColors.orangeLight,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Silky-Smooth Word Count Slider + Flush Scale Labels
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: LockrColors.orange,
                inactiveTrackColor: LockrColors.border,
                thumbColor: LockrColors.pureWhite,
                overlayColor: LockrColors.orange.withValues(alpha: 0.14),
                trackHeight: 4,
                tickMarkShape: SliderTickMarkShape.noTickMark,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              ),
              child: Slider(
                padding: const EdgeInsets.symmetric(vertical: 8),
                value: _phraseOpts.wordCount.toDouble(),
                min: 3,
                max: 8,
                divisions: 5,
                onChanged: (v) {
                  setState(() {
                    _phraseOpts = _phraseOpts.copyWith(wordCount: v.round());
                    _currentPassword =
                        PasswordGenerator.generatePassphrase(_phraseOpts);
                  });
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '3',
                  style:
                      LockrText.mono(fontSize: 10, color: LockrColors.textMuted),
                ),
                Text(
                  'Recommended 5+',
                  style: LockrText.mono(
                    fontSize: 10,
                    color: LockrColors.textSecondary,
                  ),
                ),
                Text(
                  '8',
                  style:
                      LockrText.mono(fontSize: 10, color: LockrColors.textMuted),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Divider(
              height: 1,
              color: LockrColors.border.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 16),

            // Word Separator Row with Subtitle + Crisp Segmented Pill
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Word Separator',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: LockrColors.pureWhite,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Character placed between words',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: LockrColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: LockrColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: LockrColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: separators.map((s) {
                      final active = _phraseOpts.separator == s.val;
                      return InkWell(
                        onTap: () {
                          setState(() {
                            _phraseOpts =
                                _phraseOpts.copyWith(separator: s.val);
                            _currentPassword =
                                PasswordGenerator.generatePassphrase(
                                    _phraseOpts);
                          });
                        },
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: active
                                ? LockrColors.surfaceElevated
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: active
                                  ? LockrColors.borderStrong
                                  : Colors.transparent,
                            ),
                          ),
                          child: Text(
                            s.label,
                            style: LockrText.mono(
                              fontSize: 11.5,
                              fontWeight:
                                  active ? FontWeight.w700 : FontWeight.w400,
                              color: active
                                  ? LockrColors.pureWhite
                                  : LockrColors.textSecondary,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Side-by-Side Matte Obsidian Toggle Tiles
            Row(
              children: [
                Expanded(
                  child: _OptionToggleCard(
                    title: 'Capitalize Words',
                    sample: 'TitleCase',
                    value: _phraseOpts.capitalizeWords,
                    onChanged: (v) {
                      setState(() {
                        _phraseOpts =
                            _phraseOpts.copyWith(capitalizeWords: v);
                        _currentPassword =
                            PasswordGenerator.generatePassphrase(_phraseOpts);
                      });
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _OptionToggleCard(
                    title: 'Include Number',
                    sample: '0–9',
                    value: _phraseOpts.appendNumber,
                    onChanged: (v) {
                      setState(() {
                        _phraseOpts = _phraseOpts.copyWith(appendNumber: v);
                        _currentPassword =
                            PasswordGenerator.generatePassphrase(_phraseOpts);
                      });
                    },
                  ),
                ),
              ],
            ),
          ],
        ),

        // Borderless Hairline Format Preview Footer (anchors card flush with Session History)
        Column(
          children: [
            const SizedBox(height: 16),
            Divider(
              height: 1,
              color: LockrColors.border.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'PATTERN',
                  style: LockrText.mono(
                    fontSize: 9.5,
                    color: LockrColors.textMuted,
                    letterSpacing: 0.9,
                  ),
                ),
                Text(
                  samplePattern,
                  style: LockrText.mono(
                    fontSize: 11.5,
                    color: LockrColors.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSessionHistoryCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'Session History',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: LockrColors.pureWhite,
                              ),
                            ),
                            if (_recentHistory.isNotEmpty) ...[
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
                                  '${_recentHistory.length}/6',
                                  style: LockrText.mono(
                                    fontSize: 10,
                                    color: LockrColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Cleared automatically on lock or exit',
                          style: TextStyle(
                            fontSize: 12,
                            color: LockrColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_recentHistory.isNotEmpty)
                    InkWell(
                      onTap: () => setState(() => _recentHistory.clear()),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: LockrColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: LockrColors.border),
                        ),
                        child: const Text(
                          'Clear',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: LockrColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Divider(
                height: 1,
                color: LockrColors.border.withValues(alpha: 0.6),
              ),
              if (_recentHistory.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 38),
                  child: Column(
                    children: [
                      Icon(
                        Icons.history_rounded,
                        size: 22,
                        color: LockrColors.textMuted,
                      ),
                      SizedBox(height: 10),
                      Text(
                        'No recent passwords yet',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: LockrColors.textPrimary,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Click Regenerate or pick a preset to keep previous passwords handy during this session.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: LockrColors.textSecondary,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                )
              else
                ..._recentHistory.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final item = entry.value;
                  final copied = _copiedValue == item;
                  return Column(
                    children: [
                      InkWell(
                        onTap: () => setState(() => _currentPassword = item),
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 22,
                                child: Text(
                                  '#${idx + 1}',
                                  style: LockrText.mono(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: LockrColors.textMuted,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text.rich(
                                      _buildColoredPasswordSpan(
                                        item,
                                        fontSize: 12.5,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${item.length} chars · tap to restore',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: LockrColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              InkWell(
                                onTap: () => _copy(item),
                                borderRadius: BorderRadius.circular(999),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: copied
                                        ? LockrColors.statusSafe
                                            .withValues(alpha: 0.14)
                                        : LockrColors.surfaceSubtle,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: copied
                                          ? LockrColors.statusSafe
                                              .withValues(alpha: 0.35)
                                          : LockrColors.border,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        copied
                                            ? Icons.check_rounded
                                            : Icons.copy_rounded,
                                        size: 12.5,
                                        color: copied
                                            ? LockrColors.statusSafe
                                            : LockrColors.textSecondary,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        copied ? 'Copied' : 'Copy',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                          color: copied
                                              ? LockrColors.statusSafe
                                              : LockrColors.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (idx < _recentHistory.length - 1)
                        Divider(
                          height: 1,
                          color: LockrColors.border.withValues(alpha: 0.5),
                        ),
                    ],
                  );
                }),
            ],
          ),

          // Borderless Hairline Character Color Legend Footer
          Column(
            children: [
              const SizedBox(height: 12),
              Divider(
                height: 1,
                color: LockrColors.border.withValues(alpha: 0.6),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'COLOR KEY',
                    style: LockrText.mono(
                      fontSize: 9.5,
                      color: LockrColors.textMuted,
                      letterSpacing: 0.9,
                    ),
                  ),
                  const Wrap(
                    spacing: 14,
                    children: [
                      _LegendItem(
                        color: LockrColors.pureWhite,
                        label: 'Letters',
                      ),
                      _LegendItem(
                        color: Color(0xFF7FA0D1),
                        label: 'Numbers',
                      ),
                      _LegendItem(
                        color: LockrColors.orangeLight,
                        label: 'Symbols',
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  TextSpan _buildColoredPasswordSpan(
    String password, {
    required double fontSize,
  }) {
    final spans = <TextSpan>[];
    for (final rune in password.runes) {
      final ch = String.fromCharCode(rune);
      Color color = LockrColors.pureWhite;
      if (RegExp(r'[0-9]').hasMatch(ch)) {
        color = const Color(0xFF7FA0D1);
      } else if (RegExp(r'[^a-zA-Z0-9\s]').hasMatch(ch)) {
        color = LockrColors.orangeLight;
      }
      spans.add(
        TextSpan(
          text: ch,
          style: LockrText.mono(
            fontSize: fontSize,
            fontWeight: FontWeight.w600,
            color: color,
            letterSpacing: 1.0,
          ),
        ),
      );
    }
    return TextSpan(children: spans);
  }
}

class _ModePillTab extends StatelessWidget {
  const _ModePillTab({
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
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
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
            fontSize: 12,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            color: active ? LockrColors.pureWhite : LockrColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _PrimaryGradientPill extends StatelessWidget {
  const _PrimaryGradientPill({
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
      borderRadius: BorderRadius.circular(999),
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          gradient: LockrColors.orangeButtonGradient,
          borderRadius: BorderRadius.circular(999),
          boxShadow: [
            BoxShadow(
              color: LockrColors.orange.withValues(alpha: 0.25),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: LockrColors.warmStoneDark),
            const SizedBox(width: 7),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: LockrColors.warmStoneDark,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlassActionPill extends StatelessWidget {
  const _GlassActionPill({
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
      borderRadius: BorderRadius.circular(999),
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: LockrColors.pureWhite.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: LockrColors.pureWhite.withValues(alpha: 0.1),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: LockrColors.textPrimary),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: LockrColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PresetPill extends StatelessWidget {
  const _PresetPill({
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
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: active
              ? LockrColors.orange.withValues(alpha: 0.14)
              : LockrColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active
                ? LockrColors.orange.withValues(alpha: 0.35)
                : LockrColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            color:
                active ? LockrColors.orangeLight : LockrColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _OptionToggleCard extends StatelessWidget {
  const _OptionToggleCard({
    required this.title,
    required this.sample,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String sample;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(11),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(
          color: value
              ? LockrColors.surfaceElevated
              : LockrColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: value ? LockrColors.borderStrong : LockrColors.border,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: value ? FontWeight.w600 : FontWeight.w500,
                      color: value
                          ? LockrColors.pureWhite
                          : LockrColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sample,
                    style: LockrText.mono(
                      fontSize: 11,
                      color: value
                          ? LockrColors.textSecondary
                          : LockrColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: value ? LockrColors.orangeGradient : null,
                color: value ? null : Colors.transparent,
                shape: BoxShape.circle,
                border: value
                    ? null
                    : Border.all(color: LockrColors.borderStrong, width: 1.4),
              ),
              child: value
                  ? const Icon(
                      Icons.check_rounded,
                      size: 14,
                      color: LockrColors.warmStoneDark,
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusDotPill extends StatelessWidget {
  const _StatusDotPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: LockrText.mono(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13.5, color: LockrColors.textMuted),
        const SizedBox(width: 5),
        Text(
          text,
          style: LockrText.mono(
            fontSize: 11,
            color: LockrColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            color: LockrColors.textSecondary,
          ),
        ),
      ],
    );
  }
}
