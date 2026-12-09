import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/utils/validators.dart';
import 'package:deepfitness/core/widgets/df_chrome.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Shown at first sign-in to an admin-created account.
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(authControllerProvider.notifier)
          .changePassword(
            currentPassword: _current.text,
            newPassword: _next.text,
          );
    } on RepositoryFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    return Scaffold(
      backgroundColor: p.bg,
      body: GlowBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: DfAppLogo(size: 56, highQuality: true),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'SET YOUR OWN PASSWORD',
                        style: DfText.h1(color: p.text).copyWith(fontSize: 28),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'The gym chose your first password. Replace it with one '
                        'only you know.',
                        style: DfText.body(color: p.textMuted, size: 13),
                      ),
                      const SizedBox(height: 24),
                      DfTextField(
                        fieldKey: const ValueKey('pw-current'),
                        label: 'PASSWORD FROM THE GYM',
                        hint: '••••••••',
                        icon: Icons.lock_outline_rounded,
                        controller: _current,
                        obscure: true,
                        autofillHints: const [AutofillHints.password],
                        textInputAction: TextInputAction.next,
                        validator: validatePassword,
                      ),
                      const SizedBox(height: 16),
                      DfTextField(
                        fieldKey: const ValueKey('pw-new'),
                        label: 'NEW PASSWORD',
                        hint: 'At least 6 characters',
                        icon: Icons.vpn_key_outlined,
                        controller: _next,
                        obscure: true,
                        autofillHints: const [AutofillHints.newPassword],
                        textInputAction: TextInputAction.next,
                        validator: (value) {
                          final error = validatePassword(value);
                          if (error != null) return error;
                          if (value == _current.text) {
                            return 'Choose a password different from the gym one.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      DfTextField(
                        fieldKey: const ValueKey('pw-confirm'),
                        label: 'CONFIRM NEW PASSWORD',
                        hint: 'Repeat your new password',
                        icon: Icons.check_circle_outline_rounded,
                        controller: _confirm,
                        obscure: true,
                        textInputAction: TextInputAction.done,
                        validator: (value) =>
                            validateConfirmPassword(value, _next.text),
                        onFieldSubmitted: (_) => _submit(),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 14),
                        DfBanner(
                          message: _error!,
                          icon: Icons.error_outline_rounded,
                          tone: BannerTone.warning,
                        ),
                      ],
                      const SizedBox(height: 24),
                      PrimaryButton(
                        label: 'SAVE PASSWORD',
                        height: 54,
                        isLoading: _busy,
                        onPressed: _submit,
                      ),
                      const SizedBox(height: 10),
                      SecondaryButton(
                        label: 'SIGN OUT',
                        tone: SecondaryTone.neutral,
                        onPressed: _busy
                            ? null
                            : () => ref
                                  .read(authControllerProvider.notifier)
                                  .signOut(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
