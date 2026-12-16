import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/dio_client.dart';

/// Typed result returned by `POST /auth/verify-reset-otp`.
///
/// Kept strictly in memory for the single-use password reset handoff; never
/// persisted to secure storage, SharedPreferences, route URLs, or logs.
@immutable
class VerifyResetOtpResult {
  const VerifyResetOtpResult({
    required this.resetToken,
    required this.expiresAt,
  });

  final String resetToken;
  final DateTime expiresAt;

  factory VerifyResetOtpResult.fromJson(dynamic raw) {
    if (raw is! Map<String, dynamic>) {
      throw const FormatException('Expected JSON object for verify-reset-otp response.');
    }

    final token = raw['resetToken'];
    final expiresAtRaw = raw['expiresAt'];
    if (token is! String || token.trim().isEmpty) {
      throw const FormatException('Missing or invalid resetToken.');
    }
    if (expiresAtRaw is! String || expiresAtRaw.trim().isEmpty) {
      throw const FormatException('Missing or invalid expiresAt.');
    }

    final parsedExpiresAt = DateTime.tryParse(expiresAtRaw.trim());
    if (parsedExpiresAt == null) {
      throw const FormatException('Invalid expiresAt timestamp.');
    }

    return VerifyResetOtpResult(
      resetToken: token.trim(),
      expiresAt: parsedExpiresAt,
    );
  }
}

/// Dedicated abstraction for Kheyal's unauthenticated 3-step password recovery
/// APIs, isolated from [AuthRepository] so session-bearing auth contracts and
/// existing test fakes remain untouched.
abstract class PasswordRecoveryRepository {
  Future<String> requestPasswordReset({required String email});

  Future<VerifyResetOtpResult> verifyResetOtp({
    required String email,
    required String otp,
  });

  Future<String> resetPassword({
    required String resetToken,
    required String password,
  });
}

class DioPasswordRecoveryRepository implements PasswordRecoveryRepository {
  DioPasswordRecoveryRepository({required this.dio});

  final Dio dio;

  static const ApiException _malformedResponseException = ApiException(
    message: 'Unexpected response from server. Please try again.',
  );

  static Options get _recoveryRequestOptions =>
      Options(extra: const {skipUnauthorizedHandlerKey: true});

  @override
  Future<String> requestPasswordReset({required String email}) async {
    try {
      final response = await dio.post<dynamic>(
        '/auth/forgot-password',
        data: {'email': email.trim().toLowerCase()},
        options: _recoveryRequestOptions,
      );
      return _parseMessageResponse(response.data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    } on FormatException {
      throw _malformedResponseException;
    } on TypeError {
      throw _malformedResponseException;
    }
  }

  @override
  Future<VerifyResetOtpResult> verifyResetOtp({
    required String email,
    required String otp,
  }) async {
    try {
      final response = await dio.post<dynamic>(
        '/auth/verify-reset-otp',
        data: {
          'email': email.trim().toLowerCase(),
          'otp': otp.trim(),
        },
        options: _recoveryRequestOptions,
      );
      return VerifyResetOtpResult.fromJson(response.data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    } on FormatException {
      throw _malformedResponseException;
    } on TypeError {
      throw _malformedResponseException;
    }
  }

  @override
  Future<String> resetPassword({
    required String resetToken,
    required String password,
  }) async {
    try {
      final response = await dio.post<dynamic>(
        '/auth/reset-password',
        data: {
          'resetToken': resetToken.trim(),
          'password': password,
        },
        options: _recoveryRequestOptions,
      );
      return _parseMessageResponse(response.data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    } on FormatException {
      throw _malformedResponseException;
    } on TypeError {
      throw _malformedResponseException;
    }
  }

  String _parseMessageResponse(dynamic data) {
    if (data is! Map<String, dynamic>) {
      throw const FormatException('Expected JSON object with message.');
    }
    final message = data['message'];
    if (message is! String || message.trim().isEmpty) {
      throw const FormatException('Missing or empty message string.');
    }
    return message.trim();
  }
}
