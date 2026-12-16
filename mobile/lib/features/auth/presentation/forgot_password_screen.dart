import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/router/route_paths.dart';
import '../../../core/theme/kheyal_colors.dart';
import '../../../core/theme/kheyal_spacing.dart';
import '../../../core/widgets/kheyal_button.dart';
import '../../../core/widgets/kheyal_error_banner.dart';
import '../../../core/widgets/kheyal_text_field.dart';
import '../providers/password_recovery_controller.dart';

/// Stitch `05. Password Recovery (Refined)` (`3808413193c6481fa4e51acffc21a948`)
/// — Step 1 of 3: Request 6-digit recovery OTP by email.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final existingEmail = ref.read(passwordRecoveryControllerProvider).email;
    if (existingEmail != null && existingEmail.isNotEmpty) {
      _emailController.text = existingEmail;
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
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

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final ok = await ref
        .read(passwordRecoveryControllerProvider.notifier)
        .requestOtp(_emailController.text.trim());

    if (!mounted) return;
    if (ok) {
      context.go(RoutePaths.verifyResetOtp);
    }
  }

  void _backToLogin() {
    ref.read(passwordRecoveryControllerProvider.notifier).resetFlow();
    context.go(RoutePaths.login);
  }

  @override
  Widget build(BuildContext context) {
    final recoveryState = ref.watch(passwordRecoveryControllerProvider);
    final textTheme = Theme.of(context).textTheme;
    final isSubmitting = recoveryState.isSubmitting;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !isSubmitting) {
          _backToLogin();
        }
      },
      child: Scaffold(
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
                  // Top header row matching Stitch 05 (logo + brand + step pill)
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: KheyalSpacing.sm,
                    runSpacing: KheyalSpacing.xs,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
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
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: KheyalColors.surfaceDefault,
                          borderRadius: BorderRadius.circular(
                            KheyalSpacing.radiusFull,
                          ),
                        ),
                        child: Text(
                          'Step 1 of 3',
                          style: textTheme.labelSmall?.copyWith(
                            color: KheyalColors.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: KheyalSpacing.md),
                  // Step progress bar (1/3)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(
                      KheyalSpacing.radiusFull,
                    ),
                    child: const LinearProgressIndicator(
                      value: 1 / 3,
                      minHeight: 6,
                      backgroundColor: KheyalColors.surfaceDefault,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        KheyalColors.primaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(height: KheyalSpacing.lg + 4),
                  // Stitch 05 Stage 1 icon badge
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: KheyalColors.primaryFixed,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(
                        Icons.lock_reset_rounded,
                        size: 28,
                        color: KheyalColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: KheyalSpacing.lg),
                  Text(
                    'Forgot your password?',
                    style: textTheme.headlineLarge?.copyWith(
                      color: KheyalColors.primary,
                    ),
                  ),
                  const SizedBox(height: KheyalSpacing.xs + 2),
                  Text(
                    "Don't worry. Enter your email address and we'll send you a 6-digit code to reset your Kheyal password.",
                    style: textTheme.bodyMedium?.copyWith(
                      color: KheyalColors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: KheyalSpacing.lg + 4),
                  if (recoveryState.errorMessage != null) ...[
                    KheyalErrorBanner(message: recoveryState.errorMessage!),
                    const SizedBox(height: KheyalSpacing.md),
                  ],
                  KheyalTextField(
                    label: 'Email address',
                    controller: _emailController,
                    hintText: 'you@example.com',
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.done,
                    enabled: !isSubmitting,
                    errorText: recoveryState.fieldErrors['email'],
                    validator: _validateEmail,
                    onChanged: (_) => ref
                        .read(passwordRecoveryControllerProvider.notifier)
                        .clearError(),
                    prefixIcon: const Icon(
                      Icons.mail_outline_rounded,
                      size: 20,
                      color: KheyalColors.outline,
                    ),
                  ),
                  const SizedBox(height: KheyalSpacing.lg),
                  KheyalButton(
                    label: 'Send code',
                    trailing: const Icon(Icons.arrow_forward_rounded, size: 18),
                    isLoading: isSubmitting,
                    onPressed: _submit,
                  ),
                  const SizedBox(height: KheyalSpacing.xl),
                  Center(
                    child: TextButton.icon(
                      onPressed: isSubmitting ? null : _backToLogin,
                      style: TextButton.styleFrom(
                        foregroundColor: KheyalColors.primary,
                        minimumSize: const Size(0, 44),
                      ),
                      icon: const Icon(
                        Icons.keyboard_backspace_rounded,
                        size: 18,
                      ),
                      label: const Text('Back to Log in'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
