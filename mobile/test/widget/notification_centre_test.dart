import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kheyal_mobile/core/network/api_exception.dart';
import 'package:kheyal_mobile/core/storage/secure_token_storage.dart';
import 'package:kheyal_mobile/core/theme/kheyal_theme.dart';
import 'package:kheyal_mobile/features/auth/data/auth_repository.dart';
import 'package:kheyal_mobile/features/auth/data/user_model.dart';
import 'package:kheyal_mobile/features/auth/providers/auth_controller.dart';
import 'package:kheyal_mobile/features/deadlines/data/deadline_model.dart';
import 'package:kheyal_mobile/features/deadlines/data/deadline_repository.dart';
import 'package:kheyal_mobile/features/deadlines/providers/deadlines_providers.dart';
import 'package:kheyal_mobile/features/notifications/data/reminder_feed_model.dart';
import 'package:kheyal_mobile/features/notifications/data/reminders_repository.dart';
import 'package:kheyal_mobile/features/notifications/presentation/notification_centre_screen.dart';
import 'package:kheyal_mobile/features/notifications/providers/reminders_providers.dart';

class _NotifWidgetTokenStorage implements TokenStorage {
  String? token = 'tok_test';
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

class _NotifWidgetAuthRepo implements AuthRepository {
  @override
  Future<UserModel> getMe({bool skipUnauthorizedHandler = false}) async =>
      UserModel(
        id: 'user-1',
        email: 'student@college.edu',
        displayName: 'Kaustav Ghosh',
        timezone: 'Asia/Kolkata',
        createdAt: DateTime.utc(2026, 12, 9),
      );

