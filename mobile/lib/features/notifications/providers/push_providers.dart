import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../auth/providers/auth_controller.dart';
import '../data/device_push_repository.dart';
import '../data/push_notification_service.dart';
import 'reminders_providers.dart';

enum PushRegistrationStatus {
  loading,
  enabled,
  permissionDenied,
  notRegistered,
  notConfigured,
}

@immutable
class PushRegistrationState {
  const PushRegistrationState({
    required this.status,
    this.backendConfigured = false,
    this.registeredDeviceCount = 0,
    this.isBusy = false,
    this.diagnosticMessage,
  });

  static const PushRegistrationState initial = PushRegistrationState(
    status: PushRegistrationStatus.notConfigured,
  );

  final PushRegistrationStatus status;
  final bool backendConfigured;
  final int registeredDeviceCount;
  final bool isBusy;
  final String? diagnosticMessage;

  PushRegistrationState copyWith({
    PushRegistrationStatus? status,
    bool? backendConfigured,
    int? registeredDeviceCount,
    bool? isBusy,
    String? diagnosticMessage,
    bool clearDiagnostic = false,
  }) {
    return PushRegistrationState(
      status: status ?? this.status,
      backendConfigured: backendConfigured ?? this.backendConfigured,
      registeredDeviceCount:
          registeredDeviceCount ?? this.registeredDeviceCount,
      isBusy: isBusy ?? this.isBusy,
      diagnosticMessage: clearDiagnostic
          ? null
          : (diagnosticMessage ?? this.diagnosticMessage),
    );
  }
}

final pushNotificationServiceProvider = Provider<PushNotificationService>((ref) {
  return FirebasePushNotificationService();
});

final devicePushRepositoryProvider = Provider<DevicePushRepository>((ref) {
  final dio = ref.watch(dioProvider);
  return DioDevicePushRepository(dio: dio);
});

/// Pending route triggered by tapping a push notification (foreground,
/// background, or cold start). Consumed by [KheyalApp] when authenticated.
class PendingNotificationRouteNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setRoute(String route) {
    state = route;
  }

  void clear() {
    if (state != null) {
      state = null;
    }
  }
}

final pendingNotificationRouteProvider =
    NotifierProvider<PendingNotificationRouteNotifier, String?>(
  PendingNotificationRouteNotifier.new,
);

/// Account-isolated Flutter FCM lifecycle controller (M3.4b).
///
/// Guards every async operation with `_accountEpoch` + `_isStaleAccount` so
/// late callbacks or `onTokenRefresh` events from Account A can never register
/// under Account B.
class PushNotificationController extends Notifier<PushRegistrationState> {
  static const Duration _logoutStepTimeout = Duration(seconds: 4);

  int _accountEpoch = 0;
  String? _activeRegisteredToken;
  StreamSubscription<String>? _tokenRefreshSub;

  bool _isStaleAccount(int epoch, String? expectedUserId) {
    return epoch != _accountEpoch ||
        ref.read(authControllerProvider).user?.id != expectedUserId;
  }

  @override
  PushRegistrationState build() {
    _accountEpoch++;
    _activeRegisteredToken = null;
    _tokenRefreshSub?.cancel();
    _tokenRefreshSub = null;

    ref.onDispose(() {
      _accountEpoch++;
      _tokenRefreshSub?.cancel();
      _tokenRefreshSub = null;
    });

    final epoch = _accountEpoch;
    final userId = ref.watch(authControllerProvider.select((s) => s.user?.id));
    if (userId == null) {
      return PushRegistrationState.initial;
    }

    Future.microtask(() => _syncForAuthenticatedUser(epoch, userId));
    return const PushRegistrationState(status: PushRegistrationStatus.loading);
  }

