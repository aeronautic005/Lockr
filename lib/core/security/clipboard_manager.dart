import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ClipboardClearState {
  const ClipboardClearState({
    this.remainingSeconds = 0,
    this.totalSeconds = 0,
    this.copiedLabel,
  });

  final int remainingSeconds;
  final int totalSeconds;
  final String? copiedLabel;

  bool get isCountdownActive => remainingSeconds > 0;
}

final clipboardManagerProvider =
    NotifierProvider<ClipboardManager, ClipboardClearState>(
  ClipboardManager.new,
);

/// Handles one-tap copying of sensitive secrets with automatic system clipboard
/// clearing after the configured delay (default 30s).
class ClipboardManager extends Notifier<ClipboardClearState> {
  Timer? _ticker;
  String? _lastCopiedSecret;

  @override
  ClipboardClearState build() {
    ref.onDispose(() {
      _ticker?.cancel();
      _ticker = null;
      _lastCopiedSecret = null;
    });
    return const ClipboardClearState();
  }

  /// Copies [value] to the clipboard and schedules an automatic wipe if
  /// [clearAfterSeconds] > 0.
  Future<void> copySensitive(
    String value, {
    required String label,
    required int clearAfterSeconds,
  }) async {
    _ticker?.cancel();
    _lastCopiedSecret = value;
    await Clipboard.setData(ClipboardData(text: value));

    if (clearAfterSeconds <= 0) {
      state = ClipboardClearState(
        remainingSeconds: 0,
        totalSeconds: 0,
        copiedLabel: label,
      );
      return;
    }

    state = ClipboardClearState(
      remainingSeconds: clearAfterSeconds,
      totalSeconds: clearAfterSeconds,
      copiedLabel: label,
    );

    _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      final next = state.remainingSeconds - 1;
      if (next <= 0) {
        timer.cancel();
        unawaited(_wipeIfUnchanged());
      } else {
        state = ClipboardClearState(
          remainingSeconds: next,
          totalSeconds: state.totalSeconds,
          copiedLabel: state.copiedLabel,
        );
      }
    });
  }

  /// Immediately clears the clipboard if it still holds the copied secret.
  Future<void> clearNow() async {
    _ticker?.cancel();
    _ticker = null;
    await _wipeIfUnchanged();
  }

  Future<void> _wipeIfUnchanged() async {
    final secret = _lastCopiedSecret;
    _lastCopiedSecret = null;
    state = const ClipboardClearState();

    if (secret == null) return;
    try {
      final current = await Clipboard.getData(Clipboard.kTextPlain);
      if (current?.text == secret) {
        await Clipboard.setData(const ClipboardData(text: ''));
      }
    } catch (_) {
      // Ignore platform clipboard read restrictions.
    }
  }
}
