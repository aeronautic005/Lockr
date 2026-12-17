import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/security/clipboard_manager.dart';
import '../../../core/security/vault_session_controller.dart';
import '../../../core/theme/lockr_theme.dart';
import '../../audit/domain/password_strength_engine.dart';
import '../domain/password_generator.dart';

/// Full-page Password Generator screen (also embeddable as a modal when
/// picking a password from Add/Edit Credential).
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
  bool _justCopied = false;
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

  void _regenerate() {
    final previous = _currentPassword;
    final next = _mode == GeneratorMode.random
        ? PasswordGenerator.generateRandom(_randomOpts)
        : PasswordGenerator.generatePassphrase(_phraseOpts);
    setState(() {
      if (previous.isNotEmpty) {
        _recentHistory.insert(0, previous);
        if (_recentHistory.length > 5) {
          _recentHistory.removeLast();
        }
      }
      _currentPassword = next;
    });
  }

  Future<void> _copy(String value, {String label = 'Generated Password'}) async {
    final clearSec =
        ref.read(vaultSessionProvider).header?.clipboardClearSeconds ?? 30;
    await ref.read(clipboardManagerProvider.notifier).copySensitive(
          value,
          label: label,
          clearAfterSeconds: clearSec,
        );
    _copiedTimer?.cancel();
    if (mounted && value == _currentPassword) {
      setState(() => _justCopied = true);
      _copiedTimer = Timer(const Duration(milliseconds: 1500), () {
        if (mounted) setState(() => _justCopied = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strength = PasswordStrengthEngine.evaluate(_currentPassword);
    final strengthColor = switch (strength.tier) {
      StrengthTier.veryStrong => LockrColors.statusSafe,
      StrengthTier.strong => LockrColors.statusSafe,
      StrengthTier.fair => LockrColors.statusWarning,
      StrengthTier.weak => LockrColors.statusDanger,
    };

    final body = SingleChildScrollView(
      padding: EdgeInsets.all(widget.isModal ? 20 : 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PASSWORD GENERATOR',
                        style: LockrText.mono(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'CRYPTOGRAPHICALLY SECURE · CSPRNG',
                        style: LockrText.mono(
                          fontSize: 10,
                          color: LockrColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  if (widget.isModal)
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.close,
                        size: 18,
                        color: LockrColors.textSecondary,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),

              // Hero Password Readout Tile
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: LockrColors.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: LockrColors.borderStrong),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SelectableText.rich(
                      _buildColoredPasswordSpan(_currentPassword),
                      textAlign: TextAlign.left,
                    ),
                    const SizedBox(height: 18),

                    // Live Strength Meter + Entropy + Crack Time
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: strength.score / 100.0,
                        minHeight: 5,
                        backgroundColor: LockrColors.border,
                        color: strengthColor,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 16,
                      runSpacing: 6,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Text(
                          '${strength.tierLabel} · ${strength.score}/100',
                          style: LockrText.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: strengthColor,
                          ),
                        ),
                        Text(
                          '${strength.entropyBits} BITS · CRACK TIME: ${strength.crackTimeLabel.toUpperCase()}',
                          style: LockrText.mono(
                            fontSize: 10,
                            color: LockrColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // Action Buttons
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        if (widget.isModal)
                          FilledButton.icon(
                            onPressed: () =>
                                Navigator.of(context).pop(_currentPassword),
                            icon: const Icon(Icons.check_rounded, size: 17),
                            label: const Text('Use Password'),
                          )
                        else
                          FilledButton.icon(
                            onPressed: () => _copy(_currentPassword),
                            icon: Icon(
                              _justCopied
                                  ? Icons.check_rounded
                                  : Icons.copy_rounded,
                              size: 16,
                            ),
                            label: Text(
                              _justCopied ? 'Copied!' : 'Copy Password',
                            ),
                          ),
                        OutlinedButton.icon(
                          onPressed: _regenerate,
                          icon: const Icon(Icons.refresh_rounded, size: 17),
                          label: const Text('Regenerate'),
                        ),
                        if (widget.isModal)
                          OutlinedButton.icon(
                            onPressed: () => _copy(_currentPassword),
                            icon: const Icon(Icons.copy_rounded, size: 16),
                            label: const Text('Copy'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Quick Presets Strip
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _PresetChip(
                    label: 'STANDARD 20',
                    onTap: () {
                      setState(() {
                        _mode = GeneratorMode.random;
                        _randomOpts = const RandomPasswordOptions(length: 20);
                        _currentPassword =
                            PasswordGenerator.generateRandom(_randomOpts);
                      });
                    },
                  ),
                  _PresetChip(
                    label: 'ULTRA 32',
                    onTap: () {
                      setState(() {
                        _mode = GeneratorMode.random;
                        _randomOpts = const RandomPasswordOptions(length: 32);
                        _currentPassword =
                            PasswordGenerator.generateRandom(_randomOpts);
                      });
                    },
                  ),
                  _PresetChip(
                    label: 'NO-AMBIGUOUS 16',
                    onTap: () {
                      setState(() {
                        _mode = GeneratorMode.random;
                        _randomOpts = const RandomPasswordOptions(
                          length: 16,
                          excludeAmbiguous: true,
                        );
                        _currentPassword =
                            PasswordGenerator.generateRandom(_randomOpts);
                      });
                    },
                  ),
                  _PresetChip(
                    label: '5-WORD PHRASE',
                    onTap: () {
                      setState(() {
                        _mode = GeneratorMode.passphrase;
                        _phraseOpts = const PassphraseOptions(wordCount: 5);
                        _currentPassword =
                            PasswordGenerator.generatePassphrase(_phraseOpts);
                      });
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Mode Segmented Switch (Image 5 style)
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: LockrColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: LockrColors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _ModeTab(
                        label: 'Random Password',
                        active: _mode == GeneratorMode.random,
                        onTap: () {
                          setState(() {
                            _mode = GeneratorMode.random;
                            _currentPassword =
                                PasswordGenerator.generateRandom(_randomOpts);
                          });
                        },
                      ),
                    ),
                    Expanded(
                      child: _ModeTab(
                        label: 'Passphrase',
                        active: _mode == GeneratorMode.passphrase,
                        onTap: () {
                          setState(() {
                            _mode = GeneratorMode.passphrase;
                            _currentPassword =
                                PasswordGenerator.generatePassphrase(
                              _phraseOpts,
                            );
                          });
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Rules Card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: LockrColors.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: LockrColors.border),
                ),
                child: _mode == GeneratorMode.random
                    ? _buildRandomControls()
                    : _buildPassphraseControls(),
              ),

              // Session Generated History
              if (!widget.isModal && _recentHistory.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: LockrColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: LockrColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'RECENTLY GENERATED (SESSION ONLY)',
                        style: LockrText.mono(
                          fontSize: 10,
                          color: LockrColors.textMuted,
                          letterSpacing: 1.0,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ..._recentHistory.map(
                        (item) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item,
                                  overflow: TextOverflow.ellipsis,
                                  style: LockrText.mono(
                                    fontSize: 12.5,
                                    color: LockrColors.textSecondary,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Copy',
                                onPressed: () => _copy(item),
                                icon: const Icon(
                                  Icons.copy_rounded,
                                  size: 15,
                                  color: LockrColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (widget.isModal) {
      return Dialog(
        backgroundColor: LockrColors.canvas,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: LockrColors.borderStrong),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620, maxHeight: 720),
          child: body,
        ),
      );
    }

    return body;
  }

  Widget _buildRandomControls() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Length', style: TextStyle(fontSize: 14)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: LockrColors.surfaceElevated,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: LockrColors.border),
              ),
              child: Text(
                '${_randomOpts.length} CHARS',
                style: LockrText.mono(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        Slider(
          value: _randomOpts.length.toDouble(),
          min: 8,
          max: 64,
          divisions: 56,
          activeColor: LockrColors.slateBlue,
          inactiveColor: LockrColors.border,
          onChanged: (v) {
            setState(() {
              _randomOpts = _randomOpts.copyWith(length: v.round());
              _currentPassword = PasswordGenerator.generateRandom(_randomOpts);
            });
          },
        ),
        const Divider(height: 20),
        _RuleToggle(
          title: 'Uppercase (A–Z)',
          value: _randomOpts.includeUppercase,
          onChanged: (v) => _updateRandom(_randomOpts.copyWith(includeUppercase: v)),
        ),
        _RuleToggle(
          title: 'Lowercase (a–z)',
          value: _randomOpts.includeLowercase,
          onChanged: (v) => _updateRandom(_randomOpts.copyWith(includeLowercase: v)),
        ),
        _RuleToggle(
          title: 'Numbers (0–9)',
          value: _randomOpts.includeNumbers,
          onChanged: (v) => _updateRandom(_randomOpts.copyWith(includeNumbers: v)),
        ),
        _RuleToggle(
          title: 'Symbols (!@#\$%^&*)',
          value: _randomOpts.includeSymbols,
          onChanged: (v) => _updateRandom(_randomOpts.copyWith(includeSymbols: v)),
        ),
        const Divider(height: 18),
        _RuleToggle(
          title: 'Exclude Ambiguous (0, O, l, 1, I)',
          value: _randomOpts.excludeAmbiguous,
          onChanged: (v) => _updateRandom(_randomOpts.copyWith(excludeAmbiguous: v)),
        ),
      ],
    );
  }

  void _updateRandom(RandomPasswordOptions next) {
    // Keep at least one character set enabled.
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

  Widget _buildPassphraseControls() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Word Count', style: TextStyle(fontSize: 14)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: LockrColors.surfaceElevated,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: LockrColors.border),
              ),
              child: Text(
                '${_phraseOpts.wordCount} WORDS',
                style: LockrText.mono(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        Slider(
          value: _phraseOpts.wordCount.toDouble(),
          min: 3,
          max: 8,
          divisions: 5,
          activeColor: LockrColors.slateBlue,
          inactiveColor: LockrColors.border,
          onChanged: (v) {
            setState(() {
              _phraseOpts = _phraseOpts.copyWith(wordCount: v.round());
              _currentPassword =
                  PasswordGenerator.generatePassphrase(_phraseOpts);
            });
          },
        ),
        const Divider(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Separator', style: TextStyle(fontSize: 14)),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: '-', label: Text('-')),
                ButtonSegment(value: '_', label: Text('_')),
                ButtonSegment(value: '.', label: Text('.')),
                ButtonSegment(value: ' ', label: Text('Space')),
              ],
              selected: {_phraseOpts.separator},
              onSelectionChanged: (s) {
                setState(() {
                  _phraseOpts = _phraseOpts.copyWith(separator: s.first);
                  _currentPassword =
                      PasswordGenerator.generatePassphrase(_phraseOpts);
                });
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        _RuleToggle(
          title: 'Capitalize Words',
          value: _phraseOpts.capitalizeWords,
          onChanged: (v) {
            setState(() {
              _phraseOpts = _phraseOpts.copyWith(capitalizeWords: v);
              _currentPassword =
                  PasswordGenerator.generatePassphrase(_phraseOpts);
            });
          },
        ),
        _RuleToggle(
          title: 'Include Random Number',
          value: _phraseOpts.appendNumber,
          onChanged: (v) {
            setState(() {
              _phraseOpts = _phraseOpts.copyWith(appendNumber: v);
              _currentPassword =
                  PasswordGenerator.generatePassphrase(_phraseOpts);
            });
          },
        ),
      ],
    );
  }

  TextSpan _buildColoredPasswordSpan(String password) {
    final spans = <TextSpan>[];
    for (final rune in password.runes) {
      final ch = String.fromCharCode(rune);
      Color color = LockrColors.pureWhite;
      if (RegExp(r'[0-9]').hasMatch(ch)) {
        color = const Color(0xFF7FA0D1);
      } else if (RegExp(r'[^a-zA-Z0-9\s]').hasMatch(ch)) {
        color = LockrColors.warmStone;
      }
      spans.add(
        TextSpan(
          text: ch,
          style: LockrText.mono(
            fontSize: 22,
            fontWeight: FontWeight.w600,
            color: color,
            letterSpacing: 0.8,
            height: 1.4,
          ),
        ),
      );
    }
    return TextSpan(children: spans);
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: LockrColors.surface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: LockrColors.border),
        ),
        child: Text(
          label,
          style: LockrText.mono(
            fontSize: 10,
            color: LockrColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({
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
        padding: const EdgeInsets.symmetric(vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? LockrColors.pureWhite : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            color: active ? LockrColors.canvas : LockrColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _RuleToggle extends StatelessWidget {
  const _RuleToggle({
    required this.title,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      dense: true,
      value: value,
      activeTrackColor: LockrColors.slateBlue,
      title: Text(title, style: const TextStyle(fontSize: 13.5)),
      onChanged: onChanged,
    );
  }
}
