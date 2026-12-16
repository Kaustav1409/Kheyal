import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kheyal_mobile/app.dart';
import 'package:kheyal_mobile/core/network/api_exception.dart';
import 'package:kheyal_mobile/core/router/app_router.dart';
import 'package:kheyal_mobile/core/router/route_paths.dart';
import 'package:kheyal_mobile/core/storage/secure_token_storage.dart';
import 'package:kheyal_mobile/features/auth/data/password_recovery_repository.dart';
import 'package:kheyal_mobile/features/auth/presentation/forgot_password_screen.dart';
import 'package:kheyal_mobile/features/auth/presentation/login_screen.dart';
import 'package:kheyal_mobile/features/auth/presentation/reset_password_screen.dart';
import 'package:kheyal_mobile/features/auth/presentation/verify_reset_otp_screen.dart';
import 'package:kheyal_mobile/features/auth/providers/auth_controller.dart';
import 'package:kheyal_mobile/features/auth/providers/password_recovery_controller.dart';

class _WidgetFakeTokenStorage implements TokenStorage {
  _WidgetFakeTokenStorage({this.onboarding = true});

  String? token;
  bool onboarding;

  @override
  Future<void> deleteToken() async => token = null;

  @override
  Future<bool> readOnboardingCompleted() async => onboarding;

  @override
  Future<String?> readToken() async => token;

  @override
  Future<void> writeOnboardingCompleted(bool value) async => onboarding = value;

  @override
  Future<void> writeToken(String value) async => token = value;
}

