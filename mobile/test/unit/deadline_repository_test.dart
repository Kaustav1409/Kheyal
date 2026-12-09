import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kheyal_mobile/core/network/api_exception.dart';
import 'package:kheyal_mobile/core/network/dio_client.dart';
import 'package:kheyal_mobile/core/storage/secure_token_storage.dart';
import 'package:kheyal_mobile/features/deadlines/data/deadline_repository.dart';

class _MemStorage implements TokenStorage {
  String? token = 'valid_bearer_token';
  bool onboarding = true;

  @override
  Future<void> deleteToken() async => token = null;

  @override
  Future<bool> readOnboardingCompleted() async => onboarding;

  @override
  Future<String?> readToken() async => token;

  @override
  Future<void> writeOnboardingCompleted(bool completed) async =>
      onboarding = completed;

  @override
  Future<void> writeToken(String value) async => token = value;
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

ResponseBody _json(Map<String, dynamic> body, int statusCode) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  group('DioDeadlineRepository (M2.1)', () {
    test('attaches Bearer + X-Client-Platform headers and parses /deadlines/parse & /deadlines/next', () async {
      final storage = _MemStorage();
      final captured = <RequestOptions>[];

      final dio = createKheyalDio(
        tokenStorage: storage,
        baseUrl: 'http://example.test',
        maxRetries: 0,
      );
      dio.httpClientAdapter = _StubAdapter((options) async {
        captured.add(options);
        if (options.path == '/deadlines/parse') {
          return _json({
            'preview': {
              'title': 'DBMS Quiz',
              'subject': 'DBMS',
              'dueAt': '2026-10-25T11:30:00.000Z',
              'hasDueTime': true,
              'effortHours': 2,
              'warnings': [],
            },
          }, 200);
        }
        return _json({
          'overdueCount': 0,
          'rankedDeadlines': [],
        }, 200);
      });

      final repo = DioDeadlineRepository(dio: dio);
      final preview = await repo.parse(
        text: 'DBMS Quiz 25/10 5pm ~2h',
        timezone: 'Asia/Kolkata',
      );
      final next = await repo.getNext();

      expect(preview.title, 'DBMS Quiz');
      expect(next.overdueCount, 0);
      expect(captured, hasLength(2));
      for (final req in captured) {
        expect(req.headers['Authorization'], 'Bearer valid_bearer_token');
        expect(req.headers['X-Client-Platform'], 'mobile');
      }
    });

    test('maps 400 validation errors and converts malformed HTML into typed ApiException', () async {
      final storage = _MemStorage();
      final dio = createKheyalDio(
        tokenStorage: storage,
        baseUrl: 'http://example.test',
        maxRetries: 0,
      );
      dio.httpClientAdapter = _StubAdapter((options) async {
        if (options.path == '/deadlines') {
          return _json({
            'error': 'Validation failed',
            'details': [
              {'field': 'title', 'message': 'Title cannot be empty'},
            ],
          }, 400);
        }
        return ResponseBody.fromString(
          '<html><body>502 Bad Gateway</body></html>',
          200,
          headers: {
            Headers.contentTypeHeader: ['text/html'],
          },
        );
      });

      final repo = DioDeadlineRepository(dio: dio);

      await expectLater(
        () => repo.create(title: ''),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 400)
              .having((e) => e.fieldErrors['title'], 'fieldErrors[title]', 'Title cannot be empty'),
        ),
      );

      await expectLater(
        () => repo.getNext(),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            contains('Unexpected response'),
          ),
        ),
      );
    });

    test('401 on protected /deadlines/next triggers onUnauthorized and clears token', () async {
      final storage = _MemStorage();
      var unauthorizedCalled = false;

      final dio = createKheyalDio(
        tokenStorage: storage,
        baseUrl: 'http://example.test',
        maxRetries: 0,
        onUnauthorized: () => unauthorizedCalled = true,
      );
      dio.httpClientAdapter = _StubAdapter((options) async {
        return _json({'error': 'Unauthorized'}, 401);
      });

      final repo = DioDeadlineRepository(dio: dio);

      await expectLater(
        () => repo.getNext(),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 401)),
      );

      expect(unauthorizedCalled, isTrue);
      expect(storage.token, isNull);
    });
  });
}
