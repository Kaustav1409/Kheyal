import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../auth/providers/auth_controller.dart';
import '../data/reminder_feed_model.dart';
import '../data/reminders_repository.dart';

final remindersRepositoryProvider = Provider<RemindersRepository>((ref) {
  final dio = ref.watch(dioProvider);
  return DioRemindersRepository(dio: dio);
});

/// Account-isolated Notification Centre feed provider backed by
/// `GET /reminders` and `PATCH /reminders/:id/open`.
///
/// Mirrors the M2.2/M3.2 `_accountEpoch` + `_isStaleAccount` pattern so logout
/// immediately clears cached notifications and late responses from Account A
/// can never overwrite Account B's state or clear Account B's in-flight guards.
class RemindersFeedController extends AsyncNotifier<RemindersFeedResponse> {
  int _accountEpoch = 0;
  final Set<String> _inFlightOpenIds = <String>{};
  final Map<String, DateTime> _locallyOpenedAt = <String, DateTime>{};

  bool _isStaleAccount(int epoch, String? expectedUserId) {
    return epoch != _accountEpoch ||
        ref.read(authControllerProvider).user?.id != expectedUserId;
  }

  /// Reconciles a server feed snapshot with any reminders already marked opened
  /// locally in the current account epoch so a stale `GET /reminders` started
  /// before `PATCH /reminders/:id/open` committed cannot revert read state.
  RemindersFeedResponse _reconcileFeed(RemindersFeedResponse feed) {
    if (_locallyOpenedAt.isEmpty) {
      return feed;
    }

    var staleUnreadCorrected = 0;
    final reconciled = feed.reminders.map((item) {
      if (!item.isUnread) {
        // Server has caught up; prune local bookkeeping.
        _locallyOpenedAt.remove(item.id);
        return item;
      }
      final localOpenedAt = _locallyOpenedAt[item.id];
      if (localOpenedAt != null) {
        staleUnreadCorrected++;
        return item.copyWith(openedAt: localOpenedAt);
      }
      return item;
    }).toList();

    if (staleUnreadCorrected == 0) {
      return feed;
    }

    return feed.copyWith(
      reminders: reconciled,
      unreadCount: (feed.unreadCount - staleUnreadCorrected).clamp(0, 1 << 30),
    );
  }

  @override
  Future<RemindersFeedResponse> build() async {
    _accountEpoch++;
    _inFlightOpenIds.clear();
    _locallyOpenedAt.clear();
    final epoch = _accountEpoch;
    final userId = ref.watch(authControllerProvider.select((s) => s.user?.id));
    if (userId == null) {
      return RemindersFeedResponse.empty;
    }

    final repo = ref.read(remindersRepositoryProvider);
    final feed = await repo.getFeed();
    if (_isStaleAccount(epoch, userId)) {
      return RemindersFeedResponse.empty;
    }
    return _reconcileFeed(feed);
  }

  /// Refreshes the notification feed from `GET /reminders`.
  ///
  /// When data is already loaded, transient network failures preserve the
  /// existing cached feed and return a user-facing error message instead of
  /// wiping the screen. Returns `null` on success.
  Future<String?> refresh() async {
    final epoch = _accountEpoch;
    final userId = ref.read(authControllerProvider).user?.id;
    if (userId == null) return null;

    final hasCachedData = state.hasValue;
    if (!hasCachedData) {
      state = const AsyncValue.loading();
    }

    try {
      final feed = await ref.read(remindersRepositoryProvider).getFeed();
      if (_isStaleAccount(epoch, userId)) return null;
      state = AsyncValue.data(_reconcileFeed(feed));
      return null;
    } on ApiException catch (err, st) {
      if (_isStaleAccount(epoch, userId)) return null;
      if (!hasCachedData) {
        state = AsyncValue.error(err, st);
      }
      return err.message;
    } catch (err, st) {
      if (_isStaleAccount(epoch, userId)) return null;
      const message = 'Unable to refresh notifications. Please try again.';
      if (!hasCachedData) {
        state = AsyncValue.error(const ApiException(message: message), st);
      }
      return message;
    }
  }

  /// Marks a single reminder as opened via `PATCH /reminders/:id/open`.
  ///
  /// Deduplicates concurrent taps for the same [reminderId], is a no-op if
  /// already read, and never corrupts `unreadCount` on failure.
  Future<String?> markOpened(String reminderId) async {
    final epoch = _accountEpoch;
    final userId = ref.read(authControllerProvider).user?.id;
    if (userId == null) return null;

    final current = state.asData?.value;
    if (current != null) {
      final match = current.reminders
          .where((item) => item.id == reminderId)
          .firstOrNull;
      if (match != null && !match.isUnread) {
        return null;
      }
    }

    if (_inFlightOpenIds.contains(reminderId)) {
      return null;
    }
    _inFlightOpenIds.add(reminderId);

    try {
      final openedAt =
          await ref.read(remindersRepositoryProvider).markOpened(reminderId);
      if (_isStaleAccount(epoch, userId)) return null;

      _locallyOpenedAt[reminderId] = openedAt;

      final latest = state.asData?.value;
      if (latest != null) {
        var decremented = false;
        final updatedList = latest.reminders.map((item) {
          if (item.id == reminderId) {
            if (item.isUnread) {
              decremented = true;
            }
            return item.copyWith(openedAt: openedAt);
          }
          return item;
        }).toList();

        final nextUnread = decremented
            ? (latest.unreadCount - 1).clamp(0, 1 << 30)
            : latest.unreadCount;

        state = AsyncValue.data(
          latest.copyWith(reminders: updatedList, unreadCount: nextUnread),
        );
      }
      return null;
    } on ApiException catch (err) {
      if (_isStaleAccount(epoch, userId)) return null;

      // If the reminder/deadline was deleted on the server, prune it locally.
      if (err.statusCode == 404) {
        final latest = state.asData?.value;
        if (latest != null) {
          var wasUnread = false;
          final remaining = <ReminderFeedItem>[];
          for (final item in latest.reminders) {
            if (item.id == reminderId) {
              wasUnread = item.isUnread;
            } else {
              remaining.add(item);
            }
          }
          final nextUnread = wasUnread
              ? (latest.unreadCount - 1).clamp(0, 1 << 30)
              : latest.unreadCount;
          state = AsyncValue.data(
            latest.copyWith(reminders: remaining, unreadCount: nextUnread),
          );
        }
      }
      return err.message;
    } catch (_) {
      if (_isStaleAccount(epoch, userId)) return null;
      return 'Unable to update notification status. Please try again.';
    } finally {
      if (!_isStaleAccount(epoch, userId)) {
        _inFlightOpenIds.remove(reminderId);
      }
    }
  }
}

final remindersFeedProvider =
    AsyncNotifierProvider<RemindersFeedController, RemindersFeedResponse>(
  RemindersFeedController.new,
);

/// Derived unread count for the Home Dashboard notification bell badge.
final unreadRemindersCountProvider = Provider<int>((ref) {
  final feedAsync = ref.watch(remindersFeedProvider);
  return feedAsync.asData?.value.unreadCount ?? 0;
});
