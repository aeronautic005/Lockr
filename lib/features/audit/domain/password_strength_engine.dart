import 'dart:math';

enum StrengthTier {
  weak,
  fair,
  strong,
  veryStrong,
}

class PasswordStrengthResult {
  const PasswordStrengthResult({
    required this.score,
    required this.tier,
    required this.entropyBits,
    required this.crackTimeLabel,
    required this.warnings,
    required this.suggestions,
  });

  /// Normalized 0–100 score.
  final int score;
  final StrengthTier tier;
  final double entropyBits;
  final String crackTimeLabel;
  final List<String> warnings;
  final List<String> suggestions;

  String get tierLabel {
    switch (tier) {
      case StrengthTier.weak:
        return 'WEAK';
      case StrengthTier.fair:
        return 'FAIR';
      case StrengthTier.strong:
        return 'STRONG';
      case StrengthTier.veryStrong:
        return 'VERY STRONG';
    }
  }
}

/// 100% offline zxcvbn-style heuristic password strength engine.
/// Evaluates entropy, character diversity, l33t-speak substitutions, common
/// passwords, keyboard walks, sequences, repetitions, and date patterns.
class PasswordStrengthEngine {
  PasswordStrengthEngine._();

  static const Set<String> _commonPasswords = {
    '123456', '123456789', '12345678', '12345', '1234567', '1234567890',
    'password', 'password1', 'password123', 'qwerty', 'qwerty123', 'qwertyuiop',
    'abc123', '111111', '000000', '123123', 'admin', 'admin123', 'root',
    'letmein', 'welcome', 'monkey', 'dragon', 'baseball', 'football',
    'iloveyou', 'trustno1', 'sunshine', 'princess', 'master', 'shadow',
    'superman', 'michael', 'jennifer', 'ashley', 'bailey', 'passw0rd',
    'p@ssword', 'p@ssw0rd', 'changeme', 'secret', 'login', 'access',
    'qwerty1', 'asdfgh', 'asdfghjkl', 'zxcvbn', 'zxcvbnm', '1qaz2wsx',
    '1q2w3e4r', 'zaq12wsx', 'qazwsx', 'test', 'test123', 'guest',
    'default', 'lockr', 'myvoice', 'freedom', 'whatever', 'starwars',
    'pokemon', 'naruto', 'batman', 'charlie', 'donald', 'thomas',
    'summer', 'winter', 'spring', 'autumn', 'coffee', 'chocolate',
    'computer', 'internet', 'security', 'manager', 'account', 'banking',
    'google', 'facebook', 'instagram', 'twitter', 'amazon', 'netflix',
    'apple', 'microsoft', 'github', 'discord', 'spotify', 'paypal',
  };

  static const List<String> _keyboardWalks = [
    'qwertyuiop',
    'asdfghjkl',
    'zxcvbnm',
    '1234567890',
    '0987654321',
    'qazwsxedcrfvtgbyhnujmikolp',
    '1qaz2wsx3edc4rfv',
  ];

