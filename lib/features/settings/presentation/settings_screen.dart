import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/security/vault_session_controller.dart';
import '../../../core/theme/lockr_theme.dart';
import '../data/backup_service.dart';

/// Complete Security, Master Password, Encrypted `.lockr` Backup/Restore,
/// and CSV Import settings screen.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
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

  Future<void> _openChangeMasterPasswordDialog() async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? dialogError;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: LockrColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: LockrColors.borderStrong),
          ),
          title: Text(
            'CHANGE MASTER PASSWORD',
            style: LockrText.mono(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: currentCtrl,
                  obscureText: true,
                  style: LockrText.mono(fontSize: 13),
                  decoration: const InputDecoration(
                    labelText: 'Current Master Password',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: newCtrl,
                  obscureText: true,
                  style: LockrText.mono(fontSize: 13),
                  decoration: const InputDecoration(
                    labelText: 'New Master Password (8+ chars)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirmCtrl,
                  obscureText: true,
                  style: LockrText.mono(fontSize: 13),
                  decoration: const InputDecoration(
                    labelText: 'Confirm New Master Password',
                  ),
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
          ),
          actions: [
            OutlinedButton(
              onPressed: saving ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: saving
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
              child: Text(saving ? 'Updating...' : 'Update Password'),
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
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: LockrColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: LockrColors.borderStrong),
          ),
          title: Text(
            'EXPORT ENCRYPTED .LOCKR BACKUP',
            style: LockrText.mono(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Choose a passphrase to encrypt this portable Argon2id + AES-256-GCM backup file.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: LockrColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: passCtrl,
                  obscureText: true,
                  style: LockrText.mono(fontSize: 13),
                  decoration: const InputDecoration(
                    labelText: 'Backup Passphrase (8+ chars)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirmCtrl,
                  obscureText: true,
                  style: LockrText.mono(fontSize: 13),
                  decoration: const InputDecoration(
                    labelText: 'Confirm Backup Passphrase',
                  ),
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
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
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
              child: const Text('Export .lockr'),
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
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: LockrColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: LockrColors.borderStrong),
          ),
          title: Text(
            'RESTORE .LOCKR BACKUP',
            style: LockrText.mono(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: pathCtrl,
                  style: LockrText.mono(fontSize: 12),
                  decoration: const InputDecoration(
                    labelText: 'Path to .lockr backup file',
                    hintText: r'C:\Users\...\Documents\Lockr_Backups\....lockr',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: passCtrl,
                  obscureText: true,
                  style: LockrText.mono(fontSize: 13),
                  decoration: const InputDecoration(
                    labelText: 'Backup Passphrase',
                  ),
                ),
                const SizedBox(height: 14),
                SegmentedButton<RestoreMode>(
                  segments: const [
                    ButtonSegment(
                      value: RestoreMode.merge,
                      label: Text('Merge'),
                    ),
                    ButtonSegment(
                      value: RestoreMode.replace,
                      label: Text('Replace Vault'),
                    ),
                  ],
                  selected: {mode},
                  onSelectionChanged: (s) => setModalState(() => mode = s.first),
                ),
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Restore'),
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
      builder: (ctx) => AlertDialog(
        backgroundColor: LockrColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: LockrColors.borderStrong),
        ),
        title: Text(
          'IMPORT CREDENTIALS FROM CSV',
          style: LockrText.mono(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Supports Chrome, Bitwarden, and generic CSV (name/title, url, username, password, notes).',
                style: TextStyle(
                  fontSize: 12.5,
                  color: LockrColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: pathCtrl,
                style: LockrText.mono(fontSize: 12),
                decoration: const InputDecoration(
                  labelText: 'CSV File Path (optional)',
                  hintText: r'C:\Users\...\Downloads\passwords.csv',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pasteCtrl,
                maxLines: 5,
                style: LockrText.mono(fontSize: 11.5),
                decoration: const InputDecoration(
                  labelText: 'Or paste CSV text directly',
                  hintText: 'name,url,username,password,note\n...',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Import CSV'),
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

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'SECURITY & VAULT SETTINGS',
              style: LockrText.mono(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 16),

            if (_statusMessage != null) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: (_statusIsError
                          ? LockrColors.statusDanger
                          : LockrColors.statusSafe)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: (_statusIsError
                            ? LockrColors.statusDanger
                            : LockrColors.statusSafe)
                        .withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _statusMessage!,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                    IconButton(
                      onPressed: () => setState(() => _statusMessage = null),
                      icon: const Icon(Icons.close, size: 16),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],

            // Auto-Lock, Clipboard & Master Password
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: LockrColors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: LockrColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Vault Protection',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Auto-Lock Timeout',
                              style: TextStyle(fontSize: 14),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Lock vault automatically after inactivity',
                              style: TextStyle(
                                fontSize: 12,
                                color: LockrColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      DropdownButton<int>(
                        value: header?.autoLockMinutes ?? 5,
                        dropdownColor: LockrColors.surfaceElevated,
                        underline: const SizedBox.shrink(),
                        style: LockrText.mono(fontSize: 13),
                        items: const [
                          DropdownMenuItem(value: 0, child: Text('On Minimize')),
                          DropdownMenuItem(value: 1, child: Text('1 min')),
                          DropdownMenuItem(value: 5, child: Text('5 min')),
                          DropdownMenuItem(value: 15, child: Text('15 min')),
                          DropdownMenuItem(value: 30, child: Text('30 min')),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            notifier.updateSecuritySettings(autoLockMinutes: v);
                          }
                        },
                      ),
                    ],
                  ),
                  const Divider(height: 28),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Clipboard Auto-Clear',
                              style: TextStyle(fontSize: 14),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Clear copied passwords from the system clipboard',
                              style: TextStyle(
                                fontSize: 12,
                                color: LockrColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      DropdownButton<int>(
                        value: header?.clipboardClearSeconds ?? 30,
                        dropdownColor: LockrColors.surfaceElevated,
                        underline: const SizedBox.shrink(),
                        style: LockrText.mono(fontSize: 13),
                        items: const [
                          DropdownMenuItem(value: 15, child: Text('15 sec')),
                          DropdownMenuItem(value: 30, child: Text('30 sec')),
                          DropdownMenuItem(value: 60, child: Text('60 sec')),
                          DropdownMenuItem(value: 0, child: Text('Off')),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            notifier.updateSecuritySettings(
                              clipboardClearSeconds: v,
                            );
                          }
                        },
                      ),
                    ],
                  ),
                  if (session.biometricsAvailable) ...[
                    const Divider(height: 28),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      value: header?.biometricsEnabled ?? false,
                      activeTrackColor: LockrColors.slateBlue,
                      title: const Text(
                        'Biometric Quick Re-Unlock',
                        style: TextStyle(fontSize: 14),
                      ),
                      subtitle: const Text(
                        'Allow biometrics after initial Master Password unlock',
                        style: TextStyle(
                          fontSize: 12,
                          color: LockrColors.textSecondary,
                        ),
                      ),
                      onChanged: (v) =>
                          notifier.updateSecuritySettings(biometricsEnabled: v),
                    ),
                  ],
                  const Divider(height: 28),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Master Password',
                              style: TextStyle(fontSize: 14),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Re-wraps your Vault Key with a fresh Argon2id salt',
                              style: TextStyle(
                                fontSize: 12,
                                color: LockrColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      OutlinedButton(
                        onPressed:
                            _busy ? null : _openChangeMasterPasswordDialog,
                        child: const Text('Change'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Encrypted Backup, Restore & CSV Import
            if (backup != null) ...[
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: LockrColors.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: LockrColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Encrypted Backup & Import',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Portable Argon2id + AES-256-GCM `.lockr` backups work across Windows, Android, iOS, macOS, and Linux.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: LockrColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        FilledButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _openExportBackupDialog(backup),
                          icon: const Icon(Icons.download_outlined, size: 17),
                          label: const Text('Export .lockr Backup'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _openRestoreBackupDialog(backup),
                          icon: const Icon(Icons.upload_outlined, size: 17),
                          label: const Text('Restore .lockr'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _openCsvImportDialog(backup),
                          icon: const Icon(Icons.table_chart_outlined, size: 17),
                          label: const Text('Import CSV'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Session Actions
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: LockrColors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: LockrColors.border),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Lock Vault Immediately',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Closes SQLCipher DB and wipes clipboard & decryption keys from RAM',
                          style: TextStyle(
                            fontSize: 12,
                            color: LockrColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    onPressed: () => notifier.lockVault(),
                    icon: const Icon(Icons.lock_outline, size: 16),
                    label: const Text('Lock Now'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Cryptographic Specification Footer
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: LockrColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: LockrColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ZERO-KNOWLEDGE SECURITY ARCHITECTURE',
                    style: LockrText.mono(
                      fontSize: 10,
                      color: LockrColors.textMuted,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'LOCKR v1.0 · ARGON2ID (19 MiB) · HKDF-SHA256 · AES-256-GCM · SQLCIPHER 4 · HMAC-SHA256',
                    style: LockrText.mono(
                      fontSize: 10.5,
                      color: LockrColors.textSecondary,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
