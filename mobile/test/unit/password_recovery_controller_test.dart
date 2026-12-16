import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kheyal_mobile/core/network/api_exception.dart';
import 'package:kheyal_mobile/core/network/dio_client.dart';
import 'package:kheyal_mobile/core/storage/secure_token_storage.dart';
import 'package:kheyal_mobile/features/auth/data/password_recovery_repository.dart';
import 'package:kheyal_mobile/features/auth/providers/password_recovery_controller.dart';

class _MemoryTokenStorage implements TokenStorage {
  String? token;
  bool onboarding = true;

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

class _FakePasswordRecoveryRepository implements PasswordRecoveryRepository {
  int requestCalls = 0;
  int verifyCalls = 0;
  int resetCalls = 0;

  String? lastRequestEmail;
  String? lastVerifyEmail;
  String? lastVerifyOtp;
  String? lastResetToken;
  String? lastResetPassword;

  String nextForgotMessage =
      'If an account exists for that email, a 6-digit recovery code has been sent.';
  VerifyResetOtpResult nextVerifyResult = VerifyResetOtpResult(
    resetToken: 'a' * 64,
    expiresAt: DateTime.utc(2026, 12, 17, 10, 0),
  );
  String nextResetMessage = 'Password updated successfully. Please log in.';

  Object? requestError;
  Object? verifyError;
  Object? resetError;

  Completer<String>? requestCompleter;
  Completer<VerifyResetOtpResult>? verifyCompleter;
  Completer<String>? resetCompleter;

  @override
  Future<String> requestPasswordReset({required String email}) async {
    requestCalls++;
    lastRequestEmail = email;
    if (requestCompleter != null) {
      return requestCompleter!.future;
    }
    if (requestError != null) {
      throw requestError!;
    }
    return nextForgotMessage;
  }

  @override
  Future<VerifyResetOtpResult> verifyResetOtp({
    required String email,
    required String otp,
  }) async {
    verifyCalls++;
    lastVerifyEmail = email;
    lastVerifyOtp = otp;
    if (verifyCompleter != null) {
      return verifyCompleter!.future;
    }
    if (verifyError != null) {
      throw verifyError!;
    }
    return nextVerifyResult;
  }

  @override
  Future<String> resetPassword({
    required String resetToken,
    required String password,
  }) async {
    resetCalls++;
    lastResetToken = resetToken;
    lastResetPassword = password;
    if (resetCompleter != null) {
      return resetCompleter!.future;
    }
    if (resetError != null) {
      throw resetError!;
    }
    return nextResetMessage;
  }
}

void main() {
  group('DioPasswordRecoveryRepository', () {
    test(
      'sends expected endpoints, normalized payloads, and skipUnauthorizedHandlerKey=true on all 3 calls',
      () async {
        final captured = <RequestOptions>[];
        var unauthorizedCalled = false;

        final storage = _MemoryTokenStorage()..token = 'existing_session_token';
        final dio = createKheyalDio(
          tokenStorage: storage,
          baseUrl: 'http://localhost:5000',
          onUnauthorized: () => unauthorizedCalled = true,
        );

        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              captured.add(options);
              if (options.path == '/auth/forgot-password') {
                return handler.resolve(
                  Response<dynamic>(
                    requestOptions: options,
                    statusCode: 200,
                    data: {
                      'message':
                          'If an account exists for that email, a 6-digit recovery code has been sent.',
                    },
                  ),
                );
              }
              if (options.path == '/auth/verify-reset-otp') {
                return handler.resolve(
                  Response<dynamic>(
                    requestOptions: options,
                    statusCode: 200,
                    data: {
                      'resetToken': 'b' * 64,
                      'expiresAt': '2026-12-17T10:15:00.000Z',
                    },
                  ),
                );
              }
              if (options.path == '/auth/reset-password') {
                return handler.resolve(
                  Response<dynamic>(
                    requestOptions: options,
                    statusCode: 200,
                    data: {
                      'message': 'Password updated successfully. Please log in.',
                    },
                  ),
                );
              }
              return handler.next(options);
            },
          ),
        );

        final repo = DioPasswordRecoveryRepository(dio: dio);

        final forgotMsg = await repo.requestPasswordReset(
          email: '  Student@College.EDU  ',
        );
        expect(forgotMsg, contains('6-digit recovery code'));

        final verifyRes = await repo.verifyResetOtp(
          email: '  Student@College.EDU ',
          otp: ' 048291 ',
        );
        expect(verifyRes.resetToken, 'b' * 64);
        expect(verifyRes.expiresAt, DateTime.utc(2026, 12, 17, 10, 15));

        final resetMsg = await repo.resetPassword(
          resetToken: ' ${'b' * 64} ',
          password: 'NewPassword123!',
        );
        expect(resetMsg, 'Password updated successfully. Please log in.');

        expect(captured, hasLength(3));
        expect(captured[0].path, '/auth/forgot-password');
        expect(captured[0].data, {'email': 'student@college.edu'});
        expect(captured[0].extra[skipUnauthorizedHandlerKey], isTrue);

        expect(captured[1].path, '/auth/verify-reset-otp');
        expect(captured[1].data, {
          'email': 'student@college.edu',
          'otp': '048291',
        });
        expect(captured[1].extra[skipUnauthorizedHandlerKey], isTrue);

        expect(captured[2].path, '/auth/reset-password');
        expect(captured[2].data, {
          'resetToken': 'b' * 64,
          'password': 'NewPassword123!',
        });
        expect(captured[2].extra[skipUnauthorizedHandlerKey], isTrue);
        expect(unauthorizedCalled, isFalse);
      },
    );

