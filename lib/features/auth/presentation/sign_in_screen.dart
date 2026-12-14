import 'package:deepfitness/app/v2_theme.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:deepfitness/core/repositories/repository_failure.dart';
import 'package:deepfitness/core/services/auth_service.dart';
import 'package:deepfitness/core/utils/validators.dart';
import 'package:deepfitness/core/widgets/df_chrome.dart';
import 'package:deepfitness/core/widgets/v2/v2_kit.dart';
import 'package:deepfitness/features/auth/application/auth_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Email and password sign-in for admin-provisioned accounts.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool _obscurePassword = true;
  bool _busy = false;
  bool _showingDeniedDialog = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(webLoginDeniedProvider)) {
        _showAdminOnlyPopup();
      }
      _takeNotSetUpMessage();
    });
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Members are created by the gym, so a sign-in with no member record
  /// is told where to go rather than offered a sign-up.
  void _takeNotSetUpMessage() {
    if (!mounted || !ref.read(accountNotSetUpProvider)) return;
    ref.read(accountNotSetUpProvider.notifier).clear();
    setState(
      () => _error =
          'This account is not set up for the app. Ask at the Deep Fitness '
          'Mysore front desk.',
    );
  }

  Future<void> _showAdminOnlyPopup() async {
    if (_showingDeniedDialog || !mounted) return;
    _showingDeniedDialog = true;
    ref.read(webLoginDeniedProvider.notifier).clear();

    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.admin_panel_settings_outlined, color: context.df.yellow),
            const SizedBox(width: 10),
            const Expanded(child: Text('Staff Portal Only')),
          ],
        ),
        content: const Text(
          'Only Deep Fitness Mysore administrators and trainers can sign in on '
          'the web portal. Please download and use the Deep Fitness Mysore '
          'Android application from the Google Play Store to access your '
          'member account.',
        ),
        actions: [
          PrimaryButton(
            label: 'OK',
            expand: false,
            height: 44,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
    if (mounted) _showingDeniedDialog = false;
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final auth = ref.read(authServiceProvider);
      await auth.signInWithEmail(
        email: _emailController.text,
        password: _passwordController.text,
      );
      if (!mounted) return;

      if (ref.read(isWebPlatformProvider)) {
        var role = await auth.currentRole();
        role ??= await auth.currentRole(refresh: true);
        if (!mounted) return;
        if (!isWebPortalRoleAllowed(role ?? UserRole.member)) {
          ref.read(webLoginDeniedProvider.notifier).show();
          await auth.signOut();
          return;
        }
      }
    } on RepositoryFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.df;
    final isWeb = ref.watch(isWebPlatformProvider);
    ref.listen<bool>(webLoginDeniedProvider, (_, next) {
      if (next) _showAdminOnlyPopup();
    });
    ref.listen<bool>(accountNotSetUpProvider, (_, next) {
      if (next) _takeNotSetUpMessage();
    });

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
                      const Center(
                        child: DfAppLogo(size: 96, highQuality: true),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'DEEP FITNESS\nMYSORE',
                        textAlign: TextAlign.center,
                        style: DfText.h1(color: p.text),
                      ),
                      if (isWeb) ...[
                        const SizedBox(height: 10),
                        Text(
                          'STAFF WEB PORTAL',
                          textAlign: TextAlign.center,
                          style: DfText.eyebrow(
                            color: p.textMuted,
                            size: 11,
                          ).copyWith(letterSpacing: 2.2),
                        ),
                      ],
                      const SizedBox(height: 32),
                      DfTextField(
                        fieldKey: const ValueKey('sign-in-email'),
                        label: 'EMAIL',
                        hint: 'you@example.com',
                        icon: Icons.mail_outline_rounded,
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.next,
                        validator: validateEmail,
                      ),
                      const SizedBox(height: 16),
                      DfTextField(
                        fieldKey: const ValueKey('sign-in-password'),
                        label: 'PASSWORD',
                        hint: '••••••••',
                        icon: Icons.lock_outline_rounded,
                        controller: _passwordController,
                        obscure: _obscurePassword,
                        autofillHints: const [AutofillHints.password],
                        textInputAction: TextInputAction.done,
                        validator: validatePassword,
                        onFieldSubmitted: (_) => _submit(),
                        suffixIcon: IconButton(
                          tooltip: _obscurePassword
                              ? 'Show password'
                              : 'Hide password',
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            color: p.textMuted,
                          ),
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 14),
                        DfBanner(
                          message: _error!,
                          icon: Icons.error_outline_rounded,
                          tone: BannerTone.warning,
                        ),
                      ],
                      const SizedBox(height: 22),
                      PrimaryButton(
                        label: 'SIGN IN',
                        height: 54,
                        icon: Icons.arrow_forward_rounded,
                        isLoading: _busy,
                        onPressed: _submit,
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
