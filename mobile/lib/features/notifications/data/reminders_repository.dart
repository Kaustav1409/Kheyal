import 'package:dio/dio.dart';
import '../../../core/network/api_exception.dart';
import 'reminder_feed_model.dart';

abstract class RemindersRepository {
  Future<RemindersFeedResponse> getFeed({
    int limit = 50,
    bool unreadOnly = false,
  });

  /// Marks a reminder as opened (`PATCH /reminders/:id/open`) and returns the
  /// authoritative server `openedAt` timestamp.
  Future<DateTime> markOpened(String reminderId);
}

class DioRemindersRepository implements RemindersRepository {
  DioRemindersRepository({required this.dio});

  final Dio dio;

  static const ApiException _malformedResponseException = ApiException(
    message: 'Unexpected response from server. Please try again.',
  );

  @override
  Future<RemindersFeedResponse> getFeed({
    int limit = 50,
    bool unreadOnly = false,
  }) async {
    try {
      final response = await dio.get<Object?>(
        '/reminders',
        queryParameters: <String, Object?>{
          'limit': limit,
          if (unreadOnly) 'unreadOnly': true,
        },
      );
      return RemindersFeedResponse.fromJson(response.data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    } on FormatException {
      throw _malformedResponseException;
    } on TypeError {
      throw _malformedResponseException;
    }
  }

  @override
  Future<DateTime> markOpened(String reminderId) async {
    try {
      final response = await dio.patch<Object?>('/reminders/$reminderId/open');
      final data = response.data;
      if (data is! Map) {
        throw _malformedResponseException;
      }
      final reminder = data['reminder'];
      if (reminder is! Map) {
        throw _malformedResponseException;
      }
      final rawOpenedAt = reminder['openedAt'];
      if (rawOpenedAt is! String || rawOpenedAt.isEmpty) {
        throw _malformedResponseException;
      }
      return DateTime.parse(rawOpenedAt);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    } on FormatException {
      throw _malformedResponseException;
    } on TypeError {
      throw _malformedResponseException;
    }
  }
}
