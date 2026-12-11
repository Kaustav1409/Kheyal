import 'package:dio/dio.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/dio_client.dart';
import 'user_model.dart';

abstract class AuthRepository {
  Future<UserModel> getMe({bool skipUnauthorizedHandler = false});
  Future<AuthSessionResult> login({
    required String email,
    required String password,
  });
  Future<AuthSessionResult> signup({
    required String email,
    required String password,
    String? displayName,
    String? timezone,
  });
  Future<void> logout();
}

class DioAuthRepository implements AuthRepository {
  DioAuthRepository({required this.dio});

  final Dio dio;

  static const ApiException _malformedResponseException = ApiException(
    message: 'Unexpected response from server. Please try again.',
  );

  @override
  Future<UserModel> getMe({bool skipUnauthorizedHandler = false}) async {
    try {
      final response = await dio.get<dynamic>(
        '/auth/me',
        options: skipUnauthorizedHandler
            ? Options(extra: const {skipUnauthorizedHandlerKey: true})
            : null,
      );
      final data = response.data;
      if (data is! Map<String, dynamic>) {
        throw _malformedResponseException;
      }
      return UserModel.fromJson(data['user']);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    } on FormatException {
      throw _malformedResponseException;
    } on TypeError {
      throw _malformedResponseException;
    }
  }

  @override
  Future<AuthSessionResult> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await dio.post<dynamic>(
        '/auth/login',
        data: {
          'email': email.trim(),
          'password': password,
        },
      );
      return AuthSessionResult.fromJson(response.data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    } on FormatException {
      throw _malformedResponseException;
    } on TypeError {
      throw _malformedResponseException;
    }
  }

  @override
  Future<AuthSessionResult> signup({
    required String email,
    required String password,
    String? displayName,
    String? timezone,
  }) async {
    try {
      final body = <String, dynamic>{
        'email': email.trim(),
        'password': password,
      };
      if (displayName != null && displayName.trim().isNotEmpty) {
        body['displayName'] = displayName.trim();
      }
      if (timezone != null && timezone.trim().isNotEmpty) {
        body['timezone'] = timezone.trim();
      }

      final response = await dio.post<dynamic>(
        '/auth/signup',
        data: body,
      );
      return AuthSessionResult.fromJson(response.data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    } on FormatException {
      throw _malformedResponseException;
    } on TypeError {
      throw _malformedResponseException;
    }
  }

  @override
  Future<void> logout() async {
    try {
      await dio.post<dynamic>('/auth/logout');
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }
}
