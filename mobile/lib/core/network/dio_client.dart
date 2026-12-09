import 'dart:async';
import 'package:dio/dio.dart';
import '../config/env.dart';
import '../storage/secure_token_storage.dart';

typedef UnauthorizedCallback = FutureOr<void> Function();

const String skipUnauthorizedHandlerKey = 'skipUnauthorizedHandler';

String _normalizedPath(String rawPath) {
  final parsed = Uri.tryParse(rawPath)?.path ?? rawPath;
  if (parsed.length > 1 && parsed.endsWith('/')) {
    return parsed.substring(0, parsed.length - 1);
  }
  return parsed;
}

bool _isPublicAuthEndpoint(String rawPath) {
  final path = _normalizedPath(rawPath);
  return path == '/auth/login' ||
      path == '/auth/signup' ||
      path == '/auth/google' ||
      path.endsWith('/auth/login') ||
      path.endsWith('/auth/signup') ||
      path.endsWith('/auth/google');
}

bool _isLogoutEndpoint(String rawPath) {
  final path = _normalizedPath(rawPath);
  return path == '/auth/logout' || path.endsWith('/auth/logout');
}

/// Attaches the mobile response-format selector (`X-Client-Platform: mobile`)
/// and attaches `Authorization: Bearer <token>` on protected endpoints only.
/// Clears stored tokens and notifies on HTTP 401 for protected endpoints unless
/// explicitly opted out via `options.extra[skipUnauthorizedHandlerKey] = true`.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required this.tokenStorage,
    this.onUnauthorized,
  });

  final TokenStorage tokenStorage;
  final UnauthorizedCallback? onUnauthorized;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    options.headers['X-Client-Platform'] = 'mobile';

    if (!_isPublicAuthEndpoint(options.path)) {
      final token = await tokenStorage.readToken();
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    } else {
      options.headers.remove('Authorization');
    }

    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final statusCode = err.response?.statusCode;
    final path = err.requestOptions.path;
    final skipHandler = err.requestOptions.extra[skipUnauthorizedHandlerKey] == true;

    if (statusCode == 401 &&
        !_isPublicAuthEndpoint(path) &&
        !_isLogoutEndpoint(path) &&
        !skipHandler) {
      await tokenStorage.deleteToken();
      if (onUnauthorized != null) {
        await onUnauthorized!();
      }
    }

    handler.next(err);
  }
}

/// Retries idempotent GET requests up to [maxRetries] times on transient
/// timeout or connection errors. Never auto-retries POST/PATCH/PUT/DELETE mutations.
class IdempotentRetryInterceptor extends Interceptor {
  IdempotentRetryInterceptor({
    required this.dio,
    this.maxRetries = 2,
    this.baseDelay = const Duration(milliseconds: 300),
  });

  final Dio dio;
  final int maxRetries;
  final Duration baseDelay;

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    final isGet = options.method.toUpperCase() == 'GET';
    final isTransient = err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.receiveTimeout ||
        err.type == DioExceptionType.connectionError;

    final attempt = (options.extra['retryAttempt'] as int?) ?? 0;

    if (isGet && isTransient && attempt < maxRetries) {
      final nextAttempt = attempt + 1;
      options.extra['retryAttempt'] = nextAttempt;
      if (baseDelay > Duration.zero) {
        await Future<void>.delayed(baseDelay * nextAttempt);
      }

      try {
        final response = await dio.fetch<dynamic>(options);
        handler.resolve(response);
        return;
      } on DioException catch (retryErr) {
        handler.next(retryErr);
        return;
      }
    }

    handler.next(err);
  }
}

/// Factory creating Kheyal's configured Dio client.
Dio createKheyalDio({
  required TokenStorage tokenStorage,
  String? baseUrl,
  UnauthorizedCallback? onUnauthorized,
  int maxRetries = 2,
  Duration retryBaseDelay = const Duration(milliseconds: 300),
}) {
  final dio = Dio(
    BaseOptions(
      baseUrl: baseUrl ?? Env.apiBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(seconds: 10),
      headers: const {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    ),
  );

  dio.interceptors.addAll([
    AuthInterceptor(
      tokenStorage: tokenStorage,
      onUnauthorized: onUnauthorized,
    ),
    IdempotentRetryInterceptor(
      dio: dio,
      maxRetries: maxRetries,
      baseDelay: retryBaseDelay,
    ),
  ]);

  return dio;
}
