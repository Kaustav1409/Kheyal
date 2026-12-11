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

/// Stitch `03. Login (Refined)` (`4b78200ff5474ada8b232f3dc613150b`) and inline
/// `03b. Login — Error & Loading State (Refined)` (`9f850a83617848348381b08d927525d0`).
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _rememberMe = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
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
    if ((value ?? '').isEmpty) {
      return 'Password is required.';
    }
    return null;
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    await ref.read(authControllerProvider.notifier).login(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
  }

  void _showForgotPasswordNotice() {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      const SnackBar(
        content: Text(
          'Password recovery is scheduled for Milestone M3.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _goToSignup() {
    ref.read(authControllerProvider.notifier).clearError();
    context.go(RoutePaths.signup);
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final textTheme = Theme.of(context).textTheme;
    final isSubmitting = authState.isSubmitting;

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
                const SizedBox(height: KheyalSpacing.xs),
                // Standalone circular brand logo (56×56) matching Stitch 03
                Align(
                  alignment: Alignment.centerLeft,
                  child: ClipOval(
                    child: Image.asset(
                      'assets/images/kheyal_logo_circle.png',
                      width: 56,
                      height: 56,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                const SizedBox(height: KheyalSpacing.lg),
                Text(
                  'Welcome back.',
                  style: textTheme.headlineLarge?.copyWith(
                    color: KheyalColors.onSurface,
                  ),
                ),
                const SizedBox(height: KheyalSpacing.xs + 2),
                Text(
                  'Your learning space is ready when you are.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: KheyalColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: KheyalSpacing.lg + 4),
                if (authState.errorMessage != null) ...[
                  KheyalErrorBanner(message: authState.errorMessage!),
                  const SizedBox(height: KheyalSpacing.md),
                ],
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
                  hintText: 'Enter your password',
                  obscureText: _obscurePassword,
                  textInputAction: TextInputAction.done,
                  enabled: !isSubmitting,
                  errorText: authState.fieldErrors['password'],
                  validator: _validatePassword,
                  onChanged: (_) =>
                      ref.read(authControllerProvider.notifier).clearError(),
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
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(
                        KheyalSpacing.radiusSm,
                      ),
                      onTap: isSubmitting
                          ? null
                          : () => setState(() => _rememberMe = !_rememberMe),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Checkbox(
                            value: _rememberMe,
                            onChanged: isSubmitting
                                ? null
                                : (val) => setState(
                                      () => _rememberMe = val ?? false,
                                    ),
                            visualDensity: VisualDensity.compact,
                            activeColor: KheyalColors.primaryContainer,
                          ),
                          Text(
                            'Remember me',
                            style: textTheme.bodySmall?.copyWith(
                              color: KheyalColors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed:
                          isSubmitting ? null : _showForgotPasswordNotice,
                      style: TextButton.styleFrom(
                        foregroundColor: KheyalColors.primaryContainer,
                      ),
                      child: const Text('Forgot password?'),
                    ),
                  ],
                ),
                const SizedBox(height: KheyalSpacing.md),
                KheyalButton(
                  label: 'Log In',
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
                const SizedBox(height: KheyalSpacing.xl),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'New to Kheyal?',
                      style: textTheme.bodyMedium?.copyWith(
                        color: KheyalColors.onSurfaceVariant,
                      ),
                    ),
                    TextButton(
                      onPressed: isSubmitting ? null : _goToSignup,
                      style: TextButton.styleFrom(
                        foregroundColor: KheyalColors.primaryContainer,
                      ),
                      child: const Text('Create an account'),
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