  static PasswordStrengthResult evaluate(String password) {
    if (password.isEmpty) {
      return const PasswordStrengthResult(
        score: 0,
        tier: StrengthTier.weak,
        entropyBits: 0,
        crackTimeLabel: 'Instant',
        warnings: ['Password is empty'],
        suggestions: ['Use at least 14 characters or a 5-word passphrase.'],
      );
    }

    final warnings = <String>[];
    final suggestions = <String>[];

    final hasLower = RegExp(r'[a-z]').hasMatch(password);
    final hasUpper = RegExp(r'[A-Z]').hasMatch(password);
    final hasDigits = RegExp(r'[0-9]').hasMatch(password);
    final hasSymbols = RegExp(r'[^a-zA-Z0-9]').hasMatch(password);

    var poolSize = 0;
    if (hasLower) poolSize += 26;
    if (hasUpper) poolSize += 26;
    if (hasDigits) poolSize += 10;
    if (hasSymbols) poolSize += 32;
    if (poolSize == 0) poolSize = 26;

    // Base Shannon-like pool entropy
    double entropy = password.length * (log(poolSize) / ln2);

    // Check unique character ratio (penalize low character variety)
    final uniqueChars = password.split('').toSet().length;
    final uniqueRatio = uniqueChars / password.length;
    if (password.length >= 6 && uniqueRatio < 0.5) {
      entropy *= 0.65;
      warnings.add('Contains too many repeated characters');
    }

    // L33t-speak normalized lowercase for dictionary checks
    final lower = password.toLowerCase();
    final deLeet = _normalizeLeet(lower);
    final alphaOnly = deLeet.replaceAll(RegExp(r'[^a-z]'), '');

    // 1. Exact common password match
    if (_commonPasswords.contains(lower) || _commonPasswords.contains(deLeet)) {
      entropy = min(entropy, 12.0);
      warnings.add('Found in common password dictionary');
      suggestions.add('Avoid commonly leaked passwords and simple substitutions.');
    } else if (alphaOnly.length >= 4 && _commonPasswords.contains(alphaOnly)) {
      entropy *= 0.45;
      warnings.add('Based on a very common word');
      suggestions.add('Combine multiple unrelated random words or random characters.');
    }

    // 2. Repeated characters (e.g., "aaaa", "1111")
    if (RegExp(r'(.)\1{2,}').hasMatch(password)) {
      entropy -= 12.0;
      warnings.add('Contains repeated character runs');
    }

    // 3. Repeated substring chunk (e.g., "abcabc")
    if (RegExp(r'(.{2,})\1+').hasMatch(lower)) {
      entropy -= 10.0;
      warnings.add('Contains repeated patterns');
    }

    // 4. Sequential characters (e.g., "abcd", "1234", "dcba")
    if (_hasSequentialRun(lower, minRun: 4)) {
      entropy -= 14.0;
      warnings.add('Contains sequential letters or numbers');
    }

    // 5. Keyboard walks (e.g., "qwerty", "asdf")
    if (_hasKeyboardWalk(lower, minRun: 4)) {
      entropy -= 16.0;
      warnings.add('Contains a predictable keyboard pattern');
    }

    // 6. Year / date pattern (e.g., 1995, 2026)
    if (RegExp(r'(19\d{2}|20[0-3]\d)').hasMatch(password)) {
      entropy -= 8.0;
      if (password.length < 14) {
        warnings.add('Contains a year or date pattern');
      }
    }

    // Passphrase bonus: 4+ distinct separated words
    final words = password
        .split(RegExp(r'[-_.\s]+'))
        .where((w) => w.length >= 3)
        .toList();
    if (words.length >= 4 && words.toSet().length >= 4) {
      entropy = max(entropy, words.length * 14.5);
    }

    entropy = max(0.0, entropy);

    // Actionable suggestions
    if (password.length < 12) {
      suggestions.add('Increase length to at least 14 characters.');
    }
    if (!hasUpper || !hasLower) {
      suggestions.add('Mix uppercase and lowercase letters.');
    }
    if (!hasDigits) {
      suggestions.add('Add numbers to expand the character pool.');
    }
    if (!hasSymbols && words.length < 4) {
      suggestions.add('Include symbols or switch to a 5-word passphrase.');
    }

    // Map effective entropy bits (0..95) -> 0..100 score
    var score = ((entropy / 95.0) * 100).round();
    if (password.length < 8) {
      score = min(score, 32);
    } else if (password.length < 10) {
      score = min(score, 55);
    }
    score = score.clamp(0, 100);

    final tier = score >= 85
        ? StrengthTier.veryStrong
        : score >= 70
            ? StrengthTier.strong
            : score >= 50
                ? StrengthTier.fair
                : StrengthTier.weak;

    return PasswordStrengthResult(
      score: score,
      tier: tier,
      entropyBits: double.parse(entropy.toStringAsFixed(1)),
      crackTimeLabel: _estimateCrackTime(entropy),
      warnings: warnings,
      suggestions: suggestions,
    );
  }

  static String _normalizeLeet(String input) {
    return input
        .replaceAll('0', 'o')
        .replaceAll('1', 'i')
        .replaceAll('3', 'e')
        .replaceAll('4', 'a')
        .replaceAll('5', 's')
        .replaceAll('7', 't')
        .replaceAll('@', 'a')
        .replaceAll(r'$', 's')
        .replaceAll('!', 'i');
  }

  static bool _hasSequentialRun(String input, {int minRun = 4}) {
    if (input.length < minRun) return false;
    var asc = 1;
    var desc = 1;
    for (var i = 1; i < input.length; i++) {
      final diff = input.codeUnitAt(i) - input.codeUnitAt(i - 1);
      if (diff == 1) {
        asc++;
        desc = 1;
      } else if (diff == -1) {
        desc++;
        asc = 1;
      } else {
        asc = 1;
        desc = 1;
      }
      if (asc >= minRun || desc >= minRun) return true;
    }
    return false;
  }

  static bool _hasKeyboardWalk(String input, {int minRun = 4}) {
    if (input.length < minRun) return false;
    for (final row in _keyboardWalks) {
      final reversed = row.split('').reversed.join();
      for (var i = 0; i <= input.length - minRun; i++) {
        final sub = input.substring(i, i + minRun);
        if (row.contains(sub) || reversed.contains(sub)) {
          return true;
        }
      }
    }
    return false;
  }

  /// Estimates offline brute-force crack time assuming 10^10 guesses/sec
  /// (fast GPU hash crack baseline).
  static String _estimateCrackTime(double entropyBits) {
    if (entropyBits < 20) return 'Instant';
    final guesses = pow(2, entropyBits) / 2;
    final seconds = guesses / 1e10;
    if (seconds < 1) return '< 1 second';
    if (seconds < 60) return '${seconds.round()} seconds';
    if (seconds < 3600) return '${(seconds / 60).round()} minutes';
    if (seconds < 86400) return '${(seconds / 3600).round()} hours';
    if (seconds < 31536000) return '${(seconds / 86400).round()} days';
    final years = seconds / 31536000;
    if (years < 1000) return '${years.round()} years';
    if (years < 1e6) return '${(years / 1000).round()}K years';
    if (years < 1e9) return '${(years / 1e6).round()}M years';
    return 'Centuries+';
  }
}
