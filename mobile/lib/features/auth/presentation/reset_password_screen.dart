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
/// — Step 3 of 3: Create and confirm a new password using the single-use
/// in-memory reset token.
class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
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

    final message = await ref
        .read(passwordRecoveryControllerProvider.notifier)
        .submitNewPassword(_passwordController.text);

    if (!mounted) return;
    if (message != null) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            message.isNotEmpty
                ? message
                : 'Password updated successfully. Please log in.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      context.go(RoutePaths.login);
    }
  }

  void _backToVerify() {
    // Security: invalidate resetToken when backing out of Step 3 so a token
    // is never reused after abandoning or backing out of password reset.
    final controller = ref.read(passwordRecoveryControllerProvider.notifier);
    final hasEmail = ref.read(passwordRecoveryControllerProvider).hasEmail;
    controller.invalidateResetToken();
    context.go(hasEmail ? RoutePaths.verifyResetOtp : RoutePaths.forgotPassword);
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
    final strength = _passwordStrengthSegments;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !isSubmitting) {
          _backToVerify();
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
                  // Top header row matching Stitch 05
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
                          'Step 3 of 3',
                          style: textTheme.labelSmall?.copyWith(
                            color: KheyalColors.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: KheyalSpacing.md),
                  // Step progress bar (3/3)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(
                      KheyalSpacing.radiusFull,
                    ),
                    child: const LinearProgressIndicator(
                      value: 1.0,
                      minHeight: 6,
                      backgroundColor: KheyalColors.surfaceDefault,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        KheyalColors.primaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(height: KheyalSpacing.lg + 4),
                  // Stitch 05 Stage 3 icon badge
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
                        Icons.password_rounded,
                        size: 28,
                        color: KheyalColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: KheyalSpacing.lg),
                  Text(
                    'Create a new password.',
                    style: textTheme.headlineLarge?.copyWith(
                      color: KheyalColors.primary,
                    ),
                  ),
                  const SizedBox(height: KheyalSpacing.xs + 2),
                  Text(
                    "Choose a strong password you haven't used before on Kheyal.",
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
                    label: 'New password',
                    controller: _passwordController,
                    hintText: 'At least 8 characters',
                    obscureText: _obscurePassword,
                    textInputAction: TextInputAction.next,
                    enabled: !isSubmitting,
                    errorText: recoveryState.fieldErrors['password'],
                    validator: _validatePassword,
                    onChanged: (_) {
                      setState(() {});
                      ref
                          .read(passwordRecoveryControllerProvider.notifier)
                          .clearError();
                    },
                    prefixIcon: const Icon(
                      Icons.lock_outline_rounded,
                      size: 20,
                      color: KheyalColors.outline,
                    ),
                    suffixIcon: IconButton(
                      tooltip:
                          _obscurePassword ? 'Show password' : 'Hide password',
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
                  // 4-segment password strength bar matching Stitch 05 & SignupScreen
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
                      ref
                          .read(passwordRecoveryControllerProvider.notifier)
                          .clearError();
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
                    label: 'Update password',
                    trailing: const Icon(Icons.check_rounded, size: 18),
                    isLoading: isSubmitting,
                    onPressed: _submit,
                  ),
                  const SizedBox(height: KheyalSpacing.lg),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: KheyalSpacing.md,
                    children: [
                      TextButton.icon(
                        onPressed: isSubmitting ? null : _backToVerify,
                        style: TextButton.styleFrom(
                          foregroundColor: KheyalColors.onSurfaceVariant,
                          minimumSize: const Size(0, 44),
                        ),
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        label: const Text('Back'),
                      ),
                      TextButton.icon(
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
                    ],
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
