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

    const totalTicks = 24;
    final activeTicks =
        ((score / 100.0) * totalTicks).round().clamp(0, totalTicks);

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
          // 1. Hero Identity Card with subtle warm sunset ambient wash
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
                            center: const Alignment(0.95, -0.9),
                            radius: 1.35,
                            colors: [
                              LockrColors.orange.withValues(alpha: 0.22),
                              LockrColors.orangeDeep.withValues(alpha: 0.08),
                              Colors.transparent,
                            ],
                            stops: const [0.0, 0.42, 1.0],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (widget.showBackButton) ...[
                              _SquareActionButton(
                                tooltip: 'Back to Vault',
                                icon: Icons.arrow_back_rounded,
                                onTap: widget.onBack,
                              ),
                              const SizedBox(width: 12),
                            ],
                            // Radiant Orange Monogram Badge
                            Container(
                              width: 48,
                              height: 48,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                gradient: LockrColors.orangeGradient,
                                borderRadius: BorderRadius.circular(13),
                                boxShadow: [
                                  BoxShadow(
                                    color: LockrColors.orange
                                        .withValues(alpha: 0.28),
                                    blurRadius: 14,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Text(
                                initials,
                                style: LockrText.mono(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: LockrColors.warmStoneDark,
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
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.w700,
                                            color: LockrColors.pureWhite,
                                            letterSpacing: -0.3,
                                          ),
                                        ),
                                      ),
                                      if (cred.isArchived) ...[
                                        const SizedBox(width: 8),
                                        const _DotPill(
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
                                        _DotPill(
                                          label: widget.categoryName!,
                                          color: LockrColors.orangeLight,
                                          showDot: false,
                                        ),
                                      ...widget.tags.map(
                                        (t) => _DotPill(
                                          label: '#${t.name}',
                                          color: LockrColors.textSecondary,
                                          showDot: false,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            // Crisp Action Buttons
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                _SquareActionButton(
                                  tooltip: cred.isFavorite
                                      ? 'Unpin Favorite'
                                      : 'Pin to Favorites',
                                  icon: cred.isFavorite
                                      ? Icons.star_rounded
                                      : Icons.star_outline_rounded,
                                  iconColor: cred.isFavorite
                                      ? LockrColors.orangeLight
                                      : LockrColors.textSecondary,
                                  active: cred.isFavorite,
                                  onTap: repo == null
                                      ? null
                                      : () => repo.toggleFavorite(cred),
                                ),
                                _SquareActionButton(
                                  tooltip: 'Edit account',
                                  icon: Icons.edit_outlined,
                                  onTap: widget.onEdit,
                                ),
                                _SquareActionButton(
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
                                _SquareActionButton(
                                  tooltip: 'Delete account',
                                  icon: Icons.delete_outline_rounded,
                                  iconColor: LockrColors.statusDanger,
                                  onTap: widget.onDelete,
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        // Hero Quick Action Strip
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            InkWell(
                              onTap: _copyPassword,
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                height: 38,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 15,
                                ),
                                decoration: BoxDecoration(
                                  gradient: LockrColors.orangeButtonGradient,
                                  borderRadius: BorderRadius.circular(10),
                                  boxShadow: [
                                    BoxShadow(
                                      color: LockrColors.orange
                                          .withValues(alpha: 0.25),
                                      blurRadius: 10,
                                      offset: const Offset(0, 3),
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
                                      size: 15,
                                      color: LockrColors.warmStoneDark,
                                    ),
                                    const SizedBox(width: 7),
                                    Text(
                                      passwordCopied
                                          ? 'Password Copied'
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
                            InkWell(
                              onTap: () => _copySecret(
                                cred.username,
                                label: 'Username',
                                feedbackKey: 'username',
                              ),
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                height: 38,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 13,
                                ),
                                decoration: BoxDecoration(
                                  color: LockrColors.pureWhite
                                      .withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: LockrColors.pureWhite
                                        .withValues(alpha: 0.09),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _recentlyCopiedKey == 'username'
                                          ? Icons.check_rounded
                                          : Icons.person_outline_rounded,
                                      size: 15,
                                      color: _recentlyCopiedKey == 'username'
                                          ? LockrColors.statusSafe
                                          : LockrColors.textPrimary,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      _recentlyCopiedKey == 'username'
                                          ? 'Username Copied'
                                          : 'Copy Username',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                        color: LockrColors.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            InkWell(
                              onTap: _toggleRevealPassword,
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                height: 38,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 13,
                                ),
                                decoration: BoxDecoration(
                                  color: LockrColors.pureWhite
                                      .withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: LockrColors.pureWhite
                                        .withValues(alpha: 0.09),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _passwordRevealed
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                      size: 15,
                                      color: LockrColors.textPrimary,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      _passwordRevealed ? 'Hide' : 'Reveal',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                        color: LockrColors.textPrimary,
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
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // 2. Credentials & Security Fields Card
          Container(
            padding: const EdgeInsets.all(22),
            decoration: _cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Column(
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
                  ],
                ),
                const SizedBox(height: 16),

                _RecessedFieldTile(
                  icon: Icons.person_outline_rounded,
                  label: 'USERNAME / EMAIL',
                  value: cred.username,
                  isMono: true,
                  trailing: _SquareActionButton(
                    tooltip: 'Copy username',
                    icon: _recentlyCopiedKey == 'username'
                        ? Icons.check_rounded
                        : Icons.copy_rounded,
                    iconColor: _recentlyCopiedKey == 'username'
                        ? LockrColors.statusSafe
                        : LockrColors.textSecondary,
                    onTap: () => _copySecret(
                      cred.username,
                      label: 'Username',
                      feedbackKey: 'username',
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                _RecessedFieldTile(
                  icon: Icons.key_outlined,
                  label: 'PASSWORD',
                  value: _passwordRevealed
                      ? (_decryptedPassword ?? '')
                      : '••••••••••••••••',
                  isMono: true,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_loadingSecrets)
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: LockrColors.orangeLight,
                            ),
                          ),
                        )
                      else
                        _SquareActionButton(
                          tooltip: _passwordRevealed
                              ? 'Hide password'
                              : 'Reveal password',
                          icon: _passwordRevealed
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          onTap: _toggleRevealPassword,
                        ),
                      const SizedBox(width: 6),
                      _SquareActionButton(
                        tooltip: 'Copy password (auto-clears)',
                        icon: passwordCopied
                            ? Icons.check_rounded
                            : Icons.copy_rounded,
                        iconColor: passwordCopied
                            ? LockrColors.statusSafe
                            : LockrColors.orangeLight,
                        onTap: _copyPassword,
                      ),
                    ],
                  ),
                ),

                if (cred.websiteUrl != null &&
                    cred.websiteUrl!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _RecessedFieldTile(
                    icon: Icons.language_rounded,
                    label: 'WEBSITE URL',
                    value: cred.websiteUrl!,
                    isMono: true,
                    trailing: _SquareActionButton(
                      tooltip: 'Copy URL',
                      icon: _recentlyCopiedKey == 'url'
                          ? Icons.check_rounded
                          : Icons.copy_rounded,
                      iconColor: _recentlyCopiedKey == 'url'
                          ? LockrColors.statusSafe
                          : LockrColors.textSecondary,
                      onTap: () => _copySecret(
                        cred.websiteUrl!,
                        label: 'Website URL',
                        feedbackKey: 'url',
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),

                // 2FA Protection Toggle Row
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: LockrColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: LockrColors.border),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: cred.has2faEnabled
                              ? LockrColors.statusSafe.withValues(alpha: 0.14)
                              : LockrColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: cred.has2faEnabled
                                ? LockrColors.statusSafe.withValues(alpha: 0.3)
                                : LockrColors.border,
                          ),
                        ),
                        child: Icon(
                          Icons.verified_user_outlined,
                          size: 16,
                          color: cred.has2faEnabled
                              ? LockrColors.statusSafe
                              : LockrColors.orangeLight,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'TWO-FACTOR AUTHENTICATION (2FA)',
                              style: LockrText.mono(
                                fontSize: 9.5,
                                color: LockrColors.textMuted,
                                letterSpacing: 0.9,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              cred.has2faEnabled
                                  ? 'Protected with 2FA'
                                  : 'Not enabled yet — recommended',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: cred.has2faEnabled
                                    ? LockrColors.statusSafe
                                    : LockrColors.orangeLight,
                              ),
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

          // 3. Password Health Card (24-Tick Precision Meter matching Dashboard)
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
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: LockrColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: LockrColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 18,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: List.generate(totalTicks, (i) {
                            final lit = i < activeTicks;
                            return Expanded(
                              child: Container(
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 1.5),
                                decoration: BoxDecoration(
                                  color: lit
                                      ? strengthColor
                                      : LockrColors.border
                                          .withValues(alpha: 0.85),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _DotPill(
                            label: daysOld == 0
                                ? 'Updated today'
                                : 'Updated ${daysOld}d ago',
                            color: isAged
                                ? LockrColors.orangeLight
                                : LockrColors.textSecondary,
                            showDot: isAged,
                          ),
                          if (widget.isReused)
                            const _DotPill(
                              label: 'Reused password',
                              color: LockrColors.statusDanger,
                            ),
                          if (score < 50 || widget.isReused || isAged)
                            InkWell(
                              onTap: widget.onEdit,
                              borderRadius: BorderRadius.circular(999),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  gradient: LockrColors.orangeButtonGradient,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: const Text(
                                  'Rotate Password ›',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: LockrColors.warmStoneDark,
                                  ),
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

          // 5. Collapsible Password History (Last 5)
          if (repo != null) ...[
            const SizedBox(height: 16),
            StreamBuilder<List<PasswordHistory>>(
              stream: repo.watchPasswordHistory(cred.id),
              builder: (context, snap) {
                final history = snap.data ?? const <PasswordHistory>[];
                return Container(
                  decoration: _cardDecoration(),
                  child: Column(
                    children: [
                      InkWell(
                        onTap: () => setState(
                          () => _historyExpanded = !_historyExpanded,
                        ),
                        borderRadius: BorderRadius.circular(14),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 22,
                            vertical: 16,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.history_rounded,
                                size: 17,
                                color: LockrColors.orangeLight,
                              ),
                              const SizedBox(width: 10),
                              const Text(
                                'Password History',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: LockrColors.pureWhite,
                                ),
                              ),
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
                                  '${history.length}/5',
                                  style: LockrText.mono(
                                    fontSize: 10,
                                    color: LockrColors.textSecondary,
                                  ),
                                ),
                              ),
                              const Spacer(),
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
                        const Divider(height: 1),
                        if (history.isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(20),
                            child: Text(
                              'No previous passwords recorded yet. Updating this password automatically stores up to 5 encrypted versions.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: LockrColors.textSecondary,
                                height: 1.45,
                              ),
                            ),
                          )
                        else
                          Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              children: history.asMap().entries.map((entryMap) {
                                final idx = entryMap.key;
                                final entry = entryMap.value;
                                final clear = _revealedHistory[entry.id];
                                final histCopied =
                                    _recentlyCopiedKey == 'hist-${entry.id}';
                                return Padding(
                                  padding: EdgeInsets.only(
                                    bottom: idx < history.length - 1 ? 8 : 0,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: LockrColors.surfaceSubtle,
                                      borderRadius: BorderRadius.circular(10),
                                      border:
                                          Border.all(color: LockrColors.border),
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
                                                style: LockrText.mono(
                                                  fontSize: 12.5,
                                                  color: LockrColors.pureWhite,
                                                ),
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
                                        _SquareActionButton(
                                          tooltip:
                                              clear != null ? 'Hide' : 'Reveal',
                                          icon: clear != null
                                              ? Icons.visibility_off_outlined
                                              : Icons.visibility_outlined,
                                          onTap: () =>
                                              _toggleHistoryReveal(entry),
                                        ),
                                        const SizedBox(width: 6),
                                        _SquareActionButton(
                                          tooltip: 'Copy previous password',
                                          icon: histCopied
                                              ? Icons.check_rounded
                                              : Icons.copy_rounded,
                                          iconColor: histCopied
                                              ? LockrColors.statusSafe
                                              : LockrColors.textSecondary,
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: LockrColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: LockrColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: LockrColors.surfaceElevated,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: LockrColors.border),
            ),
            child: Icon(icon, size: 16, color: LockrColors.orangeLight),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: LockrText.mono(
                    fontSize: 9.5,
                    color: LockrColors.textMuted,
                    letterSpacing: 0.9,
                  ),
                ),
                const SizedBox(height: 3),
                SelectableText(
                  value,
                  style: isMono
                      ? LockrText.mono(
                          fontSize: 13.5,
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
          const SizedBox(width: 8),
          trailing,
        ],
      ),
    );
  }
}

class _SquareActionButton extends StatelessWidget {
  const _SquareActionButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.iconColor,
    this.active = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onTap;
  final Color? iconColor;
  final bool active;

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
            color: active
                ? LockrColors.orange.withValues(alpha: 0.14)
                : LockrColors.surfaceElevated,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: active
                  ? LockrColors.orange.withValues(alpha: 0.35)
                  : LockrColors.border,
            ),
          ),
          child: Icon(
            icon,
            size: 16,
            color: iconColor ?? LockrColors.textSecondary,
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