  Future<void> _syncForAuthenticatedUser(int epoch, String userId) async {
    final service = ref.read(pushNotificationServiceProvider);
    final repo = ref.read(devicePushRepositoryProvider);

    // Fetch backend status even when local Firebase is absent so Settings
    // accurately reflects backend & device readiness.
    DevicePushStatus? backendStatus;
    try {
      backendStatus = await repo.getStatus();
    } catch (_) {
      backendStatus = null;
    }
    if (_isStaleAccount(epoch, userId)) return;

    if (!service.isAvailable) {
      state = PushRegistrationState(
        status: PushRegistrationStatus.notConfigured,
        backendConfigured: backendStatus?.configured ?? false,
        registeredDeviceCount: backendStatus?.count ?? 0,
      );
      return;
    }

    await service.initialize(
      onForegroundMessage: (_) {
        if (!_isStaleAccount(epoch, userId)) {
          ref.read(remindersFeedProvider.notifier).refresh();
        }
      },
      onNotificationTap: (route) {
        if (!_isStaleAccount(epoch, userId)) {
          // M34C-L-01: Refresh the reminders feed so a newly delivered
          // background notification appears immediately in Notification Centre,
          // skipping a duplicate fetch if a load is already in flight.
          final feedState = ref.read(remindersFeedProvider);
          if (!feedState.isLoading) {
            ref.read(remindersFeedProvider.notifier).refresh();
          }
          ref.read(pendingNotificationRouteProvider.notifier).setRoute(route);
        }
      },
    );
    if (_isStaleAccount(epoch, userId)) return;

    final initialRoute = await service.consumeInitialRoute();
    if (_isStaleAccount(epoch, userId)) return;
    if (initialRoute != null) {
      ref.read(pendingNotificationRouteProvider.notifier).setRoute(initialRoute);
    }

    _tokenRefreshSub?.cancel();
    _tokenRefreshSub = service.onTokenRefresh.listen((newToken) {
      _handleTokenRefresh(epoch, userId, newToken);
    });

    final permission = await service.getPermissionStatus();
    if (_isStaleAccount(epoch, userId)) return;

    if (permission == PushPermissionStatus.denied) {
      state = PushRegistrationState(
        status: PushRegistrationStatus.permissionDenied,
        backendConfigured: backendStatus?.configured ?? false,
        registeredDeviceCount: backendStatus?.count ?? 0,
      );
      return;
    }

    if (permission == PushPermissionStatus.authorized ||
        permission == PushPermissionStatus.provisional) {
      await _registerCurrentDeviceToken(
        epoch: epoch,
        userId: userId,
        backendStatus: backendStatus,
      );
      return;
    }

    state = PushRegistrationState(
      status: PushRegistrationStatus.notRegistered,
      backendConfigured: backendStatus?.configured ?? false,
      registeredDeviceCount: backendStatus?.count ?? 0,
    );
  }

  Future<void> _handleTokenRefresh(
    int epoch,
    String userId,
    String newToken,
  ) async {
    if (_isStaleAccount(epoch, userId)) return;
    final trimmed = newToken.trim();
    if (trimmed.isEmpty) return;

    final service = ref.read(pushNotificationServiceProvider);
    final repo = ref.read(devicePushRepositoryProvider);
    try {
      await repo.registerToken(
        platform: service.platform,
        fcmToken: trimmed,
      );
      if (_isStaleAccount(epoch, userId)) return;
      _activeRegisteredToken = trimmed;
      final refreshedStatus = await repo.getStatus();
      if (_isStaleAccount(epoch, userId)) return;
      state = state.copyWith(
        status: PushRegistrationStatus.enabled,
        backendConfigured: refreshedStatus.configured,
        registeredDeviceCount: refreshedStatus.count,
        clearDiagnostic: true,
      );
    } catch (_) {
      // Non-fatal: keep existing state; user can retry from Profile & Settings.
    }
  }

  Future<String?> _registerCurrentDeviceToken({
    required int epoch,
    required String userId,
    DevicePushStatus? backendStatus,
  }) async {
    final service = ref.read(pushNotificationServiceProvider);
    final repo = ref.read(devicePushRepositoryProvider);

    final token = await service.getToken();
    if (_isStaleAccount(epoch, userId)) return null;

    if (token == null || token.isEmpty) {
      // Never silently report push as enabled when no device token is registered.
      state = PushRegistrationState(
        status: PushRegistrationStatus.notRegistered,
        backendConfigured: backendStatus?.configured ?? state.backendConfigured,
        registeredDeviceCount:
            backendStatus?.count ?? state.registeredDeviceCount,
        diagnosticMessage:
            'Device push token unavailable. Check Play Services and try again.',
      );
      return 'Device push token is currently unavailable.';
    }

    try {
      await repo.registerToken(
        platform: service.platform,
        fcmToken: token,
      );
      if (_isStaleAccount(epoch, userId)) return null;
      _activeRegisteredToken = token;

      DevicePushStatus? updatedStatus = backendStatus;
      try {
        updatedStatus = await repo.getStatus();
      } catch (_) {}
      if (_isStaleAccount(epoch, userId)) return null;

      state = PushRegistrationState(
        status: PushRegistrationStatus.enabled,
        backendConfigured: updatedStatus?.configured ?? state.backendConfigured,
        registeredDeviceCount:
            updatedStatus?.count ?? (state.registeredDeviceCount + 1),
      );
      return null;
    } on ApiException catch (err) {
      if (_isStaleAccount(epoch, userId)) return null;
      state = state.copyWith(
        status: PushRegistrationStatus.notRegistered,
        isBusy: false,
        diagnosticMessage: err.message,
      );
      return err.message;
    } catch (_) {
      if (_isStaleAccount(epoch, userId)) return null;
      const msg = 'Unable to register this device for push notifications.';
      state = state.copyWith(
        status: PushRegistrationStatus.notRegistered,
        isBusy: false,
        diagnosticMessage: msg,
      );
      return msg;
    }
  }

