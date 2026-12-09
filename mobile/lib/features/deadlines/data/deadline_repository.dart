import 'package:dio/dio.dart';
import '../../../core/network/api_exception.dart';
import 'deadline_model.dart';

abstract class DeadlineRepository {
  Future<ParsedDeadlinePreview> parse({
    required String text,
    String? timezone,
  });

  Future<RankedNextResponse> getNext();

  Future<List<DeadlineModel>> list({
    String status = 'active',
    String? subject,
  });

  Future<DeadlineModel> getById(String id);

  Future<CreateDeadlineResult> create({
    required String title,
    String? subject,
    DateTime? dueAt,
    bool hasDueTime = true,
    double? effortHours,
  });

  Future<DeadlineModel> update(
    String id, {
    String? title,
    String? subject,
    bool clearSubject = false,
    DateTime? dueAt,
    bool clearDueAt = false,
    bool? hasDueTime,
    double? effortHours,
    bool clearEffortHours = false,
    String? status,
  });

  Future<void> delete(String id);
}

class DioDeadlineRepository implements DeadlineRepository {
  DioDeadlineRepository({required this.dio});

  final Dio dio;

  static const ApiException _malformedResponseException = ApiException(
    message: 'Unexpected response from server. Please try again.',
  );

  @override
  Future<ParsedDeadlinePreview> parse({
    required String text,
    String? timezone,
  }) async {
    try {
      final body = <String, dynamic>{'text': text.trim()};
      if (timezone != null && timezone.trim().isNotEmpty) {
        body['timezone'] = timezone.trim();
      }
      final response = await dio.post<dynamic>('/deadlines/parse', data: body);
      final data = response.data;
      if (data is! Map<String, dynamic>) {
        throw _malformedResponseException;
      }
      return ParsedDeadlinePreview.fromJson(data['preview']);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    } on FormatException {
      throw _malformedResponseException;
    } on TypeError {
      throw _malformedResponseException;
    }
  }

  @override
  Future<RankedNextResponse> getNext() async {
    try {
      final response = await dio.get<dynamic>('/deadlines/next');
      return RankedNextResponse.fromJson(response.data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    } on FormatException {
      throw _malformedResponseException;
    } on TypeError {
      throw _malformedResponseException;
    }
  }

  @override
  Future<List<DeadlineModel>> list({
    String status = 'active',
    String? subject,
  }) async {
    try {
      final queryParams = <String, dynamic>{'status': status};
      if (subject != null && subject.trim().isNotEmpty) {
        queryParams['subject'] = subject.trim();
      }
      final response = await dio.get<dynamic>(
        '/deadlines',
        queryParameters: queryParams,
      );
      final data = response.data;
      if (data is! Map<String, dynamic> || data['deadlines'] is! List) {
        throw _malformedResponseException;
      }
      return (data['deadlines'] as List)
          .map(DeadlineModel.fromJson)
          .toList();
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    } on FormatException {
      throw _malformedResponseException;
    } on TypeError {
      throw _malformedResponseException;
    }
  }

  @override
  Future<DeadlineModel> getById(String id) async {
    try {
      final response = await dio.get<dynamic>('/deadlines/$id');
      final data = response.data;
      if (data is! Map<String, dynamic>) {
        throw _malformedResponseException;
      }
      return DeadlineModel.fromJson(data['deadline']);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    } on FormatException {
      throw _malformedResponseException;
    } on TypeError {
      throw _malformedResponseException;
    }
  }

  @override
  Future<CreateDeadlineResult> create({
    required String title,
    String? subject,
    DateTime? dueAt,
    bool hasDueTime = true,
    double? effortHours,
  }) async {
    try {
      final body = <String, dynamic>{
        'title': title.trim(),
        'hasDueTime': hasDueTime,
      };
      if (subject != null && subject.trim().isNotEmpty) {
        body['subject'] = subject.trim();
      }
      if (dueAt != null) {
        body['dueAt'] = dueAt.toUtc().toIso8601String();
      }
      if (effortHours != null) {
        body['effortHours'] = effortHours;
      }

      final response = await dio.post<dynamic>('/deadlines', data: body);
      final data = response.data;
      if (data is! Map<String, dynamic>) {
        throw _malformedResponseException;
      }
      final deadline = DeadlineModel.fromJson(data['deadline']);
      final rawCount = data['remindersScheduled'];
      final remindersScheduled = rawCount is int ? rawCount : 0;

      return CreateDeadlineResult(
        deadline: deadline,
        remindersScheduled: remindersScheduled,
      );
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    } on FormatException {
      throw _malformedResponseException;
    } on TypeError {
      throw _malformedResponseException;
    }
  }

  @override
  Future<DeadlineModel> update(
    String id, {
    String? title,
    String? subject,
    bool clearSubject = false,
    DateTime? dueAt,
    bool clearDueAt = false,
    bool? hasDueTime,
    double? effortHours,
    bool clearEffortHours = false,
    String? status,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (title != null) body['title'] = title.trim();
      if (clearSubject) {
        body['subject'] = null;
      } else if (subject != null) {
        body['subject'] = subject.trim().isEmpty ? null : subject.trim();
      }
      if (clearDueAt) {
        body['dueAt'] = null;
      } else if (dueAt != null) {
        body['dueAt'] = dueAt.toUtc().toIso8601String();
      }
      if (hasDueTime != null) body['hasDueTime'] = hasDueTime;
      if (clearEffortHours) {
        body['effortHours'] = null;
      } else if (effortHours != null) {
        body['effortHours'] = effortHours;
      }
      if (status != null) body['status'] = status;

      final response = await dio.patch<dynamic>('/deadlines/$id', data: body);
      final data = response.data;
      if (data is! Map<String, dynamic>) {
        throw _malformedResponseException;
      }
      return DeadlineModel.fromJson(data['deadline']);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    } on FormatException {
      throw _malformedResponseException;
    } on TypeError {
      throw _malformedResponseException;
    }
  }

  @override
  Future<void> delete(String id) async {
    try {
      await dio.delete<dynamic>('/deadlines/$id');
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }
}