    test(
      'maps malformed responses, field validation errors, and 401/429 without triggering unauthorized handler',
      () async {
        var unauthorizedCalled = false;
        final storage = _MemoryTokenStorage()..token = 'keep_me';
        final dio = createKheyalDio(
          tokenStorage: storage,
          baseUrl: 'http://localhost:5000',
          onUnauthorized: () => unauthorizedCalled = true,
        );

        var mode = 'malformed';
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              if (mode == 'malformed') {
                return handler.resolve(
                  Response<dynamic>(
                    requestOptions: options,
                    statusCode: 200,
                    data: '<html>not-json</html>',
                  ),
                );
              }
              if (mode == 'validation') {
                return handler.reject(
                  DioException(
                    requestOptions: options,
                    type: DioExceptionType.badResponse,
                    response: Response<dynamic>(
                      requestOptions: options,
                      statusCode: 400,
                      data: {
                        'error': 'Validation failed',
                        'details': [
                          {'field': 'email', 'message': 'Invalid email address'},
                        ],
                      },
                    ),
                  ),
                );
              }
              if (mode == 'unauthorized') {
                return handler.reject(
                  DioException(
                    requestOptions: options,
                    type: DioExceptionType.badResponse,
                    response: Response<dynamic>(
                      requestOptions: options,
                      statusCode: 401,
                      data: {'error': 'Unauthorized'},
                    ),
                  ),
                );
              }
              return handler.reject(
                DioException(
                  requestOptions: options,
                  type: DioExceptionType.badResponse,
                  response: Response<dynamic>(
                    requestOptions: options,
                    statusCode: 429,
                    data: {'error': 'Too many password recovery requests.'},
                  ),
                ),
              );
            },
          ),
        );

        final repo = DioPasswordRecoveryRepository(dio: dio);

        // Malformed 200 -> typed ApiException
        await expectLater(
          () => repo.requestPasswordReset(email: 'a@b.com'),
          throwsA(isA<ApiException>()),
        );
        await expectLater(
          () => repo.verifyResetOtp(email: 'a@b.com', otp: '123456'),
          throwsA(isA<ApiException>()),
        );

        // Field validation error preserved
        mode = 'validation';
        try {
          await repo.requestPasswordReset(email: 'bad');
          fail('Expected ApiException');
        } on ApiException catch (err) {
          expect(err.statusCode, 400);
          expect(err.fieldErrors['email'], 'Invalid email address');
        }

        // 401 does NOT clear token or invoke onUnauthorized
        mode = 'unauthorized';
        await expectLater(
          () => repo.verifyResetOtp(email: 'a@b.com', otp: '123456'),
          throwsA(isA<ApiException>()),
        );
        expect(unauthorizedCalled, isFalse);
        expect(storage.token, 'keep_me');

        // 429 mapped with isRateLimited=true
        mode = 'ratelimit';
        try {
          await repo.requestPasswordReset(email: 'a@b.com');
          fail('Expected ApiException');
        } on ApiException catch (err) {
          expect(err.statusCode, 429);
          expect(err.isRateLimited, isTrue);
        }
      },
    );
  });

  group('PasswordRecoveryController', () {
    test(
      'completes full 3-step lifecycle, stores resetToken only in memory, and clears sensitive state on completion',
      () async {
        final repo = _FakePasswordRecoveryRepository();
        final container = ProviderContainer(
          overrides: [
            passwordRecoveryRepositoryProvider.overrideWithValue(repo),
            recoveryResendCooldownSecondsProvider.overrideWithValue(60),
            recoveryCooldownTickProvider.overrideWithValue(
              const Duration(milliseconds: 20),
            ),
          ],
        );
        addTearDown(container.dispose);

        final notifier =
            container.read(passwordRecoveryControllerProvider.notifier);

        // Step 1: request OTP
        final requested = await notifier.requestOtp('  Student@College.edu ');
        expect(requested, isTrue);
        var state = container.read(passwordRecoveryControllerProvider);
        expect(state.email, 'student@college.edu');
        expect(state.infoMessage, repo.nextForgotMessage);
        expect(state.resendCooldownSeconds, 60);
        expect(state.hasResetToken, isFalse);

        // Step 2: verify OTP -> stores resetToken in memory
        final verified = await notifier.verifyOtp('048291');
        expect(verified, isTrue);
        state = container.read(passwordRecoveryControllerProvider);
        expect(state.resetToken, 'a' * 64);
        expect(state.resetTokenExpiresAt, repo.nextVerifyResult.expiresAt);
        expect(repo.lastVerifyEmail, 'student@college.edu');
        expect(repo.lastVerifyOtp, '048291');

        // Step 3: submit new password -> purges resetToken, email, expiry, cooldown
        final resetMsg = await notifier.submitNewPassword('StrongPass123!');
        expect(resetMsg, 'Password updated successfully. Please log in.');
        expect(repo.lastResetToken, 'a' * 64);
        expect(repo.lastResetPassword, 'StrongPass123!');

        state = container.read(passwordRecoveryControllerProvider);
        expect(state.email, isNull);
        expect(state.resetToken, isNull);
        expect(state.resetTokenExpiresAt, isNull);
        expect(state.resendCooldownSeconds, 0);
        expect(state.errorMessage, isNull);
      },
    );

    test(
      'enforces resend cooldown countdown, blocks resend during cooldown, and allows resend at 0',
      () async {
        final repo = _FakePasswordRecoveryRepository();
        final container = ProviderContainer(
          overrides: [
            passwordRecoveryRepositoryProvider.overrideWithValue(repo),
            recoveryResendCooldownSecondsProvider.overrideWithValue(3),
            recoveryCooldownTickProvider.overrideWithValue(
              const Duration(milliseconds: 15),
            ),
          ],
        );
        addTearDown(container.dispose);

        final notifier =
            container.read(passwordRecoveryControllerProvider.notifier);

        expect(await notifier.requestOtp('student@college.edu'), isTrue);
        expect(
          container.read(passwordRecoveryControllerProvider).resendCooldownSeconds,
          3,
        );
        expect(container.read(passwordRecoveryControllerProvider).canResend, isFalse);

        // Blocked while cooldown > 0
        expect(await notifier.resendOtp(), isFalse);
        expect(repo.requestCalls, 1);

        // Wait for deterministic countdown to reach 0
        await Future<void>.delayed(const Duration(milliseconds: 90));
        expect(
          container.read(passwordRecoveryControllerProvider).resendCooldownSeconds,
          0,
        );
        expect(container.read(passwordRecoveryControllerProvider).canResend, isTrue);

        // Resend now succeeds and restarts cooldown
        expect(await notifier.resendOtp(), isTrue);
        expect(repo.requestCalls, 2);
        expect(
          container.read(passwordRecoveryControllerProvider).resendCooldownSeconds,
          3,
        );
      },
    );

    test(
      'prevents duplicate in-flight submissions and handles API/field/rate-limit errors cleanly',
      () async {
        final repo = _FakePasswordRecoveryRepository();
        final completer = Completer<String>();
        repo.requestCompleter = completer;

        final container = ProviderContainer(
          overrides: [
            passwordRecoveryRepositoryProvider.overrideWithValue(repo),
            recoveryResendCooldownSecondsProvider.overrideWithValue(0),
          ],
        );
        addTearDown(container.dispose);

        final notifier =
            container.read(passwordRecoveryControllerProvider.notifier);

        final first = notifier.requestOtp('student@college.edu');
        final duplicate = await notifier.requestOtp('student@college.edu');
        expect(duplicate, isFalse);
        expect(repo.requestCalls, 1);

        completer.complete('Sent');
        expect(await first, isTrue);

        // Invalid OTP error
        repo.requestCompleter = null;
        repo.verifyError = const ApiException(
          message: 'Invalid or expired verification code.',
          statusCode: 400,
          fieldErrors: {'otp': 'Verification code must be 6 digits'},
        );
        expect(await notifier.verifyOtp('000000'), isFalse);
        var state = container.read(passwordRecoveryControllerProvider);
        expect(state.errorMessage, 'Invalid or expired verification code.');
        expect(state.fieldErrors['otp'], 'Verification code must be 6 digits');

        // clearError clears both
        notifier.clearError();
        state = container.read(passwordRecoveryControllerProvider);
        expect(state.errorMessage, isNull);
        expect(state.fieldErrors, isEmpty);

        // Rate-limit error on resend
        repo.requestError = const ApiException(
          message: 'Too many password recovery requests.',
          statusCode: 429,
          isRateLimited: true,
        );
        expect(await notifier.resendOtp(), isFalse);
        expect(
          container.read(passwordRecoveryControllerProvider).errorMessage,
          'Too many password recovery requests.',
        );
      },
    );

    test(
      'clears stale resetToken on invalidateResetToken, resetFlow, and fresh requestOtp, and cancels timer on dispose',
      () async {
        final repo = _FakePasswordRecoveryRepository();
        final container = ProviderContainer(
          overrides: [
            passwordRecoveryRepositoryProvider.overrideWithValue(repo),
            recoveryResendCooldownSecondsProvider.overrideWithValue(5),
            recoveryCooldownTickProvider.overrideWithValue(
              const Duration(milliseconds: 20),
            ),
          ],
        );

        final notifier =
            container.read(passwordRecoveryControllerProvider.notifier);

        await notifier.requestOtp('student@college.edu');
        await notifier.verifyOtp('123456');
        expect(
          container.read(passwordRecoveryControllerProvider).hasResetToken,
          isTrue,
        );

        // Backing out of Step 3 invalidates resetToken while preserving email
        notifier.invalidateResetToken();
        var state = container.read(passwordRecoveryControllerProvider);
        expect(state.hasResetToken, isFalse);
        expect(state.email, 'student@college.edu');

        // Re-verify then resetFlow clears everything
        await notifier.verifyOtp('123456');
        notifier.resetFlow();
        state = container.read(passwordRecoveryControllerProvider);
        expect(state.hasEmail, isFalse);
        expect(state.hasResetToken, isFalse);
        expect(state.resendCooldownSeconds, 0);

        // Start a timer then dispose container -> must not throw on subsequent ticks
        await notifier.requestOtp('student@college.edu');
        container.dispose();
        await Future<void>.delayed(const Duration(milliseconds: 80));
      },
    );
  });
}