  /// Requests Android 13+ / iOS permission and registers the FCM token.
  /// Returns a user-facing message on error/denial, or `null` on success.
  Future<String?> enableNotifications() async {
    if (state.isBusy) return null;
    final epoch = _accountEpoch;
    final userId = ref.read(authControllerProvider).user?.id;
    if (userId == null) return 'Please log in to enable notifications.';

    final service = ref.read(pushNotificationServiceProvider);
    if (!service.isAvailable) {
      return 'Mobile push notifications are not configured on this build.';
    }

    state = state.copyWith(isBusy: true, clearDiagnostic: true);

    try {
      final permission = await service.requestPermission();
      if (_isStaleAccount(epoch, userId)) return null;

      if (permission == PushPermissionStatus.denied) {
        state = state.copyWith(
          status: PushRegistrationStatus.permissionDenied,
          isBusy: false,
        );
        return 'Notification permission denied. Enable it in system settings.';
      }

      if (permission == PushPermissionStatus.unavailable) {
        state = state.copyWith(
          status: PushRegistrationStatus.notConfigured,
          isBusy: false,
        );
        return 'Mobile push notifications are unavailable on this device.';
      }

      await service.initialize(
        onForegroundMessage: (_) {
          if (!_isStaleAccount(epoch, userId)) {
            ref.read(remindersFeedProvider.notifier).refresh();
          }
        },
        onNotificationTap: (route) {
          if (!_isStaleAccount(epoch, userId)) {
            ref.read(pendingNotificationRouteProvider.notifier).setRoute(route);
          }
        },
      );
      if (_isStaleAccount(epoch, userId)) return null;

      return await _registerCurrentDeviceToken(
        epoch: epoch,
        userId: userId,
      );
    } finally {
      if (!_isStaleAccount(epoch, userId) && state.isBusy) {
        state = state.copyWith(isBusy: false);
      }
    }
  }

  /// Sends a test push via `POST /push/test`. Returns a user-facing result.
  Future<({bool ok, String message})> sendTestPush() async {
    final epoch = _accountEpoch;
    final userId = ref.read(authControllerProvider).user?.id;
    if (userId == null) {
      return (ok: false, message: 'Please log in first.');
    }

    state = state.copyWith(isBusy: true);
    try {
      final summary =
          await ref.read(devicePushRepositoryProvider).sendTestPush();
      if (_isStaleAccount(epoch, userId)) {
        return (ok: false, message: 'Session changed.');
      }
      if (!summary.mobileConfigured && summary.deliveredCount == 0) {
        return (
          ok: false,
          message: 'Server Firebase credentials are not configured yet.',
        );
      }
      return (
        ok: true,
        message: summary.deliveredCount > 0
            ? 'Test notification sent!'
            : 'Test request processed (no active deliveries confirmed).',
      );
    } on ApiException catch (err) {
      return (ok: false, message: err.message);
    } catch (_) {
      return (
        ok: false,
        message: 'Unable to send test notification. Please try again.',
      );
    } finally {
      if (!_isStaleAccount(epoch, userId)) {
        state = state.copyWith(isBusy: false);
      }
    }
  }

  /// Mandatory M3.4b logout safeguard executed BEFORE session revocation:
  /// 1. Independently attempts `DELETE /push/devices` with current Bearer token.
  /// 2. Independently attempts `FirebaseMessaging.instance.deleteToken()`.
  /// Both have bounded timeouts and neither failure blocks the other or logout.
  Future<({bool unregistered, bool rotated})> unregisterAndRotateOnLogout() async {
    _accountEpoch++;
    _tokenRefreshSub?.cancel();
    _tokenRefreshSub = null;

    final service = ref.read(pushNotificationServiceProvider);
    final repo = ref.read(devicePushRepositoryProvider);

    String? token = _activeRegisteredToken;
    _activeRegisteredToken = null;

    if (token == null && service.isAvailable) {
      try {
        token = await service.getToken().timeout(_logoutStepTimeout);
      } catch (_) {
        token = null;
      }
    }

    var unregistered = false;
    if (token != null && token.isNotEmpty) {
      try {
        await repo
            .unregisterToken(fcmToken: token)
            .timeout(_logoutStepTimeout);
        unregistered = true;
      } catch (_) {
        // Non-fatal: proceed independently to token rotation and session logout.
      }
    }

    var rotated = false;
    if (service.isAvailable) {
      try {
        rotated = await service.deleteToken().timeout(_logoutStepTimeout);
      } catch (_) {
        rotated = false;
      }
    }

    state = PushRegistrationState(
      status: PushRegistrationStatus.notConfigured,
      diagnosticMessage: (!rotated && service.isAvailable)
          ? 'Local push token rotation did not complete during logout.'
          : null,
    );

    return (unregistered: unregistered, rotated: rotated);
  }
}

final pushNotificationControllerProvider =
    NotifierProvider<PushNotificationController, PushRegistrationState>(
  PushNotificationController.new,
);
