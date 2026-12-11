import 'package:dio/dio.dart';
import '../../../core/network/api_exception.dart';
import 'user_preferences_model.dart';

abstract class PreferencesRepository {
  Future<UserPreferencesModel> getPreferences();

  Future<UserPreferencesModel> updatePreferences({
    String? displayName,
    bool clearDisplayName = false,
    String? timezone,
    double? startByBufferHours,
    String? quietHoursStart,
    String? quietHoursEnd,
    bool? onboardingCompleted,
  });
}

class DioPreferencesRepository implements PreferencesRepository {
  DioPreferencesRepository({required this.dio});

  final Dio dio;

  @override
  Future<UserPreferencesModel> getPreferences() async {
    try {
      final response = await dio.get<Object?>('/me/preferences');
      return UserPreferencesModel.fromJson(response.data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    } on FormatException catch (err) {
      throw ApiException(message: err.message);
    }
  }

  @override
  Future<UserPreferencesModel> updatePreferences({
    String? displayName,
    bool clearDisplayName = false,
    String? timezone,
    double? startByBufferHours,
    String? quietHoursStart,
    String? quietHoursEnd,
    bool? onboardingCompleted,
  }) async {
    final payload = <String, Object?>{};
    if (clearDisplayName) {
      payload['displayName'] = null;
    } else if (displayName != null) {
      payload['displayName'] = displayName.trim();
    }
    if (timezone != null) {
      payload['timezone'] = timezone.trim();
    }
    if (startByBufferHours != null) {
      payload['startByBufferHours'] = startByBufferHours;
    }
    if (quietHoursStart != null) {
      payload['quietHoursStart'] = quietHoursStart;
    }
    if (quietHoursEnd != null) {
      payload['quietHoursEnd'] = quietHoursEnd;
    }
    if (onboardingCompleted != null) {
      payload['onboardingCompleted'] = onboardingCompleted;
    }

    try {
      final response = await dio.patch<Object?>(
        '/me/preferences',
        data: payload,
      );
      return UserPreferencesModel.fromJson(response.data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    } on FormatException catch (err) {
      throw ApiException(message: err.message);
    }
  }
}
