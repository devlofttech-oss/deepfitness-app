import 'dart:math';

import 'package:deepfitness/admin/data/admin_repository.dart';
import 'package:deepfitness/admin/presentation/admin_ui.dart';
import 'package:deepfitness/app/colors.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/utils/validators.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the admin "Edit login" dialog.
///
/// Returns true when the sign-in email or password was changed. A new
/// password is shown once in a follow-up dialog and is not kept after that.
/// The current password is never loaded: Firebase Auth stores only a hash.
Future<bool> showEditMemberLoginDialog(
  BuildContext context, {
  required String uid,
  required String name,
  required String currentEmail,
}) async {
  final saved = await showDialog<_SavedLogin>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        EditMemberLoginDialog(uid: uid, name: name, currentEmail: currentEmail),
  );
  if (saved == null || !context.mounted) return false;

  final password = saved.password;
  if (password == null) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Sign-in email updated.')));
    return true;
  }

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        _NewPasswordDialog(name: name, email: saved.email, password: password),
  );
  return true;
}

class _SavedLogin {
  const _SavedLogin({required this.email, this.password});

  final String email;
  final String? password;
}

/// Email and optional password for one member. Blank password keeps the
/// current one, which this dialog never displays.
class EditMemberLoginDialog extends ConsumerStatefulWidget {
  const EditMemberLoginDialog({
    super.key,
    required this.uid,
    required this.name,
    required this.currentEmail,
  });

  final String uid;
  final String name;
  final String currentEmail;

  @override
  ConsumerState<EditMemberLoginDialog> createState() =>
      _EditMemberLoginDialogState();
}

class _EditMemberLoginDialogState extends ConsumerState<EditMemberLoginDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _requireChange = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.currentEmail.trim());
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _generatePassword() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789';
    final random = Random.secure();
    final generated = List.generate(
      10,
      (_) => chars[random.nextInt(chars.length)],
    ).join();
    setState(() {
      _passwordController.text = generated;
      _obscurePassword = false;
      _error = null;
    });
  }

  String? _validateEmail(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return widget.currentEmail.trim().isEmpty
          ? null
          : 'Enter an email address.';
    }
    return validateEmail(trimmed);
  }

  Future<void> _save() async {
    if (_busy) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final current = widget.currentEmail.trim();
    final emailChanged = email.toLowerCase() != current.toLowerCase();
    if (!emailChanged && password.isEmpty) {
      setState(() {
        _error = 'Change the email, the password, or both.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(adminRepositoryProvider)
          .updateMemberLogin(
            uid: widget.uid,
            email: emailChanged ? email : null,
            password: password.isEmpty ? null : password,
            requirePasswordChange: _requireChange,
          );
      if (!mounted) return;
      Navigator.of(context).pop(
        _SavedLogin(
          email: emailChanged ? email : current,
          password: password.isEmpty ? null : password,
        ),
      );
    } on RepositoryFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AdminPalette.of(context);
    final password = _passwordController.text;
    final displayName = widget.name.trim().isEmpty
        ? 'this member'
        : widget.name.trim();

    return AlertDialog(
      title: const Text('Edit login'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Sign-in for $displayName. The current password cannot be '
                  'shown. A new one appears here only while you set it.',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: palette.muted),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const ValueKey('edit-login-email'),
                  controller: _emailController,
                  enabled: !_busy,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  validator: _validateEmail,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const ValueKey('edit-login-password'),
                        controller: _passwordController,
                        enabled: !_busy,
                        obscureText: _obscurePassword,
                        textInputAction: TextInputAction.done,
                        onChanged: (_) => setState(() {}),
                        validator: (value) {
                          if (value == null || value.isEmpty) return null;
                          if (value.length < kMinPasswordLength) {
                            return 'Password must be at least '
                                '$kMinPasswordLength characters.';
                          }
                          return null;
                        },
                        decoration: InputDecoration(
                          labelText: 'New password',
                          hintText: 'Leave blank to keep the current one',
                          suffixIcon: IconButton(
                            tooltip: _obscurePassword
                                ? 'Show password'
                                : 'Hide password',
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: AdminActionButton(
                        key: const ValueKey('edit-login-generate'),
                        label: 'Generate',
                        icon: Icons.auto_fix_high_outlined,
                        compact: false,
                        onPressed: _busy ? null : _generatePassword,
                      ),
                    ),
                  ],
                ),
                if (password.isNotEmpty) ...[
                  CheckboxListTile(
                    key: const ValueKey('edit-login-require-change'),
                    value: _requireChange,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text(
                      'Ask them to choose their own password next sign-in',
                    ),
                    onChanged: _busy
                        ? null
                        : (value) =>
                              setState(() => _requireChange = value ?? true),
                  ),
                  Text(
                    'Saving a password signs them out on every device.',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: palette.muted),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: palette.dangerFg),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('edit-login-save'),
          onPressed: _busy ? null : _save,
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Update login'),
        ),
      ],
    );
  }
}

class _NewPasswordDialog extends StatelessWidget {
  const _NewPasswordDialog({
    required this.name,
    required this.email,
    required this.password,
  });

  final String name;
  final String email;
  final String password;

  Future<void> _copy(BuildContext context) async {
    final text =
        'Deep Fitness Mysore App Login\n'
        'Name: $name\n'
        'Email: $email\n'
        'Password: $password';
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Login credentials copied.')));
  }

  @override
  Widget build(BuildContext context) {
    final palette = AdminPalette.of(context);
    return AlertDialog(
      title: const Text('New password'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'This is the only time this password is shown. Share it with '
              '$name, then close this. It is not saved anywhere you can open later.',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: palette.muted),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: palette.hover,
                borderRadius: BorderRadius.circular(Radii.base),
                border: Border.all(color: palette.border),
              ),
              child: SelectableText(
                'Email: $email\nPassword: $password',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: palette.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        OutlinedButton.icon(
          onPressed: () => _copy(context),
          icon: const Icon(Icons.copy_outlined, size: 17),
          label: const Text('Copy credentials'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
