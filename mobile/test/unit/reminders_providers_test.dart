import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kheyal_mobile/core/network/api_exception.dart';
import 'package:kheyal_mobile/core/storage/secure_token_storage.dart';
import 'package:kheyal_mobile/features/auth/data/auth_repository.dart';
import 'package:kheyal_mobile/features/auth/data/user_model.dart';
import 'package:kheyal_mobile/features/auth/providers/auth_controller.dart';
import 'package:kheyal_mobile/features/notifications/data/reminder_feed_model.dart';
import 'package:kheyal_mobile/features/notifications/data/reminders_repository.dart';
import 'package:kheyal_mobile/features/notifications/providers/reminders_providers.dart';

class _RemFakeTokenStorage implements TokenStorage {
  String? token = 'tok_a';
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

class _RemFakeAuthRepository implements AuthRepository {
  UserModel activeUser = UserModel(
    id: 'user-a',
    email: 'a@college.edu',
    displayName: 'Aarav Sharma',
    timezone: 'Asia/Kolkata',
    createdAt: DateTime.utc(2026, 12, 9),
  );

  @override
  Future<UserModel> getMe({bool skipUnauthorizedHandler = false}) async =>
      activeUser;

  @override
  Future<AuthSessionResult> login({
    required String email,
    required String password,
  }) async {
    return AuthSessionResult(
      user: activeUser,
      sessionToken: 'tok_${activeUser.id}',
      expiresAt: DateTime.utc(2026, 12, 20),
    );
  }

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

ReminderFeedItem _makeReminder({
  required String id,
  String deadlineId = 'dl-1',
  String kind = '6h',
  DateTime? sendAt,
  DateTime? sentAt,
  DateTime? openedAt,
  String title = 'Due in 6 hours: DBMS Assignment',
  String body = '6 hours left — start now to finish comfortably.',
}) {
  final effectiveSend = sendAt ?? DateTime.utc(2026, 12, 11, 10, 0);
  return ReminderFeedItem(
    id: id,
    deadlineId: deadlineId,
    kind: kind,
    status: 'sent',
    sendAt: effectiveSend,
    sentAt: sentAt ?? effectiveSend,
    openedAt: openedAt,
    title: title,
    body: body,
    deadline: ReminderDeadlineSummary(
      id: deadlineId,
      title: 'DBMS Assignment',
      subject: 'DBMS',
      dueAt: DateTime.utc(2026, 12, 11, 16, 0),
      hasDueTime: true,
      status: 'active',
    ),
  );
}

class _FakeRemindersRepository implements RemindersRepository {
  RemindersFeedResponse nextFeed = RemindersFeedResponse.empty;
  Completer<RemindersFeedResponse>? feedCompleter;
  Object? feedError;

  int getFeedCalls = 0;
  int markOpenedCalls = 0;
  Completer<DateTime>? openCompleter;
  Object? openError;
  DateTime openedAtResult = DateTime.utc(2026, 12, 11, 12, 0);

  @override
  Future<RemindersFeedResponse> getFeed({
    int limit = 50,
    bool unreadOnly = false,
  }) async {
    getFeedCalls++;
    if (feedCompleter != null) {
      final c = feedCompleter!;
      feedCompleter = null;
      return c.future;
    }
    if (feedError != null) throw feedError!;
    return nextFeed;
  }

