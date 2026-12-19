import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../core/theme/lockr_theme.dart';
import '../../audit/domain/password_strength_engine.dart';
import '../../generator/presentation/generator_screen.dart';
import '../data/vault_repository.dart';

/// Refined matte-obsidian & sunset-orange dialog for creating or editing a
/// vault credential with top-aligned labels, 2-column identity/metadata pairing,
/// inline password generator pill, live strength meter, custom tags, and toggles.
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

  InputDecoration _fieldDecoration({
    required String hint,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        fontSize: 13,
        color: LockrColors.textMuted,
      ),
      filled: true,
      fillColor: LockrColors.surfaceSubtle,
      suffixIcon: suffixIcon,
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: LockrColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: LockrColors.orange, width: 1.2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: LockrColors.statusDanger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide:
            const BorderSide(color: LockrColors.statusDanger, width: 1.2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strength = PasswordStrengthEngine.evaluate(_passwordController.text);
    final liveScore = strength.score;
    final strengthColor = liveScore >= 75
        ? LockrColors.statusSafe
        : liveScore >= 50
            ? LockrColors.orangeLight
            : LockrColors.statusDanger;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 740),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              color: LockrColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: LockrColors.borderStrong),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.55),
                  blurRadius: 32,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: Stack(
              children: [
                // Subtle top-right sunset ambient wash matching Hero & Detail cards
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0.95, -0.95),
                          radius: 1.15,
                          colors: [
                            LockrColors.orange.withValues(alpha: 0.14),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. Clean Header
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 20, 18, 16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _isEditing
                                        ? 'Edit Account'
                                        : 'New Account',
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                      color: LockrColors.pureWhite,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  const Text(
                                    'Encrypted locally with AES-256-GCM before saving',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: LockrColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            InkWell(
                              onTap: () => Navigator.of(context).pop(),
                              borderRadius: BorderRadius.circular(999),
                              child: Container(
                                width: 32,
                                height: 32,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: LockrColors.surfaceElevated,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: LockrColors.border),
                                ),
                                child: const Icon(
                                  Icons.close_rounded,
                                  size: 16,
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

                      // 2. Scrollable Form Body (Clean Top-Aligned Labels + 2-Column Pairing)
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(24, 18, 24, 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Row 1: Account Name + Category
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    flex: 3,
                                    child: _LabeledField(
                                      label: 'Account Name',
                                      required: true,
                                      child: TextFormField(
                                        controller: _titleController,
                                        autofocus: !_isEditing,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          color: LockrColors.pureWhite,
                                        ),
                                        decoration: _fieldDecoration(
                                          hint: 'e.g. GitHub, BDO, Gmail',
                                        ),
                                        validator: (v) =>
                                            (v == null || v.trim().isEmpty)
                                                ? 'Required'
                                                : null,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    flex: 2,
                                    child: _LabeledField(
                                      label: 'Category',
                                      child: DropdownButtonFormField<String?>(
                                        initialValue: _selectedCategoryId,
                                        dropdownColor:
                                            LockrColors.surfaceElevated,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          color: LockrColors.pureWhite,
                                        ),
                                        decoration: _fieldDecoration(
                                          hint: 'Select',
                                        ),
                                        items: [
                                          const DropdownMenuItem<String?>(
                                            value: null,
                                            child: Text('Uncategorized'),
                                          ),
                                          ...widget.categories.map(
                                            (c) => DropdownMenuItem<String?>(
                                              value: c.id,
                                              child: Text(
                                                c.name,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ),
                                        ],
                                        onChanged: (v) => setState(
                                            () => _selectedCategoryId = v),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),

                              // Row 2: Username / Email
                              _LabeledField(
                                label: 'Username or Email',
                                required: true,
                                child: TextFormField(
                                  controller: _usernameController,
                                  style: LockrText.mono(
                                    fontSize: 13.5,
                                    color: LockrColors.pureWhite,
                                  ),
                                  decoration: _fieldDecoration(
                                    hint: 'you@example.com',
                                  ),
                                  validator: (v) =>
                                      (v == null || v.trim().isEmpty)
                                          ? 'Username or email is required'
                                          : null,
                                ),
                              ),
                              const SizedBox(height: 14),

                              // Row 3: Password + Inline Generate Pill
                              _LabeledField(
                                label: 'Password',
                                required: true,
                                trailing: InkWell(
                                  onTap: _openGeneratorModal,
                                  borderRadius: BorderRadius.circular(999),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: LockrColors.orange
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: LockrColors.orange
                                            .withValues(alpha: 0.3),
                                      ),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.auto_awesome_outlined,
                                          size: 12,
                                          color: LockrColors.orangeLight,
                                        ),
                                        SizedBox(width: 5),
                                        Text(
                                          'Generate',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: LockrColors.orangeLight,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                child: TextFormField(
                                  controller: _passwordController,
                                  obscureText: _obscurePassword,
                                  style: LockrText.mono(
                                    fontSize: 13.5,
                                    color: LockrColors.pureWhite,
                                  ),
                                  onChanged: (_) => setState(() {}),
                                  decoration: _fieldDecoration(
                                    hint: 'Enter or generate a strong password',
                                    suffixIcon: IconButton(
                                      tooltip:
                                          _obscurePassword ? 'Show' : 'Hide',
                                      onPressed: () => setState(
                                        () => _obscurePassword =
                                            !_obscurePassword,
                                      ),
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                        size: 17,
                                        color: LockrColors.textSecondary,
                                      ),
                                    ),
                                  ),
                                  validator: (v) => (v == null || v.isEmpty)
                                      ? 'Password is required'
                                      : null,
                                ),
                              ),

                              // Live Strength Meter
                              if (_passwordController.text.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: ClipRRect(
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        child: LinearProgressIndicator(
                                          value:
                                              (liveScore / 100.0).clamp(0.05, 1),
                                          minHeight: 4.5,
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
                                        fontWeight: FontWeight.w600,
                                        color: strengthColor,
                                      ),
                                    ),
                                  ],
                                ),
                                if (strength.warnings.isNotEmpty) ...[
                                  const SizedBox(height: 5),
                                  Text(
                                    strength.warnings.first,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: LockrColors.orangeLight,
                                    ),
                                  ),
                                ],
                              ],
                              const SizedBox(height: 14),

                              // Row 4: Website URL + Tags (Side-by-Side)
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: _LabeledField(
                                      label: 'Website URL',
                                      child: TextFormField(
                                        controller: _urlController,
                                        style: LockrText.mono(
                                          fontSize: 13,
                                          color: LockrColors.pureWhite,
                                        ),
                                        decoration: _fieldDecoration(
                                          hint: 'https://example.com',
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: _LabeledField(
                                      label: 'Tags',
                                      child: TextField(
                                        controller: _tagInputController,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: LockrColors.pureWhite,
                                        ),
                                        onSubmitted: _addTag,
                                        onChanged: (v) {
                                          if (v.endsWith(',')) {
                                            _addTag(v);
                                          }
                                        },
                                        decoration: _fieldDecoration(
                                          hint: 'Enter or comma...',
                                          suffixIcon: IconButton(
                                            tooltip: 'Add tag',
                                            onPressed: () => _addTag(
                                                _tagInputController.text),
                                            icon: const Icon(
                                              Icons.add_rounded,
                                              size: 17,
                                              color: LockrColors.textSecondary,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (_tags.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: _tags
                                      .map(
                                        (tag) => Container(
                                          padding: const EdgeInsets.fromLTRB(
                                            10,
                                            4,
                                            6,
                                            4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: LockrColors.surfaceElevated,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            border: Border.all(
                                              color: LockrColors.border,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                '#$tag',
                                                style: LockrText.mono(
                                                  fontSize: 11,
                                                  color:
                                                      LockrColors.textPrimary,
                                                ),
                                              ),
                                              const SizedBox(width: 5),
                                              InkWell(
                                                onTap: () => setState(
                                                    () => _tags.remove(tag)),
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                                child: const Icon(
                                                  Icons.close_rounded,
                                                  size: 13,
                                                  color: LockrColors.textMuted,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ],
                              const SizedBox(height: 14),

                              // Row 5: Clean Side-by-Side Toggle Tiles
                              Row(
                                children: [
                                  Expanded(
                                    child: _ToggleChipCard(
                                      icon: Icons.verified_user_outlined,
                                      label: '2FA Enabled',
                                      value: _has2fa,
                                      onChanged: (v) =>
                                          setState(() => _has2fa = v),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: _ToggleChipCard(
                                      icon: Icons.star_outline_rounded,
                                      label: 'Pin Favorite',
                                      value: _isFavorite,
                                      onChanged: (v) =>
                                          setState(() => _isFavorite = v),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),

                              // Row 6: Encrypted Notes
                              _LabeledField(
                                label: 'Encrypted Notes',
                                child: TextFormField(
                                  controller: _notesController,
                                  maxLines: 2,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: LockrColors.pureWhite,
                                  ),
                                  decoration: _fieldDecoration(
                                    hint:
                                        'Optional recovery hints or security notes...',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // 3. Clean Footer Bar
                      Divider(
                        height: 1,
                        color: LockrColors.border.withValues(alpha: 0.7),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 14, 24, 16),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            InkWell(
                              onTap: () => Navigator.of(context).pop(),
                              borderRadius: BorderRadius.circular(999),
                              child: Container(
                                height: 38,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: LockrColors.surfaceElevated,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: LockrColors.border),
                                ),
                                child: const Text(
                                  'Cancel',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                    color: LockrColors.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            InkWell(
                              onTap: _submit,
                              borderRadius: BorderRadius.circular(999),
                              child: Container(
                                height: 38,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                ),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  gradient: LockrColors.orangeButtonGradient,
                                  borderRadius: BorderRadius.circular(999),
                                  boxShadow: [
                                    BoxShadow(
                                      color: LockrColors.orange
                                          .withValues(alpha: 0.25),
                                      blurRadius: 10,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Text(
                                  _isEditing ? 'Save Changes' : 'Save to Vault',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: LockrColors.warmStoneDark,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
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

class _LabeledField extends StatelessWidget {
  const _LabeledField({
    required this.label,
    required this.child,
    this.required = false,
    this.trailing,
  });

  final String label;
  final Widget child;
  final bool required;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: LockrColors.textSecondary,
              ),
            ),
            if (required)
              const Text(
                ' *',
                style: TextStyle(
                  fontSize: 12,
                  color: LockrColors.orangeLight,
                ),
              ),
            if (trailing != null) ...[
              const Spacer(),
              trailing!,
            ],
          ],
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}

class _ToggleChipCard extends StatelessWidget {
  const _ToggleChipCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        decoration: BoxDecoration(
          color: value
              ? LockrColors.orange.withValues(alpha: 0.09)
              : LockrColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: value
                ? LockrColors.orange.withValues(alpha: 0.35)
                : LockrColors.border,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: value ? LockrColors.orangeLight : LockrColors.textMuted,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: value ? FontWeight.w600 : FontWeight.w500,
                  color: value
                      ? LockrColors.pureWhite
                      : LockrColors.textSecondary,
                ),
              ),
            ),
            Transform.scale(
              scale: 0.82,
              child: Switch.adaptive(
                value: value,
                activeTrackColor: LockrColors.orange,
                onChanged: onChanged,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
