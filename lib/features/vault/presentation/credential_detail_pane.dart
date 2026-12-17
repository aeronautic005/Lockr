import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../core/security/clipboard_manager.dart';
import '../../../core/security/vault_session_controller.dart';
import '../../../core/theme/lockr_theme.dart';
import '../data/vault_repository.dart';

/// Right-hand desktop inspector (or full-screen mobile view) displaying
/// decrypted-on-demand credential details, strength breakdown, 2FA toggle,
/// one-tap copy with clipboard auto-clear, and collapsible last-5 password history.
class CredentialDetailPane extends ConsumerStatefulWidget {
  const CredentialDetailPane({
    super.key,
    required this.credential,
    required this.categoryName,
    required this.tags,
    required this.isReused,
    required this.onEdit,
    required this.onDelete,
    this.showBackButton = false,
    this.onBack,
  });

  final Credential credential;
  final String? categoryName;
  final List<Tag> tags;
  final bool isReused;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final bool showBackButton;
  final VoidCallback? onBack;

  @override
  ConsumerState<CredentialDetailPane> createState() =>
      _CredentialDetailPaneState();
}

class _CredentialDetailPaneState extends ConsumerState<CredentialDetailPane> {
  bool _passwordRevealed = false;
  String? _decryptedPassword;
  String? _decryptedNotes;
  bool _loadingSecrets = false;
  bool _historyExpanded = false;
  final Map<String, String> _revealedHistory = {};
  String? _recentlyCopiedKey;
  Timer? _copiedResetTimer;

  @override
  void dispose() {
    _copiedResetTimer?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadNotesIfNeeded();
  }

