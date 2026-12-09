import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kheyal_mobile/core/network/api_exception.dart';
import 'package:kheyal_mobile/core/network/dio_client.dart';
import 'package:kheyal_mobile/core/storage/secure_token_storage.dart';

class _InMemoryTokenStorage implements TokenStorage {
  String? _token;
  bool _onboarding = false;

  @override
  Future<void> deleteToken() async => _token = null;

  @override
  Future<bool> readOnboardingCompleted() async => _onboarding;

  @override
  Future<String?> readToken() async => _token;

  @override
  Future<void> writeOnboardingCompleted(bool completed) async =>
      _onboarding = completed;

  @override
  Future<void> writeToken(String token) async => _token = token;
}

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Map<String, dynamic> body, int statusCode) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  group('AuthInterceptor & ApiException (M-01)', () {
    test('attaches X-Client-Platform: mobile and Bearer token to protected endpoints', () async {
      final storage = _InMemoryTokenStorage();
      await storage.writeToken('test_session_token_value');

      final capturedHeaders = <String, Map<String, dynamic>>{};
      final dio = createKheyalDio(
        tokenStorage: storage,
        baseUrl: 'http://example.test',
        maxRetries: 0,
      );
      dio.httpClientAdapter = _StubAdapter((options) async {
        capturedHeaders[options.path] = Map<String, dynamic>.from(options.headers);
        return _jsonResponse({'ok': true}, 200);
      });

      await dio.get<dynamic>('/auth/me');
      await dio.post<dynamic>('/auth/logout');

      expect(capturedHeaders['/auth/me']?['X-Client-Platform'], 'mobile');
      expect(capturedHeaders['/auth/me']?['Authorization'], 'Bearer test_session_token_value');
      expect(capturedHeaders['/auth/logout']?['X-Client-Platform'], 'mobile');
      expect(capturedHeaders['/auth/logout']?['Authorization'], 'Bearer test_session_token_value');
    });

    test('does NOT attach stored Bearer token to public auth endpoints', () async {
      final storage = _InMemoryTokenStorage();
      await storage.writeToken('stale_stored_token');

      final capturedHeaders = <String, Map<String, dynamic>>{};
      final dio = createKheyalDio(
        tokenStorage: storage,
        baseUrl: 'http://example.test',
        maxRetries: 0,
      );
      dio.httpClientAdapter = _StubAdapter((options) async {
        capturedHeaders[options.path] = Map<String, dynamic>.from(options.headers);
        return _jsonResponse({'ok': true}, 200);
      });

      await dio.post<dynamic>('/auth/login', data: {});
      await dio.post<dynamic>('/auth/signup', data: {});
      await dio.post<dynamic>('/auth/google', data: {});

      for (final path in ['/auth/login', '/auth/signup', '/auth/google']) {
        expect(capturedHeaders[path]?['X-Client-Platform'], 'mobile');
        expect(capturedHeaders[path]?['Authorization'], isNull);
      }
    });

    test('clears stored token and invokes onUnauthorized on 401 from /auth/me', () async {
      final storage = _InMemoryTokenStorage();
      await storage.writeToken('expired_token');
      var unauthorizedCalled = false;

      final dio = createKheyalDio(
        tokenStorage: storage,
        baseUrl: 'http://example.test',
        maxRetries: 0,
        onUnauthorized: () => unauthorizedCalled = true,
      );
      dio.httpClientAdapter = _StubAdapter((options) async {
        return _jsonResponse({'error': 'Session expired'}, 401);
      });

      await expectLater(
        () => dio.get<dynamic>('/auth/me'),
        throwsA(isA<DioException>()),
      );

      expect(await storage.readToken(), isNull);
      expect(unauthorizedCalled, isTrue);
    });

    test('does not trigger onUnauthorized on 401 from public auth endpoints or /auth/logout', () async {
      final storage = _InMemoryTokenStorage();
      await storage.writeToken('existing_token');
      var unauthorizedCount = 0;

      final dio = createKheyalDio(
        tokenStorage: storage,
        baseUrl: 'http://example.test',
        maxRetries: 0,
        onUnauthorized: () => unauthorizedCount++,
      );
      dio.httpClientAdapter = _StubAdapter((options) async {
        return _jsonResponse({'error': 'Unauthorized'}, 401);
      });

      for (final path in ['/auth/login', '/auth/signup', '/auth/google', '/auth/logout']) {
        await expectLater(
          () => dio.post<dynamic>(path, data: {}),
          throwsA(isA<DioException>()),
        );
      }

      expect(unauthorizedCount, 0);
      expect(await storage.readToken(), 'existing_token');
    });

    test('respects options.extra[skipUnauthorizedHandlerKey] on protected 401', () async {
      final storage = _InMemoryTokenStorage();
      await storage.writeToken('bootstrap_token');
      var unauthorizedCalled = false;

      final dio = createKheyalDio(
        tokenStorage: storage,
        baseUrl: 'http://example.test',
        maxRetries: 0,
        onUnauthorized: () => unauthorizedCalled = true,
      );
      dio.httpClientAdapter = _StubAdapter((options) async {
        return _jsonResponse({'error': 'Session expired'}, 401);
      });

      await expectLater(
        () => dio.get<dynamic>(
          '/auth/me',
          options: Options(extra: {skipUnauthorizedHandlerKey: true}),
        ),
        throwsA(isA<DioException>()),
      );

      expect(unauthorizedCalled, isFalse);
      expect(await storage.readToken(), 'bootstrap_token');
    });

    test('ApiException maps 400 validation details and 429 rate-limit errors', () {
      final validationErr = DioException(
        requestOptions: RequestOptions(path: '/auth/signup'),
        response: Response(
          requestOptions: RequestOptions(path: '/auth/signup'),
          statusCode: 400,
          data: {
            'error': 'Validation failed',
            'details': [
              {'field': 'email', 'message': 'Invalid email address'},
              {'field': 'password', 'message': 'Password must be at least 8 characters'},
            ],
          },
        ),
        type: DioExceptionType.badResponse,
      );

      final parsedValidation = ApiException.fromDioException(validationErr);
      expect(parsedValidation.statusCode, 400);
      expect(parsedValidation.message, 'Validation failed');
      expect(parsedValidation.fieldErrors['email'], 'Invalid email address');
      expect(parsedValidation.fieldErrors['password'], contains('8 characters'));

      final rateLimitErr = DioException(
        requestOptions: RequestOptions(path: '/auth/login'),
        response: Response(
          requestOptions: RequestOptions(path: '/auth/login'),
          statusCode: 429,
          data: {'error': 'Too many login attempts. Please try again later.'},
        ),
        type: DioExceptionType.badResponse,
      );

      final parsedRateLimit = ApiException.fromDioException(rateLimitErr);
      expect(parsedRateLimit.statusCode, 429);
      expect(parsedRateLimit.isRateLimited, isTrue);
      expect(parsedRateLimit.message, contains('Too many login attempts'));
    });
  });

  group('RetryInterceptor (M-03 deterministic retry behavior)', () {
    test('GET retries after transient connectionError and succeeds while preserving headers', () async {
      final storage = _InMemoryTokenStorage();
      await storage.writeToken('retry_token');

      var attempts = 0;
      final seenAuthHeaders = <String?>[];
      final seenPlatformHeaders = <String?>[];

      final dio = createKheyalDio(
        tokenStorage: storage,
        baseUrl: 'http://example.test',
        maxRetries: 2,
        retryBaseDelay: Duration.zero,
      );
      dio.httpClientAdapter = _StubAdapter((options) async {
        attempts++;
        seenAuthHeaders.add(options.headers['Authorization'] as String?);
        seenPlatformHeaders.add(options.headers['X-Client-Platform'] as String?);
        if (attempts == 1) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          );
        }
        return _jsonResponse({'ok': true}, 200);
      });

      final response = await dio.get<dynamic>('/auth/me');

      expect(response.statusCode, 200);
      expect(attempts, 2);
      expect(seenAuthHeaders, ['Bearer retry_token', 'Bearer retry_token']);
      expect(seenPlatformHeaders, ['mobile', 'mobile']);
    });

    test('GET stops retrying after configured maxRetries limit', () async {
      final storage = _InMemoryTokenStorage();
      var attempts = 0;

      final dio = createKheyalDio(
        tokenStorage: storage,
        baseUrl: 'http://example.test',
        maxRetries: 2,
        retryBaseDelay: Duration.zero,
      );
      dio.httpClientAdapter = _StubAdapter((options) async {
        attempts++;
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionTimeout,
        );
      });

      await expectLater(
        () => dio.get<dynamic>('/auth/me'),
        throwsA(isA<DioException>()),
      );

      // Initial attempt + 2 retries = 3 total attempts.
      expect(attempts, 3);
    });

    test('POST, PATCH, and DELETE are never automatically retried', () async {
      final storage = _InMemoryTokenStorage();
      final attemptCounts = <String, int>{};

      final dio = createKheyalDio(
        tokenStorage: storage,
        baseUrl: 'http://example.test',
        maxRetries: 2,
        retryBaseDelay: Duration.zero,
      );
      dio.httpClientAdapter = _StubAdapter((options) async {
        attemptCounts[options.method] = (attemptCounts[options.method] ?? 0) + 1;
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        );
      });

      await expectLater(
        () => dio.post<dynamic>('/auth/login', data: {}),
        throwsA(isA<DioException>()),
      );
      await expectLater(
        () => dio.patch<dynamic>('/tasks/1', data: {}),
        throwsA(isA<DioException>()),
      );
      await expectLater(
        () => dio.delete<dynamic>('/tasks/1'),
        throwsA(isA<DioException>()),
      );

      expect(attemptCounts['POST'], 1);
      expect(attemptCounts['PATCH'], 1);
      expect(attemptCounts['DELETE'], 1);
    });

    test('non-transient HTTP errors (400, 500) on GET are not retried', () async {
      final storage = _InMemoryTokenStorage();
      var attempts400 = 0;
      var attempts500 = 0;

      final dio = createKheyalDio(
        tokenStorage: storage,
        baseUrl: 'http://example.test',
        maxRetries: 2,
        retryBaseDelay: Duration.zero,
      );
      dio.httpClientAdapter = _StubAdapter((options) async {
        if (options.path == '/bad-request') {
          attempts400++;
          return _jsonResponse({'error': 'Bad request'}, 400);
        }
        attempts500++;
        return _jsonResponse({'error': 'Server error'}, 500);
      });

      await expectLater(
        () => dio.get<dynamic>('/bad-request'),
        throwsA(isA<DioException>()),
      );
      await expectLater(
        () => dio.get<dynamic>('/server-error'),
        throwsA(isA<DioException>()),
      );

      expect(attempts400, 1);
      expect(attempts500, 1);
    });
  });
}
