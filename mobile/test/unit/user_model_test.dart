import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kheyal_mobile/core/network/api_exception.dart';
import 'package:kheyal_mobile/features/auth/data/auth_repository.dart';
import 'package:kheyal_mobile/features/auth/data/user_model.dart';

class _RawBodyAdapter implements HttpClientAdapter {
  _RawBodyAdapter(this.body, {this.contentType = Headers.jsonContentType});

  final String body;
  final String contentType;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      body,
      200,
      headers: {
        Headers.contentTypeHeader: [contentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('UserModel & AuthSessionResult (L-01 malformed response safety)', () {
    test('parses valid user JSON and preserves timezone', () {
      final user = UserModel.fromJson({
        'id': 'u-123',
        'email': 'student@college.edu',
        'timezone': 'America/New_York',
        'createdAt': '2026-12-09T10:00:00.000Z',
      });

      expect(user.id, 'u-123');
      expect(user.email, 'student@college.edu');
      expect(user.timezone, 'America/New_York');
      expect(user.createdAt, DateTime.utc(2026, 12, 9, 10, 0, 0));
    });

    test('parses valid mobile auth response into AuthSessionResult', () {
      final result = AuthSessionResult.fromJson({
        'message': 'Logged in successfully',
        'user': {
          'id': 'u-123',
          'email': 'student@college.edu',
          'timezone': 'Asia/Kolkata',
          'createdAt': '2026-12-09T10:00:00.000Z',
        },
        'sessionToken': 'abc123token',
        'expiresAt': '2026-12-16T10:00:00.000Z',
      });

      expect(result.sessionToken, 'abc123token');
      expect(result.user.email, 'student@college.edu');
      expect(result.expiresAt, DateTime.utc(2026, 12, 16, 10, 0, 0));
    });

    test('extracts firstName from multi-part displayName cleanly', () {
      final twoPart = UserModel.fromJson({
        'id': 'u-name-1',
        'email': 'kaustav@college.edu',
        'displayName': '  Kaustav   Ghosh  ',
        'timezone': 'Asia/Kolkata',
        'createdAt': '2026-12-11T10:00:00.000Z',
      });
      expect(twoPart.displayName, 'Kaustav   Ghosh');
      expect(twoPart.firstName, 'Kaustav');

      final singlePart = UserModel.fromJson({
        'id': 'u-name-2',
        'email': 'alex@college.edu',
        'displayName': 'Alex',
        'timezone': 'Asia/Kolkata',
        'createdAt': '2026-12-11T10:00:00.000Z',
      });
      expect(singlePart.firstName, 'Alex');

      final missing = UserModel.fromJson({
        'id': 'u-name-3',
        'email': 'legacy@college.edu',
        'timezone': 'Asia/Kolkata',
        'createdAt': '2026-12-11T10:00:00.000Z',
      });
      expect(missing.displayName, isNull);
      expect(missing.firstName, isNull);
    });

    test('throws FormatException when sessionToken is missing', () {
      expect(
        () => AuthSessionResult.fromJson({
          'message': 'Logged in successfully',
          'user': {
            'id': 'u-123',
            'email': 'student@college.edu',
            'timezone': 'Asia/Kolkata',
            'createdAt': '2026-12-09T10:00:00.000Z',
          },
        }),
        throwsA(isA<FormatException>()),
      );
    });

    test('throws FormatException on missing user fields, null email, or non-string email', () {
      expect(
        () => UserModel.fromJson({'email': 'student@college.edu'}),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => UserModel.fromJson({'id': 'u-1', 'email': null}),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => UserModel.fromJson({'id': 'u-1', 'email': 12345}),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => UserModel.fromJson('not-a-json-object'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => AuthSessionResult.fromJson(['unexpected', 'list']),
        throwsA(isA<FormatException>()),
      );
    });

    test('DioAuthRepository converts HTML or non-JSON responses into typed ApiException', () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://example.test'));
      dio.httpClientAdapter = _RawBodyAdapter(
        '<html><body><h1>502 Bad Gateway</h1></body></html>',
        contentType: 'text/html',
      );
      final repo = DioAuthRepository(dio: dio);

      await expectLater(
        () => repo.login(email: 'student@college.edu', password: 'Password123!'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('Unexpected response'),
              isNot(contains('<html>')),
            ),
          ),
        ),
      );

      await expectLater(
        () => repo.getMe(),
        throwsA(isA<ApiException>()),
      );
    });
  });
}
