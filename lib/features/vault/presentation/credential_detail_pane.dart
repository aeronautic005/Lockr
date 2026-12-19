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

  BoxDecoration _cardDecoration() => BoxDecoration(
        color: LockrColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: LockrColors.border),
      );

  @override
  Widget build(BuildContext context) {
    final cred = widget.credential;
    final repo = ref.watch(vaultRepositoryProvider);
    final score = cred.strengthScore;
    final strengthColor = score >= 75
        ? LockrColors.statusSafe
        : score >= 50
            ? LockrColors.orangeLight
            : LockrColors.statusDanger;
    final strengthLabel = score >= 75
        ? 'STRONG'
        : score >= 50
            ? 'FAIR'
            : 'WEAK';
    final daysOld = DateTime.now().difference(cred.passwordUpdatedAt).inDays;
    final isAged = daysOld >= 180;
    final initials = cred.title.length >= 2
        ? cred.title.substring(0, 2).toUpperCase()
        : (cred.title.isNotEmpty ? cred.title.toUpperCase() : '?');
    final passwordCopied = _recentlyCopiedKey == 'password';
    final needsRotation = score < 50 || widget.isReused || isAged;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        widget.showBackButton ? 16 : 0,
        widget.showBackButton ? 16 : 0,
        widget.showBackButton ? 16 : 0,
        24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Compact, Single-Row Hero Identity Card with subtle warm sunset wash
          ClipRRect(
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
                            center: const Alignment(0.95, -0.85),
                            radius: 1.35,
                            colors: [
                              LockrColors.orange.withValues(alpha: 0.2),
                              LockrColors.orangeDeep.withValues(alpha: 0.06),
                              Colors.transparent,
                            ],
                            stops: const [0.0, 0.45, 1.0],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 20,
                    ),
                    child: Wrap(
                      spacing: 16,
                      runSpacing: 14,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        // Left: Circular Monogram + Title + Username + Category/Health Pills
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            if (widget.showBackButton) ...[
                              _SquareActionButton(
                                tooltip: 'Back to Vault',
                                icon: Icons.arrow_back_rounded,
                                onTap: widget.onBack,
                              ),
                              const SizedBox(width: 12),
                            ],
                            Container(
                              width: 48,
                              height: 48,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                gradient: LockrColors.orangeGradient,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: LockrColors.orange
                                        .withValues(alpha: 0.26),
                                    blurRadius: 14,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Text(
                                initials,
                                style: LockrText.mono(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: LockrColors.warmStoneDark,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Flexible(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        cred.title,
                                        style: const TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w700,
                                          color: LockrColors.pureWhite,
                                          letterSpacing: -0.3,
                                          height: 1.1,
                                        ),
                                      ),
                                      if (widget.categoryName != null)
                                        _DotPill(
                                          label: widget.categoryName!,
                                          color: LockrColors.orangeLight,
                                          showDot: false,
                                        ),
                                      _DotPill(
                                        label: strengthLabel,
                                        color: strengthColor,
                                      ),
                                      if (cred.isArchived)
                                        const _DotPill(
                                          label: 'ARCHIVED',
                                          color: LockrColors.textSecondary,
                                          showDot: false,
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        cred.username,
                                        style: LockrText.mono(
                                          fontSize: 12,
                                          color: LockrColors.textSecondary,
                                        ),
                                      ),
                                      ...widget.tags.map(
                                        (t) => Text(
                                          '#${t.name}',
                                          style: LockrText.mono(
                                            fontSize: 11,
                                            color: LockrColors.textMuted,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),

                        // Right: Primary Copy CTA + Unified Recessed Action Capsule
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            InkWell(
                              onTap: _copyPassword,
                              borderRadius: BorderRadius.circular(999),
                              child: Container(
                                height: 36,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 15,
                                ),
                                decoration: BoxDecoration(
                                  gradient: LockrColors.orangeButtonGradient,
                                  borderRadius: BorderRadius.circular(999),
                                  boxShadow: [
                                    BoxShadow(
                                      color: LockrColors.orange
                                          .withValues(alpha: 0.24),
                                      blurRadius: 10,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      passwordCopied
                                          ? Icons.check_rounded
                                          : Icons.copy_rounded,
                                      size: 14,
                                      color: LockrColors.warmStoneDark,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      passwordCopied
                                          ? 'Copied'
                                          : 'Copy Password',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: LockrColors.warmStoneDark,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Container(
                              height: 36,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 4),
                              decoration: BoxDecoration(
                                color: LockrColors.surfaceSubtle,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: LockrColors.border),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _CapsuleIconAction(
                                    tooltip: cred.isFavorite
                                        ? 'Unpin Favorite'
                                        : 'Pin to Favorites',
                                    icon: cred.isFavorite
                                        ? Icons.star_rounded
                                        : Icons.star_outline_rounded,
                                    color: cred.isFavorite
                                        ? LockrColors.orangeLight
                                        : LockrColors.textSecondary,
                                    onTap: repo == null
                                        ? null
                                        : () => repo.toggleFavorite(cred),
                                  ),
                                  _CapsuleIconAction(
                                    tooltip: 'Edit account',
                                    icon: Icons.edit_outlined,
                                    onTap: widget.onEdit,
                                  ),
                                  _CapsuleIconAction(
                                    tooltip: cred.isArchived
                                        ? 'Restore from Archive'
                                        : 'Archive account',
                                    icon: cred.isArchived
                                        ? Icons.unarchive_outlined
                                        : Icons.archive_outlined,
                                    onTap: repo == null
                                        ? null
                                        : () => repo.toggleArchive(cred),
                                  ),
                                  Container(
                                    width: 1,
                                    height: 16,
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                    ),
                                    color: LockrColors.border,
                                  ),
                                  _CapsuleIconAction(
                                    tooltip: 'Delete account',
                                    icon: Icons.delete_outline_rounded,
                                    color: LockrColors.statusDanger,
                                    onTap: widget.onDelete,
                                  ),
                                ],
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
          ),
          const SizedBox(height: 16),

          // 2. Credentials Card (Clean Borderless Hairline-Separated Rows)
          Container(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 8),
            decoration: _cardDecoration(),
            child: Column(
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
                            'Credentials',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: LockrColors.pureWhite,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Encrypted at rest with AES-256-GCM',
                            style: TextStyle(
                              fontSize: 12,
                              color: LockrColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const _DotPill(
                      label: 'LOCAL VAULT',
                      color: LockrColors.statusSafe,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Divider(
                  height: 1,
                  color: LockrColors.border.withValues(alpha: 0.6),
                ),

                _RecessedFieldTile(
                  icon: Icons.person_outline_rounded,
                  label: 'Username / Email',
                  value: cred.username,
                  isMono: true,
                  trailing: _FieldPillButton(
                    icon: _recentlyCopiedKey == 'username'
                        ? Icons.check_rounded
                        : Icons.copy_rounded,
                    label:
                        _recentlyCopiedKey == 'username' ? 'Copied' : 'Copy',
                    accentColor: _recentlyCopiedKey == 'username'
                        ? LockrColors.statusSafe
                        : null,
                    onTap: () => _copySecret(
                      cred.username,
                      label: 'Username',
                      feedbackKey: 'username',
                    ),
                  ),
                ),
                Divider(
                  height: 1,
                  color: LockrColors.border.withValues(alpha: 0.55),
                ),

                _RecessedFieldTile(
                  icon: Icons.key_outlined,
                  label: 'Password',
                  value: _passwordRevealed
                      ? (_decryptedPassword ?? '')
                      : '••••••••••••••••',
                  isMono: true,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_loadingSecrets)
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10),
                          child: SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: LockrColors.orangeLight,
                            ),
                          ),
                        )
                      else
                        _FieldPillButton(
                          icon: _passwordRevealed
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          label: _passwordRevealed ? 'Hide' : 'Reveal',
                          onTap: _toggleRevealPassword,
                        ),
                      const SizedBox(width: 6),
                      _FieldPillButton(
                        icon: passwordCopied
                            ? Icons.check_rounded
                            : Icons.copy_rounded,
                        label: passwordCopied ? 'Copied' : 'Copy',
                        accentColor: passwordCopied
                            ? LockrColors.statusSafe
                            : LockrColors.orangeLight,
                        onTap: _copyPassword,
                      ),
                    ],
                  ),
                ),

                if (cred.websiteUrl != null &&
                    cred.websiteUrl!.isNotEmpty) ...[
                  Divider(
                    height: 1,
                    color: LockrColors.border.withValues(alpha: 0.55),
                  ),
                  _RecessedFieldTile(
                    icon: Icons.language_rounded,
                    label: 'Website URL',
                    value: cred.websiteUrl!,
                    isMono: true,
                    trailing: _FieldPillButton(
                      icon: _recentlyCopiedKey == 'url'
                          ? Icons.check_rounded
                          : Icons.copy_rounded,
                      label: _recentlyCopiedKey == 'url' ? 'Copied' : 'Copy',
                      accentColor: _recentlyCopiedKey == 'url'
                          ? LockrColors.statusSafe
                          : null,
                      onTap: () => _copySecret(
                        cred.websiteUrl!,
                        label: 'Website URL',
                        feedbackKey: 'url',
                      ),
                    ),
                  ),
                ],
                Divider(
                  height: 1,
                  color: LockrColors.border.withValues(alpha: 0.55),
                ),

                // 2FA Protection Toggle Row
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Row(
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        size: 18,
                        color: cred.has2faEnabled
                            ? LockrColors.statusSafe
                            : LockrColors.textSecondary,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Two-Factor Authentication (2FA)',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: LockrColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: cred.has2faEnabled
                                        ? LockrColors.statusSafe
                                        : LockrColors.orangeLight,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  cred.has2faEnabled
                                      ? 'Protected with 2FA'
                                      : 'Not enabled yet — recommended',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: cred.has2faEnabled
                                        ? LockrColors.statusSafe
                                        : LockrColors.orangeLight,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Switch.adaptive(
                        value: cred.has2faEnabled,
                        activeTrackColor: LockrColors.orange,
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
          const SizedBox(height: 16),

          // 3. Password Health Card (Sleek Bar + Balanced Metadata & Right-Aligned Action)
          Container(
            padding: const EdgeInsets.all(22),
            decoration: _cardDecoration(),
            child: Column(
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
                            'Password Health',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: LockrColors.pureWhite,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Offline entropy & reuse analysis',
                            style: TextStyle(
                              fontSize: 12,
                              color: LockrColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _DotPill(
                      label: '$strengthLabel · $score/100',
                      color: strengthColor,
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Sleek Full-Width Capsule Progress Bar
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: (score / 100.0).clamp(0.04, 1.0),
                    minHeight: 6,
                    backgroundColor: LockrColors.border.withValues(alpha: 0.75),
                    color: strengthColor,
                  ),
                ),
                const SizedBox(height: 14),

                // Balanced Metadata Strip (Left) + Right-Aligned Rotate Action
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Wrap(
                      spacing: 16,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.schedule_rounded,
                              size: 14,
                              color: isAged
                                  ? LockrColors.orangeLight
                                  : LockrColors.textMuted,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              daysOld == 0
                                  ? 'Updated today'
                                  : 'Updated ${daysOld}d ago',
                              style: TextStyle(
                                fontSize: 12,
                                color: isAged
                                    ? LockrColors.orangeLight
                                    : LockrColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              widget.isReused
                                  ? Icons.warning_amber_rounded
                                  : Icons.check_circle_outline_rounded,
                              size: 14,
                              color: widget.isReused
                                  ? LockrColors.statusDanger
                                  : LockrColors.statusSafe,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              widget.isReused
                                  ? 'Reused in another login'
                                  : 'Unique password',
                              style: TextStyle(
                                fontSize: 12,
                                color: widget.isReused
                                    ? LockrColors.statusDanger
                                    : LockrColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (needsRotation)
                      InkWell(
                        onTap: widget.onEdit,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            gradient: LockrColors.orangeButtonGradient,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.refresh_rounded,
                                size: 13.5,
                                color: LockrColors.warmStoneDark,
                              ),
                              SizedBox(width: 5),
                              Text(
                                'Rotate Password',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: LockrColors.warmStoneDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),

          // 4. Encrypted Notes Card (if present)
          if (_decryptedNotes != null && _decryptedNotes!.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(22),
              decoration: _cardDecoration(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Encrypted Notes',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: LockrColors.pureWhite,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: LockrColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: LockrColors.border),
                    ),
                    child: SelectableText(
                      _decryptedNotes!,
                      style: const TextStyle(
                        fontSize: 13,
                        color: LockrColors.textPrimary,
                        height: 1.55,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // 5. Collapsible Password History (Clean Hairline Rows + Pill Actions)
          if (repo != null) ...[
            const SizedBox(height: 16),
            StreamBuilder<List<PasswordHistory>>(
              stream: repo.watchPasswordHistory(cred.id),
              builder: (context, snap) {
                final history = snap.data ?? const <PasswordHistory>[];
                return Container(
                  decoration: _cardDecoration(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InkWell(
                        onTap: () => setState(
                          () => _historyExpanded = !_historyExpanded,
                        ),
                        borderRadius: BorderRadius.circular(14),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 22,
                            vertical: 18,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Password History',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: LockrColors.pureWhite,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      history.isEmpty
                                          ? 'Stores up to 5 previous encrypted passwords'
                                          : '${history.length} of 5 rotated passwords stored encrypted',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: LockrColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: LockrColors.surfaceElevated,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: LockrColors.border),
                                ),
                                child: Text(
                                  '${history.length}/5',
                                  style: LockrText.mono(
                                    fontSize: 10,
                                    color: LockrColors.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Icon(
                                _historyExpanded
                                    ? Icons.expand_less_rounded
                                    : Icons.expand_more_rounded,
                                size: 20,
                                color: LockrColors.textSecondary,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_historyExpanded) ...[
                        Divider(
                          height: 1,
                          indent: 22,
                          endIndent: 22,
                          color: LockrColors.border.withValues(alpha: 0.6),
                        ),
                        if (history.isEmpty)
                          const Padding(
                            padding: EdgeInsets.fromLTRB(22, 16, 22, 20),
                            child: Text(
                              'No previous passwords recorded yet. Updating this password automatically saves up to 5 encrypted versions.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: LockrColors.textSecondary,
                                height: 1.45,
                              ),
                            ),
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.fromLTRB(22, 4, 22, 10),
                            child: Column(
                              children: history.asMap().entries.map((entryMap) {
                                final idx = entryMap.key;
                                final entry = entryMap.value;
                                final clear = _revealedHistory[entry.id];
                                final histCopied =
                                    _recentlyCopiedKey == 'hist-${entry.id}';
                                return Column(
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 13,
                                      ),
                                      child: Row(
                                        children: [
                                          SizedBox(
                                            width: 24,
                                            child: Text(
                                              '#${idx + 1}',
                                              style: LockrText.mono(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: LockrColors.textMuted,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                SelectableText(
                                                  clear ?? '••••••••••••',
                                                  style: LockrText.mono(
                                                    fontSize: 13.5,
                                                    color:
                                                        LockrColors.pureWhite,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  _formatDate(entry.changedAt),
                                                  style: LockrText.mono(
                                                    fontSize: 10.5,
                                                    color: LockrColors
                                                        .textSecondary,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          _FieldPillButton(
                                            icon: clear != null
                                                ? Icons.visibility_off_outlined
                                                : Icons.visibility_outlined,
                                            label: clear != null
                                                ? 'Hide'
                                                : 'Reveal',
                                            onTap: () =>
                                                _toggleHistoryReveal(entry),
                                          ),
                                          const SizedBox(width: 6),
                                          _FieldPillButton(
                                            icon: histCopied
                                                ? Icons.check_rounded
                                                : Icons.copy_rounded,
                                            label: histCopied
                                                ? 'Copied'
                                                : 'Copy',
                                            accentColor: histCopied
                                                ? LockrColors.statusSafe
                                                : null,
                                            onTap: () async {
                                              final val = clear ??
                                                  await repo
                                                      .decryptHistoryPassword(
                                                          entry);
                                              await _copySecret(
                                                val,
                                                label: 'Previous Password',
                                                feedbackKey: 'hist-${entry.id}',
                                              );
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (idx < history.length - 1)
                                      Divider(
                                        height: 1,
                                        color: LockrColors.border
                                            .withValues(alpha: 0.55),
                                      ),
                                  ],
                                );
                              }).toList(),
                            ),
                          ),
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

class _RecessedFieldTile extends StatelessWidget {
  const _RecessedFieldTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.trailing,
    this.isMono = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final Widget trailing;
  final bool isMono;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Icon(icon, size: 18, color: LockrColors.textSecondary),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: LockrColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 3),
                SelectableText(
                  value,
                  style: isMono
                      ? LockrText.mono(
                          fontSize: 14,
                          color: LockrColors.pureWhite,
                        )
                      : const TextStyle(
                          fontSize: 14,
                          color: LockrColors.pureWhite,
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          trailing,
        ],
      ),
    );
  }
}

class _FieldPillButton extends StatelessWidget {
  const _FieldPillButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.accentColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final fg = accentColor ?? LockrColors.textPrimary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: accentColor != null
              ? accentColor!.withValues(alpha: 0.12)
              : LockrColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: accentColor != null
                ? accentColor!.withValues(alpha: 0.3)
                : LockrColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13.5, color: fg),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SquareActionButton extends StatelessWidget {
  const _SquareActionButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: LockrColors.surfaceElevated,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: LockrColors.border),
          ),
          child: Icon(
            icon,
            size: 16,
            color: LockrColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _DotPill extends StatelessWidget {
  const _DotPill({
    required this.label,
    required this.color,
    this.showDot = true,
  });

  final String label;
  final Color color;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: LockrText.mono(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _CapsuleIconAction extends StatelessWidget {
  const _CapsuleIconAction({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.color,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: SizedBox(
          width: 32,
          height: 30,
          child: Icon(
            icon,
            size: 16,
            color: color ?? LockrColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
