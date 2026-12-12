import 'package:dio/dio.dart';
import '../../../core/network/api_exception.dart';

class DevicePushStatus {
  const DevicePushStatus({
    required this.configured,
    required this.count,
  });

  final bool configured;
  final int count;

  factory DevicePushStatus.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Invalid device push status payload.');
    }
    final map = Map<String, Object?>.from(raw);
    final configured = map['configured'] is bool ? map['configured']! as bool : false;
    final count = map['count'] is num ? (map['count']! as num).toInt() : 0;
    return DevicePushStatus(
      configured: configured,
      count: count < 0 ? 0 : count,
    );
  }
}

class TestPushSummary {
  const TestPushSummary({
    required this.deliveredCount,
    required this.mobileConfigured,
    required this.mobileDelivered,
  });

  final int deliveredCount;
  final bool mobileConfigured;
  final int mobileDelivered;

  factory TestPushSummary.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Invalid test push response.');
    }
    final map = Map<String, Object?>.from(raw);
    final deliveredCount =
        map['deliveredCount'] is num ? (map['deliveredCount']! as num).toInt() : 0;
    final mobile = map['mobile'] is Map
        ? Map<String, Object?>.from(map['mobile']! as Map)
        : const <String, Object?>{};
    final mobileConfigured =
        mobile['configured'] is bool ? mobile['configured']! as bool : false;
    final mobileDelivered =
        mobile['delivered'] is num ? (mobile['delivered']! as num).toInt() : 0;
    return TestPushSummary(
      deliveredCount: deliveredCount,
      mobileConfigured: mobileConfigured,
      mobileDelivered: mobileDelivered,
    );
  }
}

abstract class DevicePushRepository {
  Future<DevicePushStatus> getStatus();

  Future<void> registerToken({
    required String platform,
    required String fcmToken,
    String? deviceName,
  });

  Future<void> unregisterToken({required String fcmToken});

  Future<TestPushSummary> sendTestPush();
}

class DioDevicePushRepository implements DevicePushRepository {
  DioDevicePushRepository({required this.dio});

  final Dio dio;

  static const ApiException _malformedResponseException = ApiException(
    message: 'Unexpected response from server. Please try again.',
  );

  @override
  Future<DevicePushStatus> getStatus() async {
    try {
      final response = await dio.get<Object?>('/push/devices');
      return DevicePushStatus.fromJson(response.data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    } on FormatException {
      throw _malformedResponseException;
    } on TypeError {
      throw _malformedResponseException;
    }
  }

  @override
  Future<void> registerToken({
    required String platform,
    required String fcmToken,
    String? deviceName,
  }) async {
    try {
      await dio.post<Object?>(
        '/push/devices',
        data: <String, Object?>{
          'platform': platform,
          'fcmToken': fcmToken,
          if (deviceName != null && deviceName.trim().isNotEmpty)
            'deviceName': deviceName.trim(),
        },
      );
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  @override
  Future<void> unregisterToken({required String fcmToken}) async {
    try {
      await dio.delete<Object?>(
        '/push/devices',
        data: <String, Object?>{'fcmToken': fcmToken},
      );
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    }
  }

  @override
  Future<TestPushSummary> sendTestPush() async {
    try {
      final response = await dio.post<Object?>('/push/test');
      return TestPushSummary.fromJson(response.data);
    } on DioException catch (err) {
      throw ApiException.fromDioException(err);
    } on FormatException {
      throw _malformedResponseException;
    } on TypeError {
      throw _malformedResponseException;
    }
  }
}