class _WidgetFakePasswordRecoveryRepository
    implements PasswordRecoveryRepository {
  int requestCalls = 0;
  int verifyCalls = 0;
  int resetCalls = 0;

  Object? requestError;
  Object? verifyError;
  Object? resetError;

  Completer<String>? requestCompleter;
  Completer<VerifyResetOtpResult>? verifyCompleter;
  Completer<String>? resetCompleter;

  @override
  Future<String> requestPasswordReset({required String email}) async {
    requestCalls++;
    if (requestCompleter != null) return requestCompleter!.future;
    if (requestError != null) throw requestError!;
    return 'If an account exists for that email, a 6-digit recovery code has been sent.';
  }

  @override
  Future<VerifyResetOtpResult> verifyResetOtp({
    required String email,
    required String otp,
  }) async {
    verifyCalls++;
    if (verifyCompleter != null) return verifyCompleter!.future;
    if (verifyError != null) throw verifyError!;
    return VerifyResetOtpResult(
      resetToken: 'c' * 64,
      expiresAt: DateTime.utc(2026, 12, 17, 10, 30),
    );
  }

  @override
  Future<String> resetPassword({
    required String resetToken,
    required String password,
  }) async {
    resetCalls++;
    if (resetCompleter != null) return resetCompleter!.future;
    if (resetError != null) throw resetError!;
    return 'Password updated successfully. Please log in.';
  }
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

void main() {
  group('M3.5.4 Password Recovery Screens (Stitch Screen 05)', () {
    testWidgets(
      'completes full flow: Login -> ForgotPassword -> VerifyResetOtp -> ResetPassword -> Login with SnackBar',
      (tester) async {
        _setViewport(tester, const Size(393, 852));
        final repo = _WidgetFakePasswordRecoveryRepository();
        final storage = _WidgetFakeTokenStorage(onboarding: true);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              splashMinDurationProvider.overrideWithValue(Duration.zero),
              tokenStorageProvider.overrideWithValue(storage),
              passwordRecoveryRepositoryProvider.overrideWithValue(repo),
              recoveryResendCooldownSecondsProvider.overrideWithValue(2),
              recoveryCooldownTickProvider.overrideWithValue(
                const Duration(seconds: 1),
              ),
            ],
            child: const KheyalApp(useGoogleFonts: false),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);

        // Tap "Forgot password?" on LoginScreen -> navigates to ForgotPasswordScreen
        await tester.tap(find.text('Forgot password?'));
        await tester.pumpAndSettle();
        expect(find.byType(ForgotPasswordScreen), findsOneWidget);
        expect(find.text('Step 1 of 3'), findsOneWidget);
        expect(find.text('Forgot your password?'), findsOneWidget);

        // Empty & invalid email validation
        await tester.tap(find.text('Send code'));
        await tester.pump();
        expect(find.text('Email is required.'), findsOneWidget);

        await tester.enterText(find.byType(TextFormField).first, 'invalid');
        await tester.tap(find.text('Send code'));
        await tester.pump();
        expect(find.text('Enter a valid email address.'), findsOneWidget);

        // Valid email -> loading state -> Step 2
        final reqCompleter = Completer<String>();
        repo.requestCompleter = reqCompleter;
        await tester.enterText(
          find.byType(TextFormField).first,
          'student@college.edu',
        );
        await tester.tap(find.text('Send code'));
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        reqCompleter.complete(
          'If an account exists for that email, a 6-digit recovery code has been sent.',
        );
        repo.requestCompleter = null;
        await tester.pumpAndSettle();

        expect(find.byType(VerifyResetOtpScreen), findsOneWidget);
        expect(find.text('Step 2 of 3'), findsOneWidget);
        expect(find.text('Check your email.'), findsOneWidget);
        expect(find.textContaining('Resend code in'), findsOneWidget);

        // Wait 2 seconds for cooldown -> Resend code activates & calls repo
        await tester.pump(const Duration(seconds: 2));
        expect(find.text('Resend code'), findsOneWidget);
        await tester.tap(find.text('Resend code'));
        await tester.pumpAndSettle();
        expect(repo.requestCalls, 2);

        // OTP validation: < 6 digits rejected, > 6 digits truncated to 6
        await tester.enterText(find.byKey(const Key('otp_code_field')), '123');
        await tester.tap(find.text('Verify code'));
        await tester.pump();
        expect(find.text('Enter the 6-digit verification code.'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('otp_code_field')),
          '04829199',
        );
        final otpField =
            tester.widget<TextFormField>(find.byKey(const Key('otp_code_field')));
        expect(otpField.controller?.text, '048291');

        // Verify valid OTP -> Step 3
        await tester.tap(find.text('Verify code'));
        await tester.pumpAndSettle();
        expect(find.byType(ResetPasswordScreen), findsOneWidget);
        expect(find.text('Step 3 of 3'), findsOneWidget);
        expect(find.text('Create a new password.'), findsOneWidget);

        // Password validation: < 8, > 100, mismatch
        await tester.enterText(find.byType(TextFormField).at(0), 'short');
        await tester.enterText(find.byType(TextFormField).at(1), 'short');
        await tester.tap(find.text('Update password'));
        await tester.pump();
        expect(
          find.text('Password must be at least 8 characters.'),
          findsOneWidget,
        );

        await tester.enterText(find.byType(TextFormField).at(0), 'A' * 101);
        await tester.enterText(find.byType(TextFormField).at(1), 'A' * 101);
        await tester.tap(find.text('Update password'));
        await tester.pump();
        expect(
          find.text('Password must not exceed 100 characters.'),
          findsOneWidget,
        );

        await tester.enterText(
          find.byType(TextFormField).at(0),
          'NewStrongPass123!',
        );
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'MismatchPass123!',
        );
        await tester.tap(find.text('Update password'));
        await tester.pump();
        expect(find.text('Passwords do not match.'), findsOneWidget);

        // Valid password submit -> navigates to LoginScreen with SnackBar
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'NewStrongPass123!',
        );
        await tester.tap(find.text('Update password'));
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(
          find.text('Password updated successfully. Please log in.'),
          findsOneWidget,
        );
        expect(repo.resetCalls, 1);
      },
    );

    testWidgets(
      'displays error banners for 400 invalid OTP, 429 rate-limit, and expired reset token, and invalidates token on back navigation',
      (tester) async {
        _setViewport(tester, const Size(393, 852));
        final repo = _WidgetFakePasswordRecoveryRepository();
        final storage = _WidgetFakeTokenStorage(onboarding: true);
        final container = ProviderContainer(
          overrides: [
            splashMinDurationProvider.overrideWithValue(Duration.zero),
            tokenStorageProvider.overrideWithValue(storage),
            passwordRecoveryRepositoryProvider.overrideWithValue(repo),
            recoveryResendCooldownSecondsProvider.overrideWithValue(0),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const KheyalApp(useGoogleFonts: false),
          ),
        );
        await tester.pumpAndSettle();

        // Start recovery
        await tester.tap(find.text('Forgot password?'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextFormField).first,
          'student@college.edu',
        );
        await tester.tap(find.text('Send code'));
        await tester.pumpAndSettle();

        // 400 invalid/expired OTP error banner
        repo.verifyError = const ApiException(
          message: 'Invalid or expired verification code.',
          statusCode: 400,
        );
        await tester.enterText(
          find.byKey(const Key('otp_code_field')),
          '000000',
        );
        await tester.tap(find.text('Verify code'));
        await tester.pumpAndSettle();
        expect(
          find.text('Invalid or expired verification code.'),
          findsOneWidget,
        );

        // 429 rate-limited resend error banner
        repo.requestError = const ApiException(
          message: 'Too many password recovery requests. Please try again later.',
          statusCode: 429,
          isRateLimited: true,
        );
        await tester.tap(find.text('Resend code'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Too many password recovery requests. Please try again later.',
          ),
          findsOneWidget,
        );

        // Succeed verification -> Step 3 -> test expired reset token 400
        repo.verifyError = null;
        repo.requestError = null;
        await tester.tap(find.text('Verify code'));
        await tester.pumpAndSettle();
        expect(find.byType(ResetPasswordScreen), findsOneWidget);
        expect(
          container.read(passwordRecoveryControllerProvider).hasResetToken,
          isTrue,
        );

        repo.resetError = const ApiException(
          message: 'Reset session is invalid or has expired.',
          statusCode: 400,
        );
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'NewStrongPass123!',
        );
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'NewStrongPass123!',
        );
        await tester.tap(find.text('Update password'));
        await tester.pumpAndSettle();
        expect(
          find.text('Reset session is invalid or has expired.'),
          findsOneWidget,
        );

        // Back button on Step 3 invalidates resetToken and returns to Step 2
        await tester.ensureVisible(find.text('Back'));
        await tester.tap(find.text('Back'));
        await tester.pumpAndSettle();
        expect(find.byType(VerifyResetOtpScreen), findsOneWidget);
        expect(
          container.read(passwordRecoveryControllerProvider).hasResetToken,
          isFalse,
        );

        // Direct navigation to /reset-password without resetToken redirects safely
        container.read(appRouterProvider).go(RoutePaths.resetPassword);
        await tester.pumpAndSettle();
        expect(find.byType(ForgotPasswordScreen), findsOneWidget);
      },
    );

    testWidgets(
      'renders all 3 recovery screens cleanly without overflow at 320x568 and 393x852',
      (tester) async {
        for (final size in const [Size(320, 568), Size(393, 852)]) {
          _setViewport(tester, size);
          final repo = _WidgetFakePasswordRecoveryRepository();
          final storage = _WidgetFakeTokenStorage(onboarding: true);

          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey(size),
              overrides: [
                splashMinDurationProvider.overrideWithValue(Duration.zero),
                tokenStorageProvider.overrideWithValue(storage),
                passwordRecoveryRepositoryProvider.overrideWithValue(repo),
                recoveryResendCooldownSecondsProvider.overrideWithValue(0),
              ],
              child: const KheyalApp(useGoogleFonts: false),
            ),
          );
          await tester.pumpAndSettle();

          await tester.ensureVisible(find.text('Forgot password?'));
          await tester.tap(find.text('Forgot password?'));
          await tester.pumpAndSettle();
          expect(find.byType(ForgotPasswordScreen), findsOneWidget);
          expect(tester.takeException(), isNull);

          await tester.enterText(
            find.byType(TextFormField).first,
            'student@college.edu',
          );
          await tester.ensureVisible(find.text('Send code'));
          await tester.tap(find.text('Send code'));
          await tester.pumpAndSettle();
          expect(find.byType(VerifyResetOtpScreen), findsOneWidget);
          expect(tester.takeException(), isNull);

          await tester.enterText(
            find.byKey(const Key('otp_code_field')),
            '123456',
          );
          await tester.ensureVisible(find.text('Verify code'));
          await tester.tap(find.text('Verify code'));
          await tester.pumpAndSettle();
          expect(find.byType(ResetPasswordScreen), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      },
    );
  });
}
