import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/router/route_paths.dart';
import '../../../core/theme/kheyal_colors.dart';
import '../../../core/theme/kheyal_spacing.dart';
import '../../../core/widgets/kheyal_ambient_background.dart';
import '../../../core/widgets/kheyal_button.dart';
import '../../../core/widgets/kheyal_card.dart';
import '../../../core/widgets/kheyal_error_banner.dart';
import '../../../core/widgets/kheyal_text_field.dart';
import '../providers/auth_controller.dart';
import 'widgets/auth_brand_header.dart';
import 'widgets/google_placeholder_button.dart';

/// Stitch `04. Sign Up (Refined)` (`f8d4877a190e46669093c4b5f75ccd06`) and inline
/// `04b. Sign Up — Validation & Success State (Refined)` (`d0fcb39f5d4c42b5b4042f13db939c19`).
///
/// Per owner decision for Milestone M1, registration collects Email + Password
/// only (`display_name` database support is deferred to Milestone M3).
class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key});

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  bool get _hasMinLength => _passwordController.text.length >= 8;

  bool get _passwordsMatch =>
      _confirmPasswordController.text.isNotEmpty &&
      _passwordController.text == _confirmPasswordController.text;

  String? _validateEmail(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      return 'Email is required.';
    }
    if (!trimmed.contains('@') || !trimmed.contains('.')) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    final password = value ?? '';
    if (password.isEmpty) {
      return 'Password is required.';
    }
    if (password.length < 8) {
      return 'Password must be at least 8 characters.';
    }
    if (password.length > 100) {
      return 'Password must not exceed 100 characters.';
    }
    return null;
  }

  String? _validateConfirmPassword(String? value) {
    if ((value ?? '').isEmpty) {
      return 'Please confirm your password.';
    }
    if (value != _passwordController.text) {
      return 'Passwords do not match.';
    }
    return null;
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    await ref.read(authControllerProvider.notifier).signup(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
  }

  void _goToLogin() {
    ref.read(authControllerProvider.notifier).clearError();
    context.go(RoutePaths.login);
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final textTheme = Theme.of(context).textTheme;
    final isSubmitting = authState.isSubmitting;

    return Scaffold(
      body: KheyalAmbientBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: KheyalSpacing.screenPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: KheyalSpacing.sm),
                const AuthBrandHeader(
                  title: 'Create your account',
                  subtitle: 'Start organizing your deadlines in one calm place.',
                ),
                const SizedBox(height: KheyalSpacing.lg),
                KheyalCard(
                  padding: const EdgeInsets.all(KheyalSpacing.lg - 4),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (authState.errorMessage != null) ...[
                          KheyalErrorBanner(message: authState.errorMessage!),
                          const SizedBox(height: KheyalSpacing.md),
                        ],
                        KheyalTextField(
                          label: 'Email',
                          controller: _emailController,
                          hintText: 'student@college.edu',
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          enabled: !isSubmitting,
                          errorText: authState.fieldErrors['email'],
                          validator: _validateEmail,
                          onChanged: (_) =>
                              ref.read(authControllerProvider.notifier).clearError(),
                        ),
                        const SizedBox(height: KheyalSpacing.md),
                        KheyalTextField(
                          label: 'Password',
                          controller: _passwordController,
                          hintText: 'At least 8 characters',
                          obscureText: _obscurePassword,
                          textInputAction: TextInputAction.next,
                          enabled: !isSubmitting,
                          errorText: authState.fieldErrors['password'],
                          validator: _validatePassword,
                          onChanged: (_) {
                            setState(() {});
                            ref.read(authControllerProvider.notifier).clearError();
                          },
                          suffixIcon: IconButton(
                            tooltip: _obscurePassword
                                ? 'Show password'
                                : 'Hide password',
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              color: KheyalColors.secondary,
                            ),
                            onPressed: isSubmitting
                                ? null
                                : () {
                                    setState(() {
                                      _obscurePassword = !_obscurePassword;
                                    });
                                  },
                          ),
                        ),
                        const SizedBox(height: KheyalSpacing.md),
                        KheyalTextField(
                          label: 'Confirm Password',
                          controller: _confirmPasswordController,
                          hintText: 'Re-enter your password',
                          obscureText: _obscureConfirm,
                          textInputAction: TextInputAction.done,
                          enabled: !isSubmitting,
                          validator: _validateConfirmPassword,
                          onChanged: (_) {
                            setState(() {});
                            ref.read(authControllerProvider.notifier).clearError();
                          },
                          suffixIcon: IconButton(
                            tooltip: _obscureConfirm
                                ? 'Show confirm password'
                                : 'Hide confirm password',
                            icon: Icon(
                              _obscureConfirm
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              color: KheyalColors.secondary,
                            ),
                            onPressed: isSubmitting
                                ? null
                                : () {
                                    setState(() {
                                      _obscureConfirm = !_obscureConfirm;
                                    });
                                  },
                          ),
                        ),
                        const SizedBox(height: KheyalSpacing.sm + 4),
                        _PasswordRuleItem(
                          met: _hasMinLength,
                          label: 'At least 8 characters',
                        ),
                        const SizedBox(height: KheyalSpacing.xs),
                        _PasswordRuleItem(
                          met: _passwordsMatch,
                          label: 'Passwords match',
                        ),
                        const SizedBox(height: KheyalSpacing.lg),
                        KheyalButton(
                          label: 'Create Account',
                          isLoading: isSubmitting,
                          onPressed: _submit,
                        ),
                        const SizedBox(height: KheyalSpacing.md),
                        Row(
                          children: [
                            const Expanded(child: Divider()),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: KheyalSpacing.sm + 4,
                              ),
                              child: Text(
                                'or',
                                style: textTheme.bodySmall?.copyWith(
                                  color: KheyalColors.secondary,
                                ),
                              ),
                            ),
                            const Expanded(child: Divider()),
                          ],
                        ),
                        const SizedBox(height: KheyalSpacing.md),
                        GooglePlaceholderButton(enabled: !isSubmitting),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: KheyalSpacing.lg),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Already have an account?',
                      style: textTheme.bodyMedium?.copyWith(
                        color: KheyalColors.onSurfaceVariant,
                      ),
                    ),
                    TextButton(
                      onPressed: isSubmitting ? null : _goToLogin,
                      child: const Text('Log in'),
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

class _PasswordRuleItem extends StatelessWidget {
  const _PasswordRuleItem({
    required this.met,
    required this.label,
  });

  final bool met;
  final String label;

  @override
  Widget build(BuildContext context) {
    final color = met ? KheyalColors.primary : KheyalColors.secondary;

    return Row(
      children: [
        Icon(
          met ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
          size: 16,
          color: color,
        ),
        const SizedBox(width: KheyalSpacing.sm),
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: color,
                  fontWeight: met ? FontWeight.w600 : FontWeight.w400,
                ),
          ),
        ),
      ],
    );
  }
}