  @override
  Future<AuthSessionResult> login({
    required String email,
    required String password,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> logout() async {}

  @override
  Future<AuthSessionResult> signup({
    required String email,
    required String password,
    String? displayName,
    String? timezone,
  }) =>
      throw UnimplementedError();
}

class _NotifWidgetRemindersRepo implements RemindersRepository {
  RemindersFeedResponse feed = RemindersFeedResponse.empty;
  Object? loadError;
  int markOpenedCalls = 0;
  String? lastOpenedId;
  Completer<DateTime>? openCompleter;

  @override
  Future<RemindersFeedResponse> getFeed({
    int limit = 50,
    bool unreadOnly = false,
  }) async {
    if (loadError != null) throw loadError!;
    return feed;
  }

  @override
  Future<DateTime> markOpened(String reminderId) async {
    markOpenedCalls++;
    lastOpenedId = reminderId;
    if (openCompleter != null) {
      final c = openCompleter!;
      openCompleter = null;
      return c.future;
    }
    return DateTime(2026, 12, 11, 15, 31);
  }
}

class _NotifWidgetDeadlineRepo implements DeadlineRepository {
  DeadlineModel? deadlineToReturn;
  Object? getByIdError;

  @override
  Future<DeadlineModel> getById(String id) async {
    if (getByIdError != null) throw getByIdError!;
    return deadlineToReturn ??
        DeadlineModel(
          id: id,
          title: 'DBMS Assignment',
          subject: 'DBMS',
          dueAt: DateTime.utc(2026, 12, 12, 10, 0),
          hasDueTime: true,
          effortHours: 2.0,
          status: 'active',
          createdAt: DateTime.utc(2026, 12, 9),
          updatedAt: DateTime.utc(2026, 12, 9),
        );
  }

  @override
  Future<RankedNextResponse> getNext() async =>
      const RankedNextResponse(rankedDeadlines: [], overdueCount: 0);

  @override
  Future<List<DeadlineModel>> list({
    String status = 'active',
    String? subject,
  }) async =>
      const [];

  @override
  Future<CreateDeadlineResult> create({
    required String title,
    String? subject,
    DateTime? dueAt,
    bool hasDueTime = true,
    double? effortHours,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> delete(String id) async {}

  @override
  Future<ParsedDeadlinePreview> parse({
    required String text,
    String? timezone,
  }) =>
      throw UnimplementedError();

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
  }) =>
      throw UnimplementedError();
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<ProviderContainer> _pumpNotifications(
  WidgetTester tester, {
  required _NotifWidgetRemindersRepo remindersRepo,
  _NotifWidgetDeadlineRepo? deadlineRepo,
  DateTime? now,
}) async {
  final container = ProviderContainer(
    overrides: [
      tokenStorageProvider.overrideWithValue(_NotifWidgetTokenStorage()),
      authRepositoryProvider.overrideWithValue(_NotifWidgetAuthRepo()),
      remindersRepositoryProvider.overrideWithValue(remindersRepo),
      deadlineRepositoryProvider.overrideWithValue(
        deadlineRepo ?? _NotifWidgetDeadlineRepo(),
      ),
    ],
  );
  addTearDown(container.dispose);
  await container.read(authControllerProvider.notifier).bootstrap();

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: KheyalTheme.light(),
        home: NotificationCentreScreen(
          nowOverride: now ?? DateTime(2026, 12, 11, 15, 30),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

ReminderFeedItem _item({
  required String id,
  required String deadlineId,
  required String title,
  required String body,
  required DateTime sentAt,
  String kind = '6h',
  DateTime? openedAt,
}) {
  return ReminderFeedItem(
    id: id,
    deadlineId: deadlineId,
    kind: kind,
    status: 'sent',
    sendAt: sentAt,
    sentAt: sentAt,
    openedAt: openedAt,
    title: title,
    body: body,
    deadline: ReminderDeadlineSummary(
      id: deadlineId,
      title: 'DBMS Assignment',
      subject: 'DBMS',
      dueAt: DateTime(2026, 12, 12, 10, 0),
      hasDueTime: true,
      status: 'active',
    ),
  );
}

void main() {
  group('NotificationCentreScreen (Stitch Screen 16 — M3.3)', () {
    testWidgets(
      'renders Today, Yesterday, and Earlier groups, filter pills, and unread/read states',
      (tester) async {
        _setViewport(tester, const Size(393, 852));
        final now = DateTime(2026, 12, 11, 15, 30);
        final repo = _NotifWidgetRemindersRepo()
          ..feed = RemindersFeedResponse(
            unreadCount: 2,
            reminders: [
              _item(
                id: 'r-today',
                deadlineId: 'd-1',
                title: 'Due in 6 hours: DBMS Assignment',
                body: '6 hours left — start now to finish comfortably.',
                sentAt: DateTime(2026, 12, 11, 15, 15),
                openedAt: null,
              ),
              _item(
                id: 'r-yest',
                deadlineId: 'd-2',
                title: 'Due tomorrow: CN Lab Report',
                body: 'Due in 24 hours. Stay on track.',
                sentAt: DateTime(2026, 12, 10, 18, 40),
                kind: '24h',
                openedAt: null,
              ),
              _item(
                id: 'r-early',
                deadlineId: 'd-3',
                title: 'OS Notes — 2 days left',
                body: '2 days remaining. Plan your start today.',
                sentAt: DateTime(2026, 12, 5, 9, 0),
                kind: '48h',
                openedAt: DateTime(2026, 12, 5, 10, 0),
              ),
            ],
          );

        await _pumpNotifications(tester, remindersRepo: repo, now: now);

        expect(find.text('Notification Centre'), findsOneWidget);
        expect(find.text('2 unread updates'), findsOneWidget);
        expect(find.text('All'), findsOneWidget);
        expect(find.text('Unread (2)'), findsOneWidget);
        expect(find.text('Mark all read'), findsNothing);
        expect(find.text('Learning'), findsNothing);
        expect(find.text('Community'), findsNothing);

        expect(find.text('Today'), findsOneWidget);
        expect(find.text('Yesterday'), findsOneWidget);
        expect(find.text('Earlier'), findsOneWidget);

        // Unread dots appear only on unread items
        expect(
          find.byKey(const ValueKey('notification_unread_dot_r-today')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('notification_unread_dot_r-yest')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('notification_unread_dot_r-early')),
          findsNothing,
        );

        // Switching to Unread filter hides Earlier read item
        await tester.tap(find.byKey(const ValueKey('notifications_filter_unread')));
        await tester.pumpAndSettle();
        expect(find.text('Earlier'), findsNothing);
        expect(find.text('Today'), findsOneWidget);
      },
    );

    testWidgets(
      'tapping notification marks opened, updates unread count, and opens DeadlineEditSheet',
      (tester) async {
        _setViewport(tester, const Size(393, 852));
        final remRepo = _NotifWidgetRemindersRepo()
          ..feed = RemindersFeedResponse(
            unreadCount: 1,
            reminders: [
              _item(
                id: 'r-open',
                deadlineId: 'dl-open',
                title: 'Due in 6 hours: DBMS Assignment',
                body: '6 hours left — start now to finish comfortably.',
                sentAt: DateTime(2026, 12, 11, 15, 15),
                openedAt: null,
              ),
            ],
          );

        await _pumpNotifications(tester, remindersRepo: remRepo);

        await tester.tap(
          find.byKey(const ValueKey('notification_view_task_r-open')),
        );
        await tester.pumpAndSettle();

        expect(remRepo.markOpenedCalls, 1);
        expect(remRepo.lastOpenedId, 'r-open');
        // DeadlineEditSheet opened for the associated deadline
        expect(find.text('Edit deadline'), findsOneWidget);
        expect(find.text('DBMS Assignment'), findsWidgets);

        // Close sheet and verify unread count updated to 0
        await tester.tap(find.byKey(const ValueKey('edit_sheet_close_button')));
        await tester.pumpAndSettle();
        expect(find.text('All caught up'), findsOneWidget);
        expect(find.text('Unread (0)'), findsOneWidget);
      },
    );

    testWidgets(
      'handles deleted deadline (404) gracefully with SnackBar without crashing',
      (tester) async {
        _setViewport(tester, const Size(393, 852));
        final remRepo = _NotifWidgetRemindersRepo()
          ..feed = RemindersFeedResponse(
            unreadCount: 1,
            reminders: [
              _item(
                id: 'r-del',
                deadlineId: 'dl-missing',
                title: 'Due tomorrow: Old Task',
                body: 'Due in 24 hours. Stay on track.',
                sentAt: DateTime(2026, 12, 11, 15, 0),
                openedAt: null,
              ),
            ],
          );
        final dlRepo = _NotifWidgetDeadlineRepo()
          ..getByIdError = const ApiException(
            message: 'Deadline not found',
            statusCode: 404,
          );

        await _pumpNotifications(
          tester,
          remindersRepo: remRepo,
          deadlineRepo: dlRepo,
        );

        await tester.tap(find.byKey(const ValueKey('notification_card_r-del')));
        await tester.pumpAndSettle();

        expect(find.text('This deadline is no longer available.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('shows empty state and retryable error state cleanly', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final repo = _NotifWidgetRemindersRepo()
        ..loadError = const ApiException(message: 'Network unreachable');

      await _pumpNotifications(tester, remindersRepo: repo);
      expect(find.text('Network unreachable'), findsOneWidget);
      expect(find.byKey(const ValueKey('notifications_retry_button')), findsOneWidget);

      // Recover to empty feed on Retry
      repo.loadError = null;
      repo.feed = RemindersFeedResponse.empty;
      await tester.tap(find.byKey(const ValueKey('notifications_retry_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('notifications_empty_state')), findsOneWidget);
      expect(find.text('All caught up!'), findsOneWidget);
    });

    testWidgets('renders without overflow at 320x568 with >=48dp touch targets', (tester) async {
      _setViewport(tester, const Size(320, 568));
      final repo = _NotifWidgetRemindersRepo()
        ..feed = RemindersFeedResponse(
          unreadCount: 1,
          reminders: [
            _item(
              id: 'r-narrow',
              deadlineId: 'dl-narrow',
              title: 'Due in 6 hours: Very Long Computer Networks Assignment Title',
              body: '6 hours left — start now to finish comfortably.',
              sentAt: DateTime(2026, 12, 11, 15, 0),
            ),
          ],
        );

      await _pumpNotifications(tester, remindersRepo: repo);
      expect(tester.takeException(), isNull);

      final backSize =
          tester.getSize(find.byKey(const ValueKey('notifications_back_button')));
      expect(backSize.width, greaterThanOrEqualTo(48));
      expect(backSize.height, greaterThanOrEqualTo(48));

      final settingsSize = tester
          .getSize(find.byKey(const ValueKey('notifications_settings_button')));
      expect(settingsSize.width, greaterThanOrEqualTo(48));
      expect(settingsSize.height, greaterThanOrEqualTo(48));
    });

    testWidgets(
      'M33-L-02: deadline fetch failing before markOpened completes emits no unhandled async error',
      (tester) async {
        _setViewport(tester, const Size(393, 852));
        final openCompleter = Completer<DateTime>();
        final remRepo = _NotifWidgetRemindersRepo()
          ..openCompleter = openCompleter
          ..feed = RemindersFeedResponse(
            unreadCount: 1,
            reminders: [
              _item(
                id: 'r-fast-err',
                deadlineId: 'dl-gone',
                title: 'Due in 6 hours: Deleted Task',
                body: '6 hours left — start now to finish comfortably.',
                sentAt: DateTime(2026, 12, 11, 15, 0),
                openedAt: null,
              ),
            ],
          );
        final dlRepo = _NotifWidgetDeadlineRepo()
          ..getByIdError = const ApiException(
            message: 'Deadline not found',
            statusCode: 404,
          );

        await _pumpNotifications(
          tester,
          remindersRepo: remRepo,
          deadlineRepo: dlRepo,
        );

        // Tap notification: getById rejects immediately while markOpened is still pending
        await tester.tap(
          find.byKey(const ValueKey('notification_card_r-fast-err')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // No unhandled async exception while openCompleter is still pending
        expect(tester.takeException(), isNull);

        // Complete markOpened and let the 404 handling finish cleanly
        openCompleter.complete(DateTime(2026, 12, 11, 15, 31));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('This deadline is no longer available.'), findsOneWidget);
      },
    );
  });
}
