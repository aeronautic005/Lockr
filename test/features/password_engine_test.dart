import 'package:flutter_test/flutter_test.dart';
import 'package:lockr/features/audit/domain/password_strength_engine.dart';
import 'package:lockr/features/generator/domain/password_generator.dart';

void main() {
  group('PasswordStrengthEngine', () {
    test('flags common passwords and l33t substitutions as weak', () {
      final common = PasswordStrengthEngine.evaluate('password123');
      final leet = PasswordStrengthEngine.evaluate('P@ssw0rd');
      final walk = PasswordStrengthEngine.evaluate('qwerty1234');

      expect(common.score, lessThan(40));
      expect(common.warnings, isNotEmpty);
      expect(leet.score, lessThan(40));
      expect(walk.score, lessThan(45));
    });

    test('scores long random passwords and 5-word passphrases strongly', () {
      final strong = PasswordStrengthEngine.evaluate(r'x9#K!m2$Qv7@Lp4&Rz8*');
      final phrase = PasswordStrengthEngine.evaluate(
        'obsidian-falcon-canyon-velvet-aurora42',
      );

      expect(strong.score, greaterThanOrEqualTo(85));
      expect(strong.tier, StrengthTier.veryStrong);
      expect(phrase.score, greaterThanOrEqualTo(70));
    });
  });

  group('PasswordGenerator', () {
    test('honors length and enabled character sets', () {
      final pw = PasswordGenerator.generateRandom(
        const RandomPasswordOptions(
          length: 24,
          includeUppercase: true,
          includeLowercase: true,
          includeNumbers: true,
          includeSymbols: true,
        ),
      );
      expect(pw.length, 24);
      expect(RegExp(r'[A-Z]').hasMatch(pw), isTrue);
      expect(RegExp(r'[a-z]').hasMatch(pw), isTrue);
      expect(RegExp(r'[0-9]').hasMatch(pw), isTrue);
      expect(RegExp(r'[^a-zA-Z0-9]').hasMatch(pw), isTrue);
    });

    test('excludes ambiguous characters when requested', () {
      final pw = PasswordGenerator.generateRandom(
        const RandomPasswordOptions(
          length: 64,
          includeSymbols: false,
          excludeAmbiguous: true,
        ),
      );
      expect(RegExp(r'[0Ool1I]').hasMatch(pw), isFalse);
    });

    test('generates passphrases with requested word count and separator', () {
      final phrase = PasswordGenerator.generatePassphrase(
        const PassphraseOptions(
          wordCount: 5,
          separator: '-',
          capitalizeWords: true,
          appendNumber: true,
        ),
      );
      final parts = phrase.split('-');
      expect(parts.length, 5);
      expect(RegExp(r'[0-9]').hasMatch(phrase), isTrue);
    });
  });
}
