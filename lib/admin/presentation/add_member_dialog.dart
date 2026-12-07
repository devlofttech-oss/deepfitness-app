import 'dart:math';

import 'package:deepfitness/admin/application/admin_controllers.dart';
import 'package:deepfitness/admin/data/admin_repository.dart';
import 'package:deepfitness/admin/presentation/admin_ui.dart';
import 'package:deepfitness/app/colors.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/utils/validators.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the admin "Add member" modal dialog and returns true if a member
/// account was created.
Future<bool> showAddMemberDialog(BuildContext context) async {
  final created = await showDialog<CreatedMemberResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const AddMemberDialog(),
  );
  if (created == null || !context.mounted) return false;

  await showDialog<void>(
    context: context,
    builder: (_) => _CredentialsDialog(result: created),
  );
  return true;
}

/// Validates an optional phone field cleanly before hitting Cloud Functions.
String? validateOptionalMemberPhone(String? value) {
  final trimmed = value?.trim() ?? '';
  if (trimmed.isEmpty) return null;
  try {
    AdminRepository.formatOptionalE164Phone(trimmed);
    return null;
  } on FormatException {
    return 'Enter a 10-digit mobile number or +country format.';
  }
}

/// Form dialog allowing an admin/trainer to provision a member login
/// (email + password) directly from the portal.
class AddMemberDialog extends ConsumerStatefulWidget {
  const AddMemberDialog({super.key});

  @override
  ConsumerState<AddMemberDialog> createState() => _AddMemberDialogState();
}

class _AddMemberDialogState extends ConsumerState<AddMemberDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _phoneController = TextEditingController();

  bool _obscurePassword = true;
  bool _busy = false;
  DateTime? _expiryDate;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _phoneController.dispose();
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
    });
  }

  Future<void> _pickExpiryDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiryDate ?? DateTime(now.year, now.month + 1, now.day),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      helpText: 'Membership runs until',
    );
    if (picked != null && mounted) {
      setState(() => _expiryDate = picked);
    }
  }

  void _addMonths(int months) {
    final now = DateTime.now();
    setState(() => _expiryDate = DateTime(now.year, now.month + months, now.day));
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final result = await ref
          .read(adminRepositoryProvider)
          .createMember(
            name: _nameController.text,
            email: _emailController.text,
            password: _passwordController.text,
            phone: _phoneController.text,
            expiryDate: _expiryDate,
          );
      ref.invalidate(adminMembersProvider);
      if (mounted) Navigator.of(context).pop(result);
    } on RepositoryFailure catch (failure) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = failure.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Could not create that member account.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AdminPalette.of(context);
    final expiryLabel = _expiryDate == null
        ? 'No expiry date set (active immediately)'
        : '${_expiryDate!.day}/${_expiryDate!.month}/${_expiryDate!.year}';

    return AlertDialog(
      title: const Text('Add member'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Create a member account so they can sign in on the Android '
                  'or iOS app with this email and password.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: palette.muted),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _nameController,
                  enabled: !_busy,
                  textInputAction: TextInputAction.next,
                  validator: validateName,
                  decoration: const InputDecoration(labelText: 'Full name'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _emailController,
                  enabled: !_busy,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  validator: validateEmail,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _passwordController,
                        enabled: !_busy,
                        obscureText: _obscurePassword,
                        textInputAction: TextInputAction.next,
                        validator: validatePassword,
                        decoration: InputDecoration(
                          labelText: 'Password',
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
                      padding: const EdgeInsets.only(top: 4),
                      child: AdminActionButton(
                        key: const ValueKey('generate-member-password'),
                        label: 'Generate',
                        icon: Icons.auto_fix_high_outlined,
                        compact: false,
                        onPressed: _busy ? null : _generatePassword,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phoneController,
                  enabled: !_busy,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.done,
                  validator: validateOptionalMemberPhone,
                  decoration: const InputDecoration(
                    labelText: 'Phone number (optional)',
                    hintText: 'e.g. 9876543210',
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: palette.hover,
                    borderRadius: BorderRadius.circular(Radii.base),
                    border: Border.all(color: palette.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'MEMBERSHIP EXPIRY (OPTIONAL)',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: palette.subtle,
                          letterSpacing: 0.7,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        expiryLabel,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: palette.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          AdminActionButton(
                            label: '+1 Month',
                            onPressed: _busy ? null : () => _addMonths(1),
                          ),
                          AdminActionButton(
                            label: '+3 Months',
                            onPressed: _busy ? null : () => _addMonths(3),
                          ),
                          AdminActionButton(
                            label: '+1 Year',
                            onPressed: _busy ? null : () => _addMonths(12),
                          ),
                          AdminActionButton(
                            label: 'Pick date',
                            icon: Icons.calendar_today_outlined,
                            onPressed: _busy ? null : _pickExpiryDate,
                          ),
                          if (_expiryDate != null)
                            AdminActionButton(
                              label: 'Clear',
                              tone: AdminButtonTone.danger,
                              onPressed: _busy
                                  ? null
                                  : () => setState(() => _expiryDate = null),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: palette.dangerBg,
                      borderRadius: BorderRadius.circular(Radii.base),
                    ),
                    child: Text(
                      _error!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.dangerFg,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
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
        FilledButton.icon(
          key: const ValueKey('submit-add-member'),
          onPressed: _busy ? null : _submit,
          icon: _busy
              ? SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: palette.onAccentBg,
                  ),
                )
              : const Icon(Icons.person_add_alt_1_outlined, size: 18),
          label: Text(_busy ? 'Creating…' : 'Create member'),
        ),
      ],
    );
  }
}

class _CredentialsDialog extends StatelessWidget {
  const _CredentialsDialog({required this.result});

  final CreatedMemberResult result;

  Future<void> _copy(BuildContext context) async {
    final text =
        'Deep Fitness Mysore App Login\n'
        'Name: ${result.name}\n'
        'Email: ${result.email}\n'
        'Password: ${result.password}';
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Login credentials copied.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AdminPalette.of(context);
    return AlertDialog(
      title: const Text('Member account created'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Share these login details with ${result.name} so they can sign in on Android or iOS:',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: palette.muted),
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
                'Email: ${result.email}\nPassword: ${result.password}',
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
