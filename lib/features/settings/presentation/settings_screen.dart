import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/security/vault_session_controller.dart';
import '../../../core/theme/lockr_theme.dart';
import '../data/backup_service.dart';

enum _SettingsSection { security, backup, about }

/// Authentic desktop/mobile Settings experience in Lockr's Black & Sunset Orange
/// Finovo design with left section navigation rail, segmented controls, and
/// matte-obsidian modals for Master Password, `.lockr` Backup/Restore, and CSV Import.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  _SettingsSection _section = _SettingsSection.security;
  String? _statusMessage;
  bool _statusIsError = false;
  bool _busy = false;

  void _showStatus(String message, {bool isError = false}) {
    if (!mounted) return;
    setState(() {
      _statusMessage = message;
      _statusIsError = isError;
    });
  }

  BoxDecoration _cardDecoration() => BoxDecoration(
        color: LockrColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: LockrColors.border),
      );

  InputDecoration _modalFieldDecoration(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 13, color: LockrColors.textMuted),
        filled: true,
        fillColor: LockrColors.surfaceSubtle,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: LockrColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: LockrColors.orange, width: 1.2),
        ),
      );

  Future<void> _openChangeMasterPasswordDialog() async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? dialogError;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => _SettingsModalShell(
          title: 'Change Master Password',
          subtitle: 'Re-wraps your Vault Key with a fresh Argon2id salt',
          onClose: saving ? null : () => Navigator.of(ctx).pop(),
          body: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _FieldLabel('Current Master Password'),
              TextField(
                controller: currentCtrl,
                obscureText: true,
                style: LockrText.mono(fontSize: 13, color: LockrColors.pureWhite),
                decoration: _modalFieldDecoration('Enter current password'),
              ),
              const SizedBox(height: 14),
              const _FieldLabel('New Master Password (8+ chars)'),
              TextField(
                controller: newCtrl,
                obscureText: true,
                style: LockrText.mono(fontSize: 13, color: LockrColors.pureWhite),
                decoration: _modalFieldDecoration('Enter new password'),
              ),
              const SizedBox(height: 14),
              const _FieldLabel('Confirm New Master Password'),
              TextField(
                controller: confirmCtrl,
                obscureText: true,
                style: LockrText.mono(fontSize: 13, color: LockrColors.pureWhite),
                decoration: _modalFieldDecoration('Re-enter new password'),
              ),
              if (dialogError != null) ...[
                const SizedBox(height: 12),
                Text(
                  dialogError!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: LockrColors.statusDanger,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            _SecondaryPillBtn(
              label: 'Cancel',
              onTap: saving ? null : () => Navigator.of(ctx).pop(),
            ),
            const SizedBox(width: 10),
            _PrimaryOrangePillBtn(
              label: saving ? 'Updating...' : 'Update Password',
              onTap: saving
                  ? null
                  : () async {
                      if (newCtrl.text.length < 8) {
                        setModalState(() => dialogError =
                            'New password must be at least 8 characters.');
                        return;
                      }
                      if (newCtrl.text != confirmCtrl.text) {
                        setModalState(() =>
                            dialogError = 'New passwords do not match.');
                        return;
                      }
                      setModalState(() {
                        saving = true;
                        dialogError = null;
                      });
                      final err = await ref
                          .read(vaultSessionProvider.notifier)
                          .changeMasterPassword(
                            currentPassword: currentCtrl.text,
                            newPassword: newCtrl.text,
                          );
                      if (err != null) {
                        setModalState(() {
                          saving = false;
                          dialogError = err;
                        });
                      } else {
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        _showStatus(
                          'Master Password updated and Vault Key re-wrapped.',
                        );
                      }
                    },
            ),
          ],
        ),
      ),
    );
    currentCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();
  }

  Future<void> _openExportBackupDialog(BackupService backup) async {
    final passCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? dialogError;

    final passphrase = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => _SettingsModalShell(
          title: 'Export Encrypted Backup',
          subtitle: 'Portable Argon2id + AES-256-GCM .lockr archive',
          onClose: () => Navigator.of(ctx).pop(),
          body: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _FieldLabel('Backup Passphrase (8+ chars)'),
              TextField(
                controller: passCtrl,
                obscureText: true,
                style: LockrText.mono(fontSize: 13, color: LockrColors.pureWhite),
                decoration: _modalFieldDecoration('Choose a strong passphrase'),
              ),
              const SizedBox(height: 14),
              const _FieldLabel('Confirm Backup Passphrase'),
              TextField(
                controller: confirmCtrl,
                obscureText: true,
                style: LockrText.mono(fontSize: 13, color: LockrColors.pureWhite),
                decoration: _modalFieldDecoration('Re-enter passphrase'),
              ),
              if (dialogError != null) ...[
                const SizedBox(height: 10),
                Text(
                  dialogError!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: LockrColors.statusDanger,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            _SecondaryPillBtn(
              label: 'Cancel',
              onTap: () => Navigator.of(ctx).pop(),
            ),
            const SizedBox(width: 10),
            _PrimaryOrangePillBtn(
              label: 'Export .lockr',
              onTap: () {
                if (passCtrl.text.length < 8) {
                  setModalState(() =>
                      dialogError = 'Use at least 8 characters for backup.');
                  return;
                }
                if (passCtrl.text != confirmCtrl.text) {
                  setModalState(
                      () => dialogError = 'Backup passphrases do not match.');
                  return;
                }
                Navigator.of(ctx).pop(passCtrl.text);
              },
            ),
          ],
        ),
      ),
    );
    passCtrl.dispose();
    confirmCtrl.dispose();
    if (passphrase == null) return;

    setState(() => _busy = true);
    try {
      final result = await backup.exportEncryptedBackup(
        backupPassphrase: passphrase,
      );
      _showStatus(
        'Exported ${result.credentialCount} accounts to ${result.filePath}',
      );
    } catch (e) {
      _showStatus('Export failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openRestoreBackupDialog(BackupService backup) async {
    final pathCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    var mode = RestoreMode.merge;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => _SettingsModalShell(
          title: 'Restore .lockr Backup',
          subtitle: 'Merge into current vault or replace all existing items',
          onClose: () => Navigator.of(ctx).pop(false),
          body: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _FieldLabel('Backup File Path'),
              TextField(
                controller: pathCtrl,
                style: LockrText.mono(fontSize: 12, color: LockrColors.pureWhite),
                decoration: _modalFieldDecoration(
                  r'C:\Users\...\Documents\Lockr_Backups\....lockr',
                ),
              ),
              const SizedBox(height: 14),
              const _FieldLabel('Backup Passphrase'),
              TextField(
                controller: passCtrl,
                obscureText: true,
                style: LockrText.mono(fontSize: 13, color: LockrColors.pureWhite),
                decoration: _modalFieldDecoration('Enter backup passphrase'),
              ),
              const SizedBox(height: 16),
              const _FieldLabel('Restore Mode'),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: LockrColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: LockrColors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _SegmentChoice(
                        label: 'Merge with Vault',
                        active: mode == RestoreMode.merge,
                        onTap: () =>
                            setModalState(() => mode = RestoreMode.merge),
                      ),
                    ),
                    Expanded(
                      child: _SegmentChoice(
                        label: 'Replace Vault',
                        active: mode == RestoreMode.replace,
                        onTap: () =>
                            setModalState(() => mode = RestoreMode.replace),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            _SecondaryPillBtn(
              label: 'Cancel',
              onTap: () => Navigator.of(ctx).pop(false),
            ),
            const SizedBox(width: 10),
            _PrimaryOrangePillBtn(
              label: 'Restore Backup',
              onTap: () => Navigator.of(ctx).pop(true),
            ),
          ],
        ),
      ),
    );

    final path = pathCtrl.text.trim().replaceAll('"', '');
    final pass = passCtrl.text;
    pathCtrl.dispose();
    passCtrl.dispose();
    if (confirmed != true || path.isEmpty || pass.isEmpty) return;

    setState(() => _busy = true);
    try {
      final result = await backup.restoreEncryptedBackup(
        filePath: path,
        backupPassphrase: pass,
        mode: mode,
      );
      _showStatus(
        'Backup restored (${mode.name}): ${result.importedCount} imported, ${result.skippedCount} skipped.',
      );
    } catch (e) {
      _showStatus('Restore failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openCsvImportDialog(BackupService backup) async {
    final pathCtrl = TextEditingController();
    final pasteCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => _SettingsModalShell(
        title: 'Import from CSV',
        subtitle:
            'Supports Chrome, Bitwarden, and generic CSV (name, url, username, password, notes)',
        maxWidth: 500,
        onClose: () => Navigator.of(ctx).pop(false),
        body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _FieldLabel('CSV File Path (optional)'),
            TextField(
              controller: pathCtrl,
              style: LockrText.mono(fontSize: 12, color: LockrColors.pureWhite),
              decoration: _modalFieldDecoration(
                r'C:\Users\...\Downloads\passwords.csv',
              ),
            ),
            const SizedBox(height: 14),
            const _FieldLabel('Or Paste CSV Text Directly'),
            TextField(
              controller: pasteCtrl,
              maxLines: 4,
              style:
                  LockrText.mono(fontSize: 11.5, color: LockrColors.pureWhite),
              decoration: _modalFieldDecoration(
                'name,url,username,password,note\n...',
              ),
            ),
          ],
        ),
        actions: [
          _SecondaryPillBtn(
            label: 'Cancel',
            onTap: () => Navigator.of(ctx).pop(false),
          ),
          const SizedBox(width: 10),
          _PrimaryOrangePillBtn(
            label: 'Import CSV',
            onTap: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );

    final path = pathCtrl.text.trim().replaceAll('"', '');
    final pasted = pasteCtrl.text.trim();
    pathCtrl.dispose();
    pasteCtrl.dispose();
    if (confirmed != true) return;

    setState(() => _busy = true);
    try {
      String content = pasted;
      if (path.isNotEmpty) {
        content = await File(path).readAsString();
      }
      if (content.isEmpty) {
        _showStatus('Provide a CSV file path or paste CSV text.', isError: true);
        return;
      }
      final result = await backup.importCsvContent(content);
      _showStatus(
        'CSV imported: ${result.importedCount} accounts added, ${result.skippedCount} skipped.',
      );
    } catch (e) {
      _showStatus('CSV import failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(vaultSessionProvider);
    final header = session.header;
    final notifier = ref.read(vaultSessionProvider.notifier);
    final backup = ref.watch(backupServiceProvider);
    final isDesktop = MediaQuery.sizeOf(context).width >= 880;

    final navItems = [
      (
        section: _SettingsSection.security,
        icon: Icons.shield_outlined,
        title: 'Security & Lock',
        subtitle: 'Timeouts, biometrics & password',
      ),
      (
        section: _SettingsSection.backup,
        icon: Icons.cloud_sync_outlined,
        title: 'Backup & Import',
        subtitle: 'Encrypted .lockr & CSV import',
      ),
      (
        section: _SettingsSection.about,
        icon: Icons.verified_user_outlined,
        title: 'About & Crypto',
        subtitle: 'Zero-knowledge specifications',
      ),
    ];

    final activePane = switch (_section) {
      _SettingsSection.security => _buildSecurityPane(
          session: session,
          autoLockMinutes: header?.autoLockMinutes ?? 5,
          clipboardClearSeconds: header?.clipboardClearSeconds ?? 30,
          biometricsEnabled: header?.biometricsEnabled ?? false,
          notifier: notifier,
        ),
      _SettingsSection.backup => _buildBackupPane(backup),
      _SettingsSection.about => _buildAboutPane(),
    };

    return Padding(
      padding: EdgeInsets.fromLTRB(
        isDesktop ? 28 : 16,
        22,
        isDesktop ? 28 : 16,
        isDesktop ? 22 : 12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Unified Single-Row Top Header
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
                    'Settings',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: LockrColors.pureWhite,
                      letterSpacing: -0.4,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Manage vault protection, encrypted backups, and security preferences',
                    style: TextStyle(
                      fontSize: 12,
                      color: LockrColors.textSecondary,
                    ),
                  ),
                ],
              ),
              InkWell(
                onTap: () => notifier.lockVault(),
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: LockrColors.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: LockrColors.border),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.lock_outline_rounded,
                        size: 15,
                        color: LockrColors.orangeLight,
                      ),
                      SizedBox(width: 7),
                      Text(
                        'Lock Vault Now',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: LockrColors.pureWhite,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Status Toast Banner (when export/import/password change completes)
          if (_statusMessage != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: (_statusIsError
                        ? LockrColors.statusDanger
                        : LockrColors.statusSafe)
                    .withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: (_statusIsError
                          ? LockrColors.statusDanger
                          : LockrColors.statusSafe)
                      .withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    _statusIsError
                        ? Icons.error_outline_rounded
                        : Icons.check_circle_outline_rounded,
                    size: 17,
                    color: _statusIsError
                        ? LockrColors.statusDanger
                        : LockrColors.statusSafe,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _statusMessage!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: LockrColors.pureWhite,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => setState(() => _statusMessage = null),
                    constraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                    padding: EdgeInsets.zero,
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 15,
                      color: LockrColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Mobile Section Switcher
          if (!isDesktop) ...[
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: LockrColors.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: LockrColors.border),
              ),
              child: Row(
                children: navItems
                    .map(
                      (item) => Expanded(
                        child: _SegmentChoice(
                          label: item.title.split(' ').first,
                          active: _section == item.section,
                          onTap: () => setState(() => _section = item.section),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
            const SizedBox(height: 16),
          ],

          // 2. Real Desktop 2-Column Settings Workspace (250px Nav Rail + Right Content)
          Expanded(
            child: isDesktop
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Left Settings Navigation Rail
                      SizedBox(
                        width: 256,
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: _cardDecoration(),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: navItems.map((item) {
                              final active = _section == item.section;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: InkWell(
                                  onTap: () =>
                                      setState(() => _section = item.section),
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    padding: const EdgeInsets.fromLTRB(
                                      8,
                                      11,
                                      12,
                                      11,
                                    ),
                                    decoration: BoxDecoration(
                                      color: active
                                          ? LockrColors.surfaceElevated
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Row(
                                      children: [
                                        AnimatedContainer(
                                          duration:
                                              const Duration(milliseconds: 150),
                                          width: 3,
                                          height: active ? 22 : 0,
                                          margin:
                                              const EdgeInsets.only(right: 10),
                                          decoration: BoxDecoration(
                                            gradient:
                                                LockrColors.orangeGradient,
                                            borderRadius:
                                                BorderRadius.circular(99),
                                          ),
                                        ),
                                        Icon(
                                          item.icon,
                                          size: 17,
                                          color: active
                                              ? LockrColors.orangeLight
                                              : LockrColors.textSecondary,
                                        ),
                                        const SizedBox(width: 11),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                item.title,
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: active
                                                      ? FontWeight.w600
                                                      : FontWeight.w500,
                                                  color: active
                                                      ? LockrColors.pureWhite
                                                      : LockrColors.textPrimary,
                                                ),
                                              ),
                                              const SizedBox(height: 1),
                                              Text(
                                                item.subtitle,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  color:
                                                      LockrColors.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 20),
                      // Right Focused Settings Content
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.only(bottom: 24),
                          child: Align(
                            alignment: Alignment.topLeft,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 780),
                              child: activePane,
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: activePane,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSecurityPane({
    required VaultSessionState session,
    required int autoLockMinutes,
    required int clipboardClearSeconds,
    required bool biometricsEnabled,
    required VaultSessionController notifier,
  }) {
    const lockOptions = [
      (val: 0, label: 'Min'),
      (val: 1, label: '1m'),
      (val: 5, label: '5m'),
      (val: 15, label: '15m'),
      (val: 30, label: '30m'),
    ];
    const clipOptions = [
      (val: 15, label: '15s'),
      (val: 30, label: '30s'),
      (val: 60, label: '60s'),
      (val: 0, label: 'Off'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Card 1: Session & Protection Preferences
        Container(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 8),
          decoration: _cardDecoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Session & Protection',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: LockrColors.pureWhite,
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                'Control inactivity lockouts and automatic clipboard wiping',
                style: TextStyle(
                  fontSize: 12,
                  color: LockrColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              Divider(
                height: 1,
                color: LockrColors.border.withValues(alpha: 0.6),
              ),

              // Auto-Lock Timeout Segmented Selector
              _SettingsRow(
                icon: Icons.timer_outlined,
                title: 'Auto-Lock Timeout',
                subtitle: 'Lock vault automatically after inactivity',
                trailing: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: LockrColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: LockrColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: lockOptions
                        .map(
                          (o) => _MiniOptionPill(
                            label: o.label,
                            active: autoLockMinutes == o.val,
                            onTap: () => notifier.updateSecuritySettings(
                              autoLockMinutes: o.val,
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ),
              Divider(
                height: 1,
                color: LockrColors.border.withValues(alpha: 0.55),
              ),

              // Clipboard Auto-Clear Segmented Selector
              _SettingsRow(
                icon: Icons.content_paste_off_outlined,
                title: 'Clipboard Auto-Clear',
                subtitle: 'Wipe copied passwords from the system clipboard',
                trailing: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: LockrColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: LockrColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: clipOptions
                        .map(
                          (o) => _MiniOptionPill(
                            label: o.label,
                            active: clipboardClearSeconds == o.val,
                            onTap: () => notifier.updateSecuritySettings(
                              clipboardClearSeconds: o.val,
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ),

              if (session.biometricsAvailable) ...[
                Divider(
                  height: 1,
                  color: LockrColors.border.withValues(alpha: 0.55),
                ),
                _SettingsRow(
                  icon: Icons.fingerprint_rounded,
                  title: 'Biometric Quick Re-Unlock',
                  subtitle:
                      'Allow Windows Hello / biometrics after initial Master Password unlock',
                  trailing: Switch.adaptive(
                    value: biometricsEnabled,
                    activeTrackColor: LockrColors.orange,
                    onChanged: (v) => notifier.updateSecuritySettings(
                      biometricsEnabled: v,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Card 2: Authentication & Session Controls
        Container(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 8),
          decoration: _cardDecoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Authentication & Access',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: LockrColors.pureWhite,
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                'Manage your Master Password and active encrypted session',
                style: TextStyle(
                  fontSize: 12,
                  color: LockrColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              Divider(
                height: 1,
                color: LockrColors.border.withValues(alpha: 0.6),
              ),
              _SettingsRow(
                icon: Icons.key_outlined,
                title: 'Master Password',
                subtitle: 'Re-wraps your Vault Key with a fresh Argon2id salt',
                trailing: _SecondaryPillBtn(
                  label: 'Change Password',
                  onTap: _busy ? null : _openChangeMasterPasswordDialog,
                ),
              ),
              Divider(
                height: 1,
                color: LockrColors.border.withValues(alpha: 0.55),
              ),
              _SettingsRow(
                icon: Icons.lock_outline_rounded,
                title: 'Lock Vault Immediately',
                subtitle:
                    'Closes SQLCipher DB and wipes clipboard & decryption keys from RAM',
                trailing: InkWell(
                  onTap: () => notifier.lockVault(),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: LockrColors.orange.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: LockrColors.orange.withValues(alpha: 0.35),
                      ),
                    ),
                    child: const Text(
                      'Lock Now',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: LockrColors.orangeLight,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBackupPane(BackupService? backup) {
    if (backup == null) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: _cardDecoration(),
        child: const Text(
          'Unlock your vault to manage encrypted backups and CSV imports.',
          style: TextStyle(fontSize: 13, color: LockrColors.textSecondary),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Hero Export Card with subtle sunset wash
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
                  padding: const EdgeInsets.all(22),
                  child: Wrap(
                    spacing: 16,
                    runSpacing: 14,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const SizedBox(
                        width: 440,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Portable Encrypted Backup',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: LockrColors.pureWhite,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Export an Argon2id + AES-256-GCM .lockr archive that restores seamlessly across Windows, Android, iOS, macOS, and Linux.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: LockrColors.textSecondary,
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _PrimaryOrangePillBtn(
                        icon: Icons.download_outlined,
                        label: 'Export .lockr Backup',
                        onTap:
                            _busy ? null : () => _openExportBackupDialog(backup),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Restore & Import Card
        Container(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 8),
          decoration: _cardDecoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Restore & Migration',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: LockrColors.pureWhite,
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                'Bring in existing accounts from a .lockr backup or browser CSV export',
                style: TextStyle(
                  fontSize: 12,
                  color: LockrColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              Divider(
                height: 1,
                color: LockrColors.border.withValues(alpha: 0.6),
              ),
              _SettingsRow(
                icon: Icons.upload_outlined,
                title: 'Restore .lockr Backup',
                subtitle:
                    'Decrypt a .lockr file and merge or replace your current vault',
                trailing: _SecondaryPillBtn(
                  label: 'Restore .lockr',
                  onTap: _busy ? null : () => _openRestoreBackupDialog(backup),
                ),
              ),
              Divider(
                height: 1,
                color: LockrColors.border.withValues(alpha: 0.55),
              ),
              _SettingsRow(
                icon: Icons.table_chart_outlined,
                title: 'Import from CSV',
                subtitle:
                    'Supports Chrome, Bitwarden, and generic password manager CSV files',
                trailing: _SecondaryPillBtn(
                  label: 'Import CSV',
                  onTap: _busy ? null : () => _openCsvImportDialog(backup),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAboutPane() {
    const specs = [
      (label: 'Application', value: 'Lockr v1.0 · Personal Digital Security Manager'),
      (label: 'Key Derivation', value: 'Argon2id (19 MiB · 3 iterations · 1 lane)'),
      (label: 'Subkey Expansion', value: 'HKDF-SHA256 (DB, Field & Reuse subkeys)'),
      (label: 'Field Encryption', value: 'AES-256-GCM with unique 96-bit nonces'),
      (label: 'Database Engine', value: 'SQLCipher 4 (Full-database AES-256 encryption)'),
      (label: 'Reuse Detection', value: 'Keyed HMAC-SHA256 blind fingerprints'),
      (label: 'Network Footprint', value: '100% Offline · Zero cloud telemetry'),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 10),
      decoration: _cardDecoration(),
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
                      'Zero-Knowledge Security Architecture',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: LockrColors.pureWhite,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'All encryption, decryption, and auditing runs strictly on your device',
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
                  color: LockrColors.statusSafe.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: LockrColors.statusSafe,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'OFFLINE',
                      style: LockrText.mono(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: LockrColors.statusSafe,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(
            height: 1,
            color: LockrColors.border.withValues(alpha: 0.6),
          ),
          ...specs.asMap().entries.map((entry) {
            final idx = entry.key;
            final s = entry.value;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 156,
                        child: Text(
                          s.label,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: LockrColors.textSecondary,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          s.value,
                          textAlign: TextAlign.right,
                          style: LockrText.mono(
                            fontSize: 12,
                            color: LockrColors.pureWhite,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (idx < specs.length - 1)
                  Divider(
                    height: 1,
                    color: LockrColors.border.withValues(alpha: 0.45),
                  ),
              ],
            );
          }),
        ],
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Wrap(
        spacing: 14,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: LockrColors.textSecondary),
              const SizedBox(width: 14),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: LockrColors.pureWhite,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: LockrColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          trailing,
        ],
      ),
    );
  }
}

class _MiniOptionPill extends StatelessWidget {
  const _MiniOptionPill({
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
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: active ? LockrColors.surfaceElevated : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? LockrColors.borderStrong : Colors.transparent,
          ),
        ),
        child: Text(
          label,
          style: LockrText.mono(
            fontSize: 11,
            fontWeight: active ? FontWeight.w700 : FontWeight.w400,
            color: active ? LockrColors.orangeLight : LockrColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _SegmentChoice extends StatelessWidget {
  const _SegmentChoice({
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
        padding: const EdgeInsets.symmetric(vertical: 7),
        alignment: Alignment.center,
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

class _PrimaryOrangePillBtn extends StatelessWidget {
  const _PrimaryOrangePillBtn({
    required this.label,
    required this.onTap,
    this.icon,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Opacity(
        opacity: onTap == null ? 0.5 : 1.0,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            gradient: LockrColors.orangeButtonGradient,
            borderRadius: BorderRadius.circular(999),
            boxShadow: [
              BoxShadow(
                color: LockrColors.orange.withValues(alpha: 0.24),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: LockrColors.warmStoneDark),
                const SizedBox(width: 6),
              ],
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
      ),
    );
  }
}

class _SecondaryPillBtn extends StatelessWidget {
  const _SecondaryPillBtn({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Opacity(
        opacity: onTap == null ? 0.5 : 1.0,
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: LockrColors.surfaceSubtle,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: LockrColors.border),
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: LockrColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: LockrColors.textSecondary,
        ),
      ),
    );
  }
}

class _SettingsModalShell extends StatelessWidget {
  const _SettingsModalShell({
    required this.title,
    required this.subtitle,
    required this.body,
    required this.actions,
    this.onClose,
    this.maxWidth = 460,
  });

  final String title;
  final String subtitle;
  final Widget body;
  final List<Widget> actions;
  final VoidCallback? onClose;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              color: LockrColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: LockrColors.borderStrong),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 18, 16, 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: LockrColors.pureWhite,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style: const TextStyle(
                                fontSize: 12,
                                color: LockrColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: onClose,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 30,
                          height: 30,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: LockrColors.surfaceElevated,
                            shape: BoxShape.circle,
                            border: Border.all(color: LockrColors.border),
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 15,
                            color: LockrColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(
                  height: 1,
                  color: LockrColors.border.withValues(alpha: 0.7),
                ),
                Padding(
                  padding: const EdgeInsets.all(22),
                  child: body,
                ),
                Divider(
                  height: 1,
                  color: LockrColors.border.withValues(alpha: 0.7),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 14, 22, 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: actions,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
