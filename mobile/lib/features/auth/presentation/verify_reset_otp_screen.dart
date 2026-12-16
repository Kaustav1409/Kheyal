import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/router/route_paths.dart';
import '../../../core/theme/kheyal_colors.dart';
import '../../../core/theme/kheyal_spacing.dart';
import '../../../core/widgets/kheyal_button.dart';
import '../../../core/widgets/kheyal_error_banner.dart';
import '../providers/password_recovery_controller.dart';

/// Stitch `05. Password Recovery (Refined)` (`3808413193c6481fa4e51acffc21a948`)
/// — Step 2 of 3: Verify 6-digit email OTP and handle 60-second resend cooldown.
class VerifyResetOtpScreen extends ConsumerStatefulWidget {
  const VerifyResetOtpScreen({super.key});

  @override
  ConsumerState<VerifyResetOtpScreen> createState() =>
      _VerifyResetOtpScreenState();
}

class _VerifyResetOtpScreenState extends ConsumerState<VerifyResetOtpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _otpController = TextEditingController();

  @override
  void dispose() {
    _otpController.dispose();
    super.dispose();
  }

  String? _validateOtp(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      return 'Verification code is required.';
    }
    if (!RegExp(r'^\d{6}$').hasMatch(trimmed)) {
      return 'Enter the 6-digit verification code.';
    }
    return null;
  }

  Future<void> _verify() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final ok = await ref
        .read(passwordRecoveryControllerProvider.notifier)
        .verifyOtp(_otpController.text.trim());

    if (!mounted) return;
    if (ok) {
      context.go(RoutePaths.resetPassword);
    }
  }

  Future<void> _resend() async {
    FocusScope.of(context).unfocus();
    await ref.read(passwordRecoveryControllerProvider.notifier).resendOtp();
  }

  void _changeEmail() {
    ref.read(passwordRecoveryControllerProvider.notifier).clearError();
    context.go(RoutePaths.forgotPassword);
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
    final cooldown = recoveryState.resendCooldownSeconds;
    final email = recoveryState.email ?? '';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !isSubmitting) {
          _changeEmail();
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
                          'Step 2 of 3',
                          style: textTheme.labelSmall?.copyWith(
                            color: KheyalColors.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: KheyalSpacing.md),
                  // Step progress bar (2/3)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(
                      KheyalSpacing.radiusFull,
                    ),
                    child: const LinearProgressIndicator(
                      value: 2 / 3,
                      minHeight: 6,
                      backgroundColor: KheyalColors.surfaceDefault,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        KheyalColors.primaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(height: KheyalSpacing.lg + 4),
                  // Stitch 05 Stage 2 icon badge
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: KheyalColors.secondaryContainer,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(
                        Icons.mark_email_unread_outlined,
                        size: 28,
                        color: KheyalColors.onSecondaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(height: KheyalSpacing.lg),
                  Text(
                    'Check your email.',
                    style: textTheme.headlineLarge?.copyWith(
                      color: KheyalColors.primary,
                    ),
                  ),
                  const SizedBox(height: KheyalSpacing.xs + 2),
                  Text.rich(
                    TextSpan(
                      style: textTheme.bodyMedium?.copyWith(
                        color: KheyalColors.onSurfaceVariant,
                      ),
                      children: [
                        const TextSpan(
                          text: 'Enter the 6-digit recovery code sent to ',
                        ),
                        TextSpan(
                          text: email,
                          style: const TextStyle(
                            color: KheyalColors.onSurface,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const TextSpan(text: '.'),
                      ],
                    ),
                  ),
                  const SizedBox(height: KheyalSpacing.md),
                  // Generic enumeration-resistant info strip matching Stitch 05
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: KheyalColors.surfaceLow,
                      borderRadius: BorderRadius.circular(
                        KheyalSpacing.radiusMd,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 1),
                          child: Icon(
                            Icons.info_outline_rounded,
                            size: 18,
                            color: KheyalColors.primaryContainer,
                          ),
                        ),
                        const SizedBox(width: KheyalSpacing.sm),
                        Expanded(
                          child: Text(
                            recoveryState.infoMessage ??
                                'Enter the 6-digit code from your inbox to continue.',
                            style: textTheme.bodySmall?.copyWith(
                              color: KheyalColors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: KheyalSpacing.lg),
                  if (recoveryState.errorMessage != null) ...[
                    KheyalErrorBanner(message: recoveryState.errorMessage!),
                    const SizedBox(height: KheyalSpacing.md),
                  ],
                  Text(
                    '6-digit verification code',
                    style: textTheme.labelMedium?.copyWith(
                      color: KheyalColors.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: KheyalSpacing.xs + 2),
                  TextFormField(
                    key: const Key('otp_code_field'),
                    controller: _otpController,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    textAlign: TextAlign.center,
                    maxLength: 6,
                    enabled: !isSubmitting,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    style: textTheme.titleLarge?.copyWith(
                      letterSpacing: 10,
                      fontWeight: FontWeight.w700,
                      color: KheyalColors.primary,
                    ),
                    validator: _validateOtp,
                    onChanged: (_) => ref
                        .read(passwordRecoveryControllerProvider.notifier)
                        .clearError(),
                    decoration: InputDecoration(
                      hintText: '000000',
                      counterText: '',
                      errorText: recoveryState.fieldErrors['otp'],
                    ),
                  ),
                  const SizedBox(height: KheyalSpacing.lg),
                  KheyalButton(
                    label: 'Verify code',
                    trailing: const Icon(Icons.verified_user_outlined, size: 18),
                    isLoading: isSubmitting,
                    onPressed: _verify,
                  ),
                  const SizedBox(height: KheyalSpacing.md),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: KheyalSpacing.sm,
                    runSpacing: KheyalSpacing.xs,
                    children: [
                      TextButton.icon(
                        onPressed: recoveryState.canResend ? _resend : null,
                        style: TextButton.styleFrom(
                          foregroundColor: KheyalColors.primaryContainer,
                          minimumSize: const Size(0, 44),
                        ),
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: Text(
                          cooldown > 0
                              ? 'Resend code in ${cooldown}s'
                              : 'Resend code',
                        ),
                      ),
                      TextButton(
                        onPressed: isSubmitting ? null : _changeEmail,
                        style: TextButton.styleFrom(
                          foregroundColor: KheyalColors.onSurfaceVariant,
                          minimumSize: const Size(0, 44),
                        ),
                        child: const Text('Change email'),
                      ),
                    ],
                  ),
                  const SizedBox(height: KheyalSpacing.lg),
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
