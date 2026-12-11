import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/router/route_paths.dart';
import '../../../core/theme/kheyal_colors.dart';
import '../../../core/theme/kheyal_spacing.dart';
import '../../../core/widgets/kheyal_button.dart';
import '../../../core/widgets/kheyal_error_banner.dart';
import '../../../core/widgets/kheyal_text_field.dart';
import '../providers/auth_controller.dart';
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
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String? _validateName(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      return 'Full name is required.';
    }
    if (trimmed.length > 120) {
      return 'Name must not exceed 120 characters.';
    }
    return null;
  }

  int get _passwordStrengthSegments {
    final p = _passwordController.text;
    if (p.isEmpty) return 0;
    var score = 1;
    if (p.length >= 8) score++;
    if (RegExp(r'[A-Za-z]').hasMatch(p) && RegExp(r'\d').hasMatch(p)) score++;
    if (p.length >= 12 || RegExp(r'[^A-Za-z0-9]').hasMatch(p)) score++;
    return score.clamp(0, 4);
  }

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
          displayName: _nameController.text.trim(),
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
    final strength = _passwordStrengthSegments;

    return Scaffold(
      backgroundColor: KheyalColors.surface,
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.symmetric(
            horizontal: KheyalSpacing.screenMargin,
            vertical: KheyalSpacing.lg,
          ),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top-left brand mark matching Stitch 04
                Row(
                  children: [
                    ClipOval(
                      child: Image.asset(
                        'assets/images/kheyal_logo_circle.png',
                        width: 40,
                        height: 40,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: KheyalSpacing.sm + 2),
                    Text(
                      'Kheyal',
                      style: textTheme.titleLarge?.copyWith(
                        color: KheyalColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: KheyalSpacing.lg),
                Text(
                  'Create your Kheyal account.',
                  style: textTheme.headlineMedium?.copyWith(
                    fontSize: 28,
                    height: 34 / 28,
                    color: KheyalColors.primary,
                  ),
                ),
                const SizedBox(height: KheyalSpacing.xs + 2),
                Text(
                  'One space for everything you want to learn and achieve.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: KheyalColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: KheyalSpacing.lg),
                if (authState.errorMessage != null) ...[
                  KheyalErrorBanner(message: authState.errorMessage!),
                  const SizedBox(height: KheyalSpacing.md),
                ],
                KheyalTextField(
                  label: 'Full name',
                  controller: _nameController,
                  hintText: 'Your Name',
                  keyboardType: TextInputType.name,
                  textInputAction: TextInputAction.next,
                  enabled: !isSubmitting,
                  errorText: authState.fieldErrors['displayName'],
                  validator: _validateName,
                  onChanged: (_) =>
                      ref.read(authControllerProvider.notifier).clearError(),
                  prefixIcon: const Icon(
                    Icons.person_outline_rounded,
                    size: 20,
                    color: KheyalColors.outline,
                  ),
                ),
                const SizedBox(height: KheyalSpacing.md + 2),
                KheyalTextField(
                  label: 'Email address',
                  controller: _emailController,
                  hintText: 'student@college.edu',
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  enabled: !isSubmitting,
                  errorText: authState.fieldErrors['email'],
                  validator: _validateEmail,
                  onChanged: (_) =>
                      ref.read(authControllerProvider.notifier).clearError(),
                  prefixIcon: const Icon(
                    Icons.mail_outline_rounded,
                    size: 20,
                    color: KheyalColors.outline,
                  ),
                ),
                const SizedBox(height: KheyalSpacing.md + 2),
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
                  prefixIcon: const Icon(
                    Icons.lock_outline_rounded,
                    size: 20,
                    color: KheyalColors.outline,
                  ),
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
                const SizedBox(height: KheyalSpacing.sm),
                // 4-segment password strength bar matching Stitch 04
                Row(
                  children: [
                    for (var i = 0; i < 4; i++) ...[
                      Expanded(
                        child: Container(
                          height: 4,
                          decoration: BoxDecoration(
                            color: i < strength
                                ? KheyalColors.primaryContainer
                                : KheyalColors.surfaceHighest,
                            borderRadius: BorderRadius.circular(
                              KheyalSpacing.radiusFull,
                            ),
                          ),
                        ),
                      ),
                      if (i < 3) const SizedBox(width: 6),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Use 8+ characters with a mix of letters & numbers',
                  style: textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    color: KheyalColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: KheyalSpacing.md + 2),
                KheyalTextField(
                  label: 'Confirm password',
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
                  prefixIcon: const Icon(
                    Icons.verified_user_outlined,
                    size: 20,
                    color: KheyalColors.outline,
                  ),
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
                const SizedBox(height: KheyalSpacing.lg + 4),
                KheyalButton(
                  label: 'Create Account',
                  trailing: const Icon(Icons.arrow_forward_rounded, size: 18),
                  isLoading: isSubmitting,
                  onPressed: _submit,
                ),
                const SizedBox(height: KheyalSpacing.md + 4),
                Row(
                  children: [
                    Expanded(
                      child: Divider(
                        color:
                            KheyalColors.outlineVariant.withValues(alpha: 0.6),
                      ),
                    ),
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
                    Expanded(
                      child: Divider(
                        color:
                            KheyalColors.outlineVariant.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: KheyalSpacing.md + 4),
                GooglePlaceholderButton(enabled: !isSubmitting),
                const SizedBox(height: KheyalSpacing.lg + 4),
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
                      style: TextButton.styleFrom(
                        foregroundColor: KheyalColors.primaryContainer,
                      ),
                      child: const Text('Log In'),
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
