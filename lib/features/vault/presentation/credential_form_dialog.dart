import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../core/theme/lockr_theme.dart';
import '../../audit/domain/password_strength_engine.dart';
import '../../generator/presentation/generator_screen.dart';
import '../data/vault_repository.dart';

/// Pitch-black obsidian dialog for creating or editing a vault credential
/// with category picker, inline quick-generate password, custom tags, 2FA,
/// favorite toggle, and encrypted notes.
class CredentialFormDialog extends StatefulWidget {
  const CredentialFormDialog({
    super.key,
    required this.categories,
    this.existing,
    this.initialPassword,
    this.initialNotes,
    this.initialTags = const [],
  });

  final List<Category> categories;
  final Credential? existing;
  final String? initialPassword;
  final String? initialNotes;
  final List<String> initialTags;

  @override
  State<CredentialFormDialog> createState() => _CredentialFormDialogState();
}

class _CredentialFormDialogState extends State<CredentialFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _usernameController;
  late final TextEditingController _passwordController;
  late final TextEditingController _urlController;
  late final TextEditingController _notesController;
  final _tagInputController = TextEditingController();

  String? _selectedCategoryId;
  bool _obscurePassword = true;
  bool _isFavorite = false;
  bool _has2fa = false;
  late List<String> _tags;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleController = TextEditingController(text: e?.title ?? '');
    _usernameController = TextEditingController(text: e?.username ?? '');
    _passwordController =
        TextEditingController(text: widget.initialPassword ?? '');
    _urlController = TextEditingController(text: e?.websiteUrl ?? '');
    _notesController = TextEditingController(text: widget.initialNotes ?? '');
    _selectedCategoryId = e?.categoryId ??
        (widget.categories.isNotEmpty ? widget.categories.first.id : null);
    _isFavorite = e?.isFavorite ?? false;
    _has2fa = e?.has2faEnabled ?? false;
    _tags = List<String>.from(widget.initialTags);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _urlController.dispose();
    _notesController.dispose();
    _tagInputController.dispose();
    super.dispose();
  }

  void _addTag(String raw) {
    final cleaned = raw.trim().toLowerCase().replaceAll(',', '');
    if (cleaned.isEmpty || _tags.contains(cleaned)) {
      _tagInputController.clear();
      return;
    }
    setState(() {
      _tags.add(cleaned);
      _tagInputController.clear();
    });
  }

  Future<void> _openGeneratorModal() async {
    final picked = await showDialog<String>(
      context: context,
      builder: (_) => const GeneratorScreen(isModal: true),
    );
    if (picked != null && picked.isNotEmpty && mounted) {
      setState(() {
        _passwordController.text = picked;
        _obscurePassword = false;
      });
    }
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    if (_tagInputController.text.trim().isNotEmpty) {
      _addTag(_tagInputController.text);
    }
    Navigator.of(context).pop(
      CredentialDraft(
        title: _titleController.text.trim(),
        username: _usernameController.text.trim(),
        password: _passwordController.text,
        categoryId: _selectedCategoryId,
        websiteUrl: _urlController.text.trim(),
        notes: _notesController.text,
        isFavorite: _isFavorite,
        has2faEnabled: _has2fa,
        tagNames: _tags,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strength = PasswordStrengthEngine.evaluate(_passwordController.text);
    final liveScore = strength.score;
    final strengthColor = liveScore >= 70
        ? LockrColors.statusSafe
        : liveScore >= 50
            ? LockrColors.statusWarning
            : LockrColors.statusDanger;

    return Dialog(
      backgroundColor: LockrColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: LockrColors.borderStrong),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 740),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Row(
                  children: [
                    Text(
                      _isEditing ? 'EDIT CREDENTIAL' : 'NEW CREDENTIAL',
                      style: LockrText.mono(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const Spacer(),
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
                const Divider(height: 20),

                // Scrollable Form Body
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          controller: _titleController,
                          autofocus: !_isEditing,
                          decoration: const InputDecoration(
                            labelText: 'Service / Account Name *',
                            hintText: 'e.g., GitHub, Chase Bank, Gmail',
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Service name is required'
                              : null,
                        ),
                        const SizedBox(height: 14),

                        // Category Dropdown
                        DropdownButtonFormField<String?>(
                          initialValue: _selectedCategoryId,
                          dropdownColor: LockrColors.surfaceElevated,
                          decoration: const InputDecoration(
                            labelText: 'Category',
                          ),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('Uncategorized'),
                            ),
                            ...widget.categories.map(
                              (c) => DropdownMenuItem<String?>(
                                value: c.id,
                                child: Text(c.name),
                              ),
                            ),
                          ],
                          onChanged: (v) =>
                              setState(() => _selectedCategoryId = v),
                        ),
                        const SizedBox(height: 14),

                        TextFormField(
                          controller: _usernameController,
                          decoration: const InputDecoration(
                            labelText: 'Username or Email *',
                            hintText: 'you@example.com',
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Username or email is required'
                              : null,
                        ),
                        const SizedBox(height: 14),

                        // Password Field + Quick Generate
                        TextFormField(
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          style: LockrText.mono(fontSize: 14),
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Password *',
                            suffixIcon: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Open Password Generator',
                                  onPressed: _openGeneratorModal,
                                  icon: const Icon(
                                    Icons.auto_awesome_outlined,
                                    size: 18,
                                    color: LockrColors.slateBlue,
                                  ),
                                ),
                                IconButton(
                                  tooltip: _obscurePassword ? 'Show' : 'Hide',
                                  onPressed: () => setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  ),
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    size: 18,
                                    color: LockrColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          validator: (v) => (v == null || v.isEmpty)
                              ? 'Password is required'
                              : null,
                        ),

                        // Inline Strength Bar
                        if (_passwordController.text.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(3),
                                  child: LinearProgressIndicator(
                                    value: liveScore / 100.0,
                                    minHeight: 4,
                                    backgroundColor: LockrColors.border,
                                    color: strengthColor,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                '${strength.tierLabel} · $liveScore/100',
                                style: LockrText.mono(
                                  fontSize: 10,
                                  color: strengthColor,
                                ),
                              ),
                            ],
                          ),
                          if (strength.warnings.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              '⚠ ${strength.warnings.first}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: LockrColors.statusWarning,
                              ),
                            ),
                          ],
                        ],
                        const SizedBox(height: 14),

                        TextFormField(
                          controller: _urlController,
                          decoration: const InputDecoration(
                            labelText: 'Website URL (optional)',
                            hintText: 'https://github.com',
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Custom Tags Input
                        TextField(
                          controller: _tagInputController,
                          onSubmitted: _addTag,
                          onChanged: (v) {
                            if (v.endsWith(',')) {
                              _addTag(v);
                            }
                          },
                          decoration: InputDecoration(
                            labelText: 'Tags (press Enter or comma)',
                            hintText: 'e.g., personal, finance, critical',
                            suffixIcon: IconButton(
                              tooltip: 'Add tag',
                              onPressed: () =>
                                  _addTag(_tagInputController.text),
                              icon: const Icon(
                                Icons.add,
                                size: 18,
                                color: LockrColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                        if (_tags.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: _tags
                                .map(
                                  (tag) => InputChip(
                                    label: Text(
                                      '#$tag',
                                      style: LockrText.mono(fontSize: 11),
                                    ),
                                    backgroundColor:
                                        LockrColors.surfaceElevated,
                                    side: const BorderSide(
                                      color: LockrColors.border,
                                    ),
                                    onDeleted: () =>
                                        setState(() => _tags.remove(tag)),
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                        const SizedBox(height: 14),

                        // Toggles
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: LockrColors.surfaceSubtle,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: LockrColors.border),
                          ),
                          child: Column(
                            children: [
                              SwitchListTile.adaptive(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                value: _has2fa,
                                activeTrackColor: LockrColors.slateBlue,
                                title: const Text(
                                  '2FA / MFA Enabled',
                                  style: TextStyle(fontSize: 13),
                                ),
                                onChanged: (v) => setState(() => _has2fa = v),
                              ),
                              const Divider(height: 1),
                              SwitchListTile.adaptive(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                value: _isFavorite,
                                activeTrackColor: LockrColors.slateBlue,
                                title: const Text(
                                  'Pin to Favorites',
                                  style: TextStyle(fontSize: 13),
                                ),
                                onChanged: (v) =>
                                    setState(() => _isFavorite = v),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        TextFormField(
                          controller: _notesController,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Encrypted Notes (optional)',
                            hintText: 'Recovery hints, security questions...',
                            alignLabelWithHint: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const Divider(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      onPressed: _submit,
                      child: Text(
                        _isEditing ? 'Save Changes' : 'Save to Vault',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