  @override
  Future<DateTime> markOpened(String reminderId) async {
    markOpenedCalls++;
    if (openCompleter != null) {
      final c = openCompleter!;
      openCompleter = null;
      return c.future;
    }
    if (openError != null) throw openError!;
    return openedAtResult;
  }
}

class _FakeHttpAdapter implements HttpClientAdapter {
  _FakeHttpAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);
}

void main() {
  group('ReminderFeedModel parsing, grouping & timestamps', () {
    test('parses complete GET /reminders payload accurately', () {
      final parsed = RemindersFeedResponse.fromJson({
        'reminders': [
          {
            'id': 'rem-1',
            'deadlineId': 'dl-1',
            'kind': '6h',
            'status': 'sent',
            'sendAt': '2026-12-11T10:00:00.000Z',
            'sentAt': '2026-12-11T10:00:05.000Z',
            'openedAt': null,
            'title': 'Due in 6 hours: DBMS Assignment',
            'body': '6 hours left — start now to finish comfortably.',
            'deadline': {
              'id': 'dl-1',
              'title': 'DBMS Assignment',
              'subject': 'DBMS',
              'dueAt': '2026-12-11T16:00:00.000Z',
              'hasDueTime': true,
              'status': 'active',
            },
          },
        ],
        'unreadCount': 4,
      });

      expect(parsed.unreadCount, 4);
      expect(parsed.reminders, hasLength(1));
      final item = parsed.reminders.first;
      expect(item.id, 'rem-1');
      expect(item.deadlineId, 'dl-1');
      expect(item.kind, '6h');
      expect(item.isUnread, isTrue);
      expect(item.deadline.subject, 'DBMS');
      expect(item.deadline.hasDueTime, isTrue);
    });

    test('parses missing optional fields safely and rejects malformed payload', () {
      final parsed = RemindersFeedResponse.fromJson({
        'reminders': [
          {
            'id': 'rem-2',
            'deadlineId': 'dl-2',
            'kind': '48h',
            'status': 'sent',
            'sendAt': '2026-12-10T09:00:00.000Z',
            'sentAt': null,
            'openedAt': '2026-12-10T10:00:00.000Z',
            'title': 'Review DSA — 2 days left',
            'body': '2 days remaining. Plan your start today.',
            'deadline': {
              'id': 'dl-2',
              'title': 'Review DSA',
              'subject': null,
              'dueAt': null,
              'hasDueTime': false,
              'status': 'active',
            },
          },
        ],
        'unreadCount': 0,
      });

      final item = parsed.reminders.first;
      expect(item.isUnread, isFalse);
      expect(item.sentAt, isNull);
      expect(item.displayTimestamp, item.sendAt.toLocal());
      expect(item.deadline.subject, isNull);
      expect(item.deadline.dueAt, isNull);

      expect(
        () => RemindersFeedResponse.fromJson({'bad': true}),
        throwsA(isA<FormatException>()),
      );
    });

    test('groups reminders into Today, Yesterday, and Earlier preserving order', () {
      final now = DateTime(2026, 12, 11, 15, 30);
      final todayRecent = _makeReminder(
        id: 't1',
        sentAt: DateTime(2026, 12, 11, 15, 15),
      );
      final todayMorning = _makeReminder(
        id: 't2',
        sentAt: DateTime(2026, 12, 11, 0, 5),
      );
      final yesterdayItem = _makeReminder(
        id: 'y1',
        sentAt: DateTime(2026, 12, 10, 18, 40),
      );
      final earlierItem = _makeReminder(
        id: 'e1',
        sentAt: DateTime(2026, 12, 5, 9, 0),
      );

      final grouped = groupRemindersByDate(
        [todayRecent, todayMorning, yesterdayItem, earlierItem],
        now: now,
      );

      expect(grouped.keys.toList(), [
        ReminderDateGroup.today,
        ReminderDateGroup.yesterday,
        ReminderDateGroup.earlier,
      ]);
      expect(grouped[ReminderDateGroup.today]!.map((e) => e.id), ['t1', 't2']);
      expect(grouped[ReminderDateGroup.yesterday]!.map((e) => e.id), ['y1']);
      expect(grouped[ReminderDateGroup.earlier]!.map((e) => e.id), ['e1']);
    });

    test('formats relative and local timestamps matching Stitch 16', () {
      final now = DateTime(2026, 12, 11, 15, 30);
      expect(
        formatReminderTimestamp(DateTime(2026, 12, 11, 15, 29, 30), now: now),
        'Just now',
      );
      expect(
        formatReminderTimestamp(DateTime(2026, 12, 11, 15, 15), now: now),
        '15m ago',
      );
      expect(
        formatReminderTimestamp(DateTime(2026, 12, 11, 13, 30), now: now),
        '2h ago',
      );
      expect(
        formatReminderTimestamp(DateTime(2026, 12, 10, 18, 40), now: now),
        'Yesterday, 6:40 PM',
      );
      expect(
        formatReminderTimestamp(DateTime(2026, 3, 18, 9, 0), now: now),
        '18 Mar',
      );
      expect(
        formatReminderTimestamp(DateTime(2025, 3, 18, 9, 0), now: now),
        '18 Mar 2025',
      );
    });
  });

  group('DioRemindersRepository', () {
    test('getFeed sends limit/unreadOnly and markOpened calls PATCH /:id/open', () async {
      RequestOptions? lastOptions;
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost:5000'));
      dio.httpClientAdapter = _FakeHttpAdapter((options) async {
        lastOptions = options;
        if (options.path == '/reminders') {
          return ResponseBody.fromString(
            '{"reminders":[],"unreadCount":2}',
            200,
            headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
          );
        }
        return ResponseBody.fromString(
          '{"reminder":{"id":"rem-1","openedAt":"2026-12-11T12:00:00.000Z"}}',
          200,
          headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
        );
      });

      final repo = DioRemindersRepository(dio: dio);
      final feed = await repo.getFeed(limit: 20, unreadOnly: true);
      expect(feed.unreadCount, 2);
      expect(lastOptions?.queryParameters['limit'], 20);
      expect(lastOptions?.queryParameters['unreadOnly'], true);

      final openedAt = await repo.markOpened('rem-1');
      expect(lastOptions?.method, 'PATCH');
      expect(lastOptions?.path, '/reminders/rem-1/open');
      expect(openedAt, DateTime.utc(2026, 12, 11, 12, 0));
    });

    test('maps HTTP 404 and malformed HTML into typed ApiException', () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost:5000'));
      dio.httpClientAdapter = _FakeHttpAdapter((options) async {
        if (options.path.contains('missing')) {
          return ResponseBody.fromString(
            '{"error":"Reminder not found"}',
            404,
            headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
          );
        }
        return ResponseBody.fromString(
          '<html>502 Bad Gateway</html>',
          200,
          headers: {Headers.contentTypeHeader: ['text/html']},
        );
      });

      final repo = DioRemindersRepository(dio: dio);
      await expectLater(
        () => repo.markOpened('missing'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 404)
              .having((e) => e.message, 'message', 'Reminder not found'),
        ),
      );
      await expectLater(
        () => repo.getFeed(),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('RemindersFeedController (M3.3 Account Isolation & Deduplication)', () {
    Future<ProviderContainer> createAuthenticatedContainer({
      required _RemFakeAuthRepository authRepo,
      required _FakeRemindersRepository remRepo,
    }) async {
      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(_RemFakeTokenStorage()),
          authRepositoryProvider.overrideWithValue(authRepo),
          remindersRepositoryProvider.overrideWithValue(remRepo),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authControllerProvider.notifier).bootstrap();
      return container;
    }

    test('loads feed, preserves cached items on refresh failure, and deduplicates markOpened', () async {
      final authRepo = _RemFakeAuthRepository();
      final remRepo = _FakeRemindersRepository()
        ..nextFeed = RemindersFeedResponse(
          reminders: [_makeReminder(id: 'r-1'), _makeReminder(id: 'r-2')],
          unreadCount: 2,
        );

      final container = await createAuthenticatedContainer(
        authRepo: authRepo,
        remRepo: remRepo,
      );

      final initial = await container.read(remindersFeedProvider.future);
      expect(initial.reminders, hasLength(2));
      expect(container.read(unreadRemindersCountProvider), 2);

      // Refresh failure preserves existing cached notifications
      remRepo.feedError = const ApiException(message: 'No internet connection');
      final refreshErr =
          await container.read(remindersFeedProvider.notifier).refresh();
      expect(refreshErr, 'No internet connection');
      expect(container.read(remindersFeedProvider).value?.reminders, hasLength(2));
      remRepo.feedError = null;

      // Concurrent duplicate taps on same reminder ID send ONLY one PATCH
      final openCompleter = Completer<DateTime>();
      remRepo.openCompleter = openCompleter;
      final f1 = container.read(remindersFeedProvider.notifier).markOpened('r-1');
      final f2 = container.read(remindersFeedProvider.notifier).markOpened('r-1');

      openCompleter.complete(DateTime.utc(2026, 12, 11, 14, 0));
      await Future.wait([f1, f2]);

      expect(remRepo.markOpenedCalls, 1);
      expect(container.read(unreadRemindersCountProvider), 1);
      expect(
        container.read(remindersFeedProvider).value?.reminders.first.isUnread,
        isFalse,
      );

      // Already-read reminder is a no-op
      await container.read(remindersFeedProvider.notifier).markOpened('r-1');
      expect(remRepo.markOpenedCalls, 1);
    });

    test('logout clears state and late Account A response cannot overwrite Account B', () async {
      final authRepo = _RemFakeAuthRepository();
      final remRepo = _FakeRemindersRepository()
        ..nextFeed = RemindersFeedResponse(
          reminders: [_makeReminder(id: 'a-1', title: 'User A Reminder')],
          unreadCount: 1,
        );

      final container = await createAuthenticatedContainer(
        authRepo: authRepo,
        remRepo: remRepo,
      );

      await container.read(remindersFeedProvider.future);
      expect(container.read(unreadRemindersCountProvider), 1);

      // Start a slow refresh for User A
      final staleRefresh = Completer<RemindersFeedResponse>();
      remRepo.feedCompleter = staleRefresh;
      final staleFuture =
          container.read(remindersFeedProvider.notifier).refresh();

      // Logout clears notifications immediately
      await container.read(authControllerProvider.notifier).logout();
      final afterLogout = await container.read(remindersFeedProvider.future);
      expect(afterLogout.reminders, isEmpty);
      expect(container.read(unreadRemindersCountProvider), 0);

      // Log in as User B
      authRepo.activeUser = UserModel(
        id: 'user-b',
        email: 'b@college.edu',
        displayName: 'Priya',
        timezone: 'Asia/Kolkata',
        createdAt: DateTime.utc(2026, 12, 10),
      );
      remRepo.nextFeed = RemindersFeedResponse(
        reminders: [_makeReminder(id: 'b-1', title: 'User B Reminder')],
        unreadCount: 3,
      );
      await container
          .read(authControllerProvider.notifier)
          .login(email: 'b@college.edu', password: 'password123');
      final userBFeed = await container.read(remindersFeedProvider.future);
      expect(userBFeed.reminders.single.title, 'User B Reminder');
      expect(container.read(unreadRemindersCountProvider), 3);

      // User A's stale refresh resolves late -> MUST NOT overwrite User B
      staleRefresh.complete(
        RemindersFeedResponse(
          reminders: [_makeReminder(id: 'a-stale', title: 'Stale User A')],
          unreadCount: 99,
        ),
      );
      await staleFuture;

      expect(
        container.read(remindersFeedProvider).value?.reminders.single.title,
        'User B Reminder',
      );
      expect(container.read(unreadRemindersCountProvider), 3);
    });

    test(
      'M33-L-01: stale refresh resolving after markOpened preserves read state and does not leak across accounts',
      () async {
        final authRepo = _RemFakeAuthRepository();
        final remRepo = _FakeRemindersRepository()
          ..nextFeed = RemindersFeedResponse(
            reminders: [
              _makeReminder(id: 'shared-id', title: 'First Reminder'),
              _makeReminder(id: 'r-2', title: 'Second Reminder'),
            ],
            unreadCount: 2,
          );

        final container = await createAuthenticatedContainer(
          authRepo: authRepo,
          remRepo: remRepo,
        );

        await container.read(remindersFeedProvider.future);
        expect(container.read(unreadRemindersCountProvider), 2);

        // Start a refresh whose GET snapshot predates PATCH /open
        final staleRefreshCompleter = Completer<RemindersFeedResponse>();
        remRepo.feedCompleter = staleRefreshCompleter;
        final refreshFuture =
            container.read(remindersFeedProvider.notifier).refresh();

        // Complete markOpened('shared-id') BEFORE the stale GET resolves
        await container
            .read(remindersFeedProvider.notifier)
            .markOpened('shared-id');
        expect(container.read(unreadRemindersCountProvider), 1);
        expect(
          container
              .read(remindersFeedProvider)
              .value
              ?.reminders
              .firstWhere((r) => r.id == 'shared-id')
              .isUnread,
          isFalse,
        );

        // Release stale GET containing 'shared-id' still unread + a new item 'r-3'
        staleRefreshCompleter.complete(
          RemindersFeedResponse(
            reminders: [
              _makeReminder(id: 'r-3', title: 'New Server Reminder'),
              _makeReminder(id: 'shared-id', title: 'First Reminder'),
              _makeReminder(id: 'r-2', title: 'Second Reminder'),
            ],
            unreadCount: 3,
          ),
        );
        await refreshFuture;

        final reconciled = container.read(remindersFeedProvider).value!;
        expect(reconciled.reminders.map((r) => r.id).toList(), [
          'r-3',
          'shared-id',
          'r-2',
        ]);
        expect(
          reconciled.reminders
              .firstWhere((r) => r.id == 'shared-id')
              .isUnread,
          isFalse,
        );
        // 3 server unread minus 1 locally reconciled = 2 unread ('r-3' & 'r-2')
        expect(reconciled.unreadCount, 2);
        expect(container.read(unreadRemindersCountProvider), 2);

        // Switch to User B with the same reminder ID 'shared-id' (unread):
        // User A's local mutation bookkeeping must NOT leak into User B.
        await container.read(authControllerProvider.notifier).logout();
        authRepo.activeUser = UserModel(
          id: 'user-b',
          email: 'b@college.edu',
          displayName: 'Priya',
          timezone: 'Asia/Kolkata',
          createdAt: DateTime.utc(2026, 12, 10),
        );
        remRepo.nextFeed = RemindersFeedResponse(
          reminders: [_makeReminder(id: 'shared-id', title: 'User B Reminder')],
          unreadCount: 1,
        );
        await container
            .read(authControllerProvider.notifier)
            .login(email: 'b@college.edu', password: 'password123');

        final userBFeed = await container.read(remindersFeedProvider.future);
        expect(userBFeed.reminders.single.isUnread, isTrue);
        expect(userBFeed.unreadCount, 1);
      },
    );
  });
}
