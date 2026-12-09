import 'package:dio/dio.dart';

/// Typed API error mapped from Express responses and Dio transport failures.
class ApiException implements Exception {
  const ApiException({
    required this.message,
    this.statusCode,
    this.fieldErrors = const {},
    this.isNetworkError = false,
    this.isRateLimited = false,
  });

  final String message;
  final int? statusCode;
  final Map<String, String> fieldErrors;
  final bool isNetworkError;
  final bool isRateLimited;

  factory ApiException.fromDioException(DioException error) {
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout) {
      return const ApiException(
        message: 'Request timed out. Please check your connection and try again.',
        isNetworkError: true,
      );
    }

    if (error.type == DioExceptionType.connectionError) {
      return const ApiException(
        message: 'Unable to reach Kheyal server. Please check your internet connection.',
        isNetworkError: true,
      );
    }

    final response = error.response;
    final statusCode = response?.statusCode;
    final data = response?.data;

    String message = 'Something went wrong. Please try again.';
    final fieldErrors = <String, String>{};

    if (data is Map<String, dynamic>) {
      if (data['error'] is String && (data['error'] as String).isNotEmpty) {
        message = data['error'] as String;
      }

      if (data['details'] is List) {
        for (final item in data['details'] as List) {
          if (item is Map<String, dynamic>) {
            final field = item['field']?.toString();
            final detailMsg = item['message']?.toString();
            if (field != null && field.isNotEmpty && detailMsg != null) {
              fieldErrors[field] = detailMsg;
            }
          }
        }
      }
    }

    if (statusCode == 429) {
      return ApiException(
        message: message,
        statusCode: 429,
        isRateLimited: true,
      );
    }

    return ApiException(
      message: message,
      statusCode: statusCode,
      fieldErrors: fieldErrors,
    );
  }

  @override
  String toString() => 'ApiException(statusCode: $statusCode, message: $message)';
}