  @override
  void didUpdateWidget(covariant CredentialDetailPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.credential.id != widget.credential.id ||
        oldWidget.credential.updatedAt != widget.credential.updatedAt) {
      _passwordRevealed = false;
      _decryptedPassword = null;
      _decryptedNotes = null;
      _historyExpanded = false;
      _revealedHistory.clear();
      _loadNotesIfNeeded();
    }
  }

  Future<void> _loadNotesIfNeeded() async {
    final repo = ref.read(vaultRepositoryProvider);
    if (repo == null || widget.credential.encryptedNotes == null) return;
    final notes = await repo.decryptNotes(widget.credential);
    if (mounted) {
      setState(() => _decryptedNotes = notes);
    }
  }

  Future<String?> _ensurePasswordDecrypted() async {
    if (_decryptedPassword != null) return _decryptedPassword;
    final repo = ref.read(vaultRepositoryProvider);
    if (repo == null) return null;
    setState(() => _loadingSecrets = true);
    try {
      final clear = await repo.decryptPassword(widget.credential);
      if (mounted) {
        setState(() {
          _decryptedPassword = clear;
          _loadingSecrets = false;
        });
      }
      return clear;
    } catch (_) {
      if (mounted) setState(() => _loadingSecrets = false);
      return null;
    }
  }

  Future<void> _toggleRevealPassword() async {
    if (_passwordRevealed) {
      setState(() => _passwordRevealed = false);
      return;
    }
    final clear = await _ensurePasswordDecrypted();
    if (clear != null && mounted) {
      setState(() => _passwordRevealed = true);
    }
  }

  Future<void> _copySecret(
    String value, {
    required String label,
    required String feedbackKey,
  }) async {
    final clearSec =
        ref.read(vaultSessionProvider).header?.clipboardClearSeconds ?? 30;
    await ref.read(clipboardManagerProvider.notifier).copySensitive(
          value,
          label: label,
          clearAfterSeconds: clearSec,
        );
    _copiedResetTimer?.cancel();
    if (mounted) {
      setState(() => _recentlyCopiedKey = feedbackKey);
      _copiedResetTimer = Timer(const Duration(milliseconds: 1500), () {
        if (mounted) setState(() => _recentlyCopiedKey = null);
      });
    }
  }

  Future<void> _copyPassword() async {
    final clear = await _ensurePasswordDecrypted();
    if (clear == null) return;
    await _copySecret(clear, label: 'Password', feedbackKey: 'password');
  }

  Future<void> _toggleHistoryReveal(PasswordHistory entry) async {
    if (_revealedHistory.containsKey(entry.id)) {
      setState(() => _revealedHistory.remove(entry.id));
      return;
    }
    final repo = ref.read(vaultRepositoryProvider);
    if (repo == null) return;
    final clear = await repo.decryptHistoryPassword(entry);
    if (mounted) {
      setState(() => _revealedHistory[entry.id] = clear);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cred = widget.credential;
    final repo = ref.watch(vaultRepositoryProvider);
    final score = cred.strengthScore;
    final strengthColor = score >= 75
        ? LockrColors.statusSafe
        : score >= 50
            ? LockrColors.statusWarning
            : LockrColors.statusDanger;
    final strengthLabel = score >= 75
        ? 'STRONG'
        : score >= 50
            ? 'FAIR'
            : 'WEAK';
    final daysOld = DateTime.now().difference(cred.passwordUpdatedAt).inDays;
    final isAged = daysOld >= 180;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Action Header
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.showBackButton) ...[
                IconButton(
                  onPressed: widget.onBack,
                  icon: const Icon(Icons.arrow_back_rounded, size: 20),
                ),
                const SizedBox(width: 6),
              ],
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: LockrColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: LockrColors.borderStrong),
                ),
                child: Text(
                  cred.title.isNotEmpty
                      ? cred.title.substring(0, 1).toUpperCase()
                      : '?',
                  style: LockrText.mono(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            cred.title,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                              color: LockrColors.textPrimary,
                            ),
                          ),
                        ),
                        if (cred.isArchived) ...[
                          const SizedBox(width: 8),
                          _BadgePill(
                            label: 'ARCHIVED',
                            color: LockrColors.textSecondary,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (widget.categoryName != null)
                          _BadgePill(
                            label: widget.categoryName!.toUpperCase(),
                            color: LockrColors.textSecondary,
                          ),
                        ...widget.tags.map(
                          (t) => _BadgePill(
                            label: '#${t.name}',
                            color: LockrColors.slateBlue,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: cred.isFavorite ? 'Unpin Favorite' : 'Pin to Favorites',
                onPressed: repo == null ? null : () => repo.toggleFavorite(cred),
                icon: Icon(
                  cred.isFavorite
                      ? Icons.star_rounded
                      : Icons.star_outline_rounded,
                  size: 20,
                  color: cred.isFavorite
                      ? LockrColors.warmStone
                      : LockrColors.textSecondary,
                ),
              ),
              IconButton(
                tooltip: 'Edit',
                onPressed: widget.onEdit,
                icon: const Icon(
                  Icons.edit_outlined,
                  size: 19,
                  color: LockrColors.textSecondary,
                ),
              ),
              IconButton(
                tooltip: cred.isArchived ? 'Restore from Archive' : 'Archive',
                onPressed: repo == null ? null : () => repo.toggleArchive(cred),
                icon: Icon(
                  cred.isArchived
                      ? Icons.unarchive_outlined
                      : Icons.archive_outlined,
                  size: 19,
                  color: LockrColors.textSecondary,
                ),
              ),
              IconButton(
                tooltip: 'Delete',
                onPressed: widget.onDelete,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 19,
                  color: LockrColors.statusDanger,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Primary Credentials Card
          Container(
            decoration: BoxDecoration(
              color: LockrColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: LockrColors.border),
            ),
            child: Column(
              children: [
                _FieldRow(
                  label: 'USERNAME / EMAIL',
                  value: cred.username,
                  isMono: true,
                  trailing: IconButton(
                    tooltip: 'Copy username',
                    onPressed: () => _copySecret(
                      cred.username,
                      label: 'Username',
                      feedbackKey: 'username',
                    ),
                    icon: Icon(
                      _recentlyCopiedKey == 'username'
                          ? Icons.check_rounded
                          : Icons.copy_rounded,
                      size: 17,
                      color: _recentlyCopiedKey == 'username'
                          ? LockrColors.statusSafe
                          : LockrColors.textSecondary,
                    ),
                  ),
                ),
                const Divider(height: 1),
                _FieldRow(
                  label: 'PASSWORD',
                  value: _passwordRevealed
                      ? (_decryptedPassword ?? '')
                      : '••••••••••••••••',
                  isMono: true,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_loadingSecrets)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: LockrColors.pureWhite,
                          ),
                        )
                      else
                        IconButton(
                          tooltip: _passwordRevealed
                              ? 'Hide password'
                              : 'Reveal password',
                          onPressed: _toggleRevealPassword,
                          icon: Icon(
                            _passwordRevealed
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            size: 18,
                            color: LockrColors.textSecondary,
                          ),
                        ),
                      IconButton(
                        tooltip: 'Copy password (auto-clears)',
                        onPressed: _copyPassword,
                        icon: Icon(
                          _recentlyCopiedKey == 'password'
                              ? Icons.check_rounded
                              : Icons.copy_rounded,
                          size: 17,
                          color: _recentlyCopiedKey == 'password'
                              ? LockrColors.statusSafe
                              : LockrColors.pureWhite,
                        ),
                      ),
                    ],
                  ),
                ),
                if (cred.websiteUrl != null && cred.websiteUrl!.isNotEmpty) ...[
                  const Divider(height: 1),
                  _FieldRow(
                    label: 'WEBSITE URL',
                    value: cred.websiteUrl!,
                    isMono: true,
                    trailing: IconButton(
                      tooltip: 'Copy URL',
                      onPressed: () => _copySecret(
                        cred.websiteUrl!,
                        label: 'Website URL',
                        feedbackKey: 'url',
                      ),
                      icon: Icon(
                        _recentlyCopiedKey == 'url'
                            ? Icons.check_rounded
                            : Icons.copy_rounded,
                        size: 17,
                        color: _recentlyCopiedKey == 'url'
                            ? LockrColors.statusSafe
                            : LockrColors.textSecondary,
                      ),
                    ),
                  ),
                ],
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'TWO-FACTOR AUTHENTICATION (2FA)',
                              style: LockrText.mono(
                                fontSize: 10,
                                color: LockrColors.textMuted,
                                letterSpacing: 1.0,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              cred.has2faEnabled
                                  ? 'Protected with 2FA'
                                  : 'Not enabled yet',
                              style: TextStyle(
                                fontSize: 13,
                                color: cred.has2faEnabled
                                    ? LockrColors.statusSafe
                                    : LockrColors.statusWarning,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch.adaptive(
                        value: cred.has2faEnabled,
                        activeTrackColor: LockrColors.slateBlue,
                        onChanged: repo == null
                            ? null
                            : (_) => repo.toggle2fa(cred),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Password Health Summary Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: LockrColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: LockrColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'PASSWORD HEALTH',
                      style: LockrText.mono(
                        fontSize: 10,
                        color: LockrColors.textMuted,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '$strengthLabel · $score/100',
                      style: LockrText.mono(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: strengthColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: score / 100.0,
                    minHeight: 5,
                    backgroundColor: LockrColors.border,
                    color: strengthColor,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _BadgePill(
                      label: daysOld == 0
                          ? 'UPDATED TODAY'
                          : 'UPDATED ${daysOld}D AGO',
                      color: isAged
                          ? LockrColors.statusWarning
                          : LockrColors.textSecondary,
                    ),
                    if (widget.isReused)
                      const _BadgePill(
                        label: 'REUSED PASSWORD',
                        color: LockrColors.statusDanger,
                      ),
                    if (score < 50 || widget.isReused || isAged)
                      InkWell(
                        onTap: widget.onEdit,
                        borderRadius: BorderRadius.circular(5),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: LockrColors.pureWhite,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            'ROTATE PASSWORD →',
                            style: LockrText.mono(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: LockrColors.canvas,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),

          // Encrypted Notes Card
          if (_decryptedNotes != null && _decryptedNotes!.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: LockrColors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: LockrColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ENCRYPTED NOTES',
                    style: LockrText.mono(
                      fontSize: 10,
                      color: LockrColors.textMuted,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    _decryptedNotes!,
                    style: const TextStyle(
                      fontSize: 13,
                      color: LockrColors.textPrimary,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Collapsible Password History (Last 5)
          if (repo != null) ...[
            const SizedBox(height: 14),
            StreamBuilder<List<PasswordHistory>>(
              stream: repo.watchPasswordHistory(cred.id),
              builder: (context, snap) {
                final history = snap.data ?? const <PasswordHistory>[];
                return Container(
                  decoration: BoxDecoration(
                    color: LockrColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: LockrColors.border),
                  ),
                  child: Column(
                    children: [
                      InkWell(
                        onTap: () => setState(
                          () => _historyExpanded = !_historyExpanded,
                        ),
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          child: Row(
                            children: [
                              Text(
                                'PASSWORD HISTORY (${history.length}/5)',
                                style: LockrText.mono(
                                  fontSize: 10,
                                  color: LockrColors.textSecondary,
                                  letterSpacing: 1.0,
                                ),
                              ),
                              const Spacer(),
                              Icon(
                                _historyExpanded
                                    ? Icons.expand_less_rounded
                                    : Icons.expand_more_rounded,
                                size: 18,
                                color: LockrColors.textSecondary,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_historyExpanded) ...[
                        const Divider(height: 1),
                        if (history.isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(16),
                            child: Text(
                              'No previous passwords recorded yet. Updating this password automatically saves up to 5 previous encrypted versions.',
                              style: TextStyle(
                                fontSize: 12,
                                color: LockrColors.textMuted,
                              ),
                            ),
                          )
                        else
                          ...history.map((entry) {
                            final clear = _revealedHistory[entry.id];
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          clear ?? '••••••••••••',
                                          style: LockrText.mono(fontSize: 12.5),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          _formatDate(entry.changedAt),
                                          style: LockrText.mono(
                                            fontSize: 10,
                                            color: LockrColors.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: clear != null ? 'Hide' : 'Reveal',
                                    onPressed: () =>
                                        _toggleHistoryReveal(entry),
                                    icon: Icon(
                                      clear != null
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                      size: 16,
                                      color: LockrColors.textSecondary,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Copy old password',
                                    onPressed: () async {
                                      final val = clear ??
                                          await repo
                                              .decryptHistoryPassword(entry);
                                      await _copySecret(
                                        val,
                                        label: 'Previous Password',
                                        feedbackKey: 'hist-${entry.id}',
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.copy_rounded,
                                      size: 15,
                                      color: LockrColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                      ],
                    ],
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  String _formatDate(DateTime dt) {
    final y = dt.year.toString();
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }
}

class _FieldRow extends StatelessWidget {
  const _FieldRow({
    required this.label,
    required this.value,
    required this.trailing,
    this.isMono = false,
  });

  final String label;
  final String value;
  final Widget trailing;
  final bool isMono;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: LockrText.mono(
                    fontSize: 10,
                    color: LockrColors.textMuted,
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  value,
                  style: isMono
                      ? LockrText.mono(fontSize: 13.5)
                      : const TextStyle(
                          fontSize: 14,
                          color: LockrColors.textPrimary,
                        ),
                ),
              ],
            ),
          ),
          trailing,
        ],
      ),
    );
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: LockrText.mono(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
