import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kheyal_mobile/app.dart';
import 'package:kheyal_mobile/core/network/api_exception.dart';
import 'package:kheyal_mobile/core/router/app_router.dart';
import 'package:kheyal_mobile/core/storage/secure_token_storage.dart';
import 'package:kheyal_mobile/features/auth/data/auth_repository.dart';
import 'package:kheyal_mobile/features/auth/data/user_model.dart';
import 'package:kheyal_mobile/features/auth/providers/auth_controller.dart';
import 'package:kheyal_mobile/features/dashboard/presentation/home_shell_screen.dart';
import 'package:kheyal_mobile/features/dashboard/presentation/widgets/daily_progress_header.dart';
import 'package:kheyal_mobile/features/dashboard/presentation/widgets/deadline_list_tile.dart';
import 'package:kheyal_mobile/features/dashboard/presentation/widgets/hero_task_card.dart';
import 'package:kheyal_mobile/features/dashboard/presentation/widgets/overdue_alert_banner.dart';
import 'package:kheyal_mobile/features/deadlines/data/deadline_model.dart';
import 'package:kheyal_mobile/features/deadlines/data/deadline_repository.dart';
import 'package:kheyal_mobile/features/deadlines/providers/deadlines_providers.dart';
import 'package:kheyal_mobile/features/notifications/data/reminder_feed_model.dart';
import 'package:kheyal_mobile/features/notifications/data/reminders_repository.dart';
import 'package:kheyal_mobile/features/notifications/providers/reminders_providers.dart';

class _DashFakeTokenStorage implements TokenStorage {
  String? token = 'valid_token';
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

class _DashFakeAuthRepository implements AuthRepository {
  final _user = UserModel(
    id: 'u-dash-1',
    email: 'student@college.edu',
    timezone: 'Asia/Kolkata',
    createdAt: DateTime.utc(2026, 12, 9),
  );

  @override
  Future<UserModel> getMe({bool skipUnauthorizedHandler = false}) async => _user;

  @override
  Future<AuthSessionResult> login({
    required String email,
    required String password,
  }) async =>
      throw UnimplementedError();

  @override
  Future<AuthSessionResult> signup({
    required String email,
    required String password,
    String? displayName,
    String? timezone,
  }) async =>
      throw UnimplementedError();

  @override
  Future<void> logout() async {}
}

class _DashFakeDeadlineRepository implements DeadlineRepository {
  List<RankedDeadlineModel> activeRanked = [];
  List<DeadlineModel> completed = [];
  Completer<RankedNextResponse>? nextCompleter;
  Completer<void>? updateCompleter;
  ApiException? nextError;
  ApiException? completedListError;
  ApiException? updateError;
  final List<String> updatedStatuses = [];

  @override
  Future<RankedNextResponse> getNext() async {
    if (nextCompleter != null) return nextCompleter!.future;
    if (nextError != null) throw nextError!;
    return RankedNextResponse(
      rankedDeadlines: List.of(activeRanked),
      overdueCount: activeRanked.where((e) => e.isOverdue).length,
    );
  }

  @override
  Future<List<DeadlineModel>> list({
    String status = 'active',
    String? subject,
  }) async {
    if (status == 'completed') {
      if (completedListError != null) throw completedListError!;
      return List.of(completed);
    }
    return activeRanked.map((e) => e.deadline).toList();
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
    if (status != null) updatedStatuses.add(status);
    if (updateCompleter != null) await updateCompleter!.future;
    if (updateError != null) throw updateError!;

    if (status == 'completed') {
      final idx = activeRanked.indexWhere((e) => e.deadline.id == id);
      if (idx != -1) {
        final removed = activeRanked.removeAt(idx);
        completed.add(removed.deadline.copyWith(status: 'completed'));
        return removed.deadline.copyWith(status: 'completed');
      }
    } else if (status == 'active') {
      final idx = completed.indexWhere((e) => e.id == id);
      if (idx != -1) {
        final restored = completed.removeAt(idx).copyWith(status: 'active');
        activeRanked.insert(
          0,
          RankedDeadlineModel(
            deadline: restored,
            isOverdue: false,
            slackHours: 4.0,
            suggestedStartBy: DateTime.utc(2026, 12, 12, 10, 0),
            isStartByApproximate: false,
            reason: 'Least spare time (4h slack)',
            hasEffort: restored.hasEffort,
            urgencyRank: 1,
          ),
        );
        return restored;
      }
    }

    return DeadlineModel(
      id: id,
      title: title ?? 'Task',
      status: status ?? 'active',
      hasDueTime: true,
      createdAt: DateTime.utc(2026, 12, 9),
      updatedAt: DateTime.utc(2026, 12, 9),
    );
  }

  @override
  Future<CreateDeadlineResult> create({
    required String title,
    String? subject,
    DateTime? dueAt,
    bool hasDueTime = true,
    double? effortHours,
  }) async =>
      throw UnimplementedError();

  @override
  Future<void> delete(String id) async {}

  @override
  Future<DeadlineModel> getById(String id) async => throw UnimplementedError();

  @override
  Future<ParsedDeadlinePreview> parse({
    required String text,
    String? timezone,
  }) async =>
      throw UnimplementedError();
}

RankedDeadlineModel _makeRanked({
  required String id,
  required String title,
  required int rank,
  String? subject,
  DateTime? dueAt,
  bool hasDueTime = true,
  double? effortHours,
  bool isOverdue = false,
  double? slackHours,
  DateTime? suggestedStartBy,
  String reason = 'Least spare time (4h slack)',
}) {
  return RankedDeadlineModel(
    deadline: DeadlineModel(
      id: id,
      title: title,
      subject: subject,
      dueAt: dueAt,
      hasDueTime: hasDueTime,
      effortHours: effortHours,
      status: 'active',
      createdAt: DateTime.utc(2026, 12, 9),
      updatedAt: DateTime.utc(2026, 12, 9),
      isOverdue: isOverdue,
    ),
    isOverdue: isOverdue,
    slackHours: slackHours,
    suggestedStartBy: suggestedStartBy,
    isStartByApproximate: !hasDueTime,
    reason: reason,
    hasEffort: effortHours != null,
    urgencyRank: rank,
  );
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

class _DashFakeRemindersRepository implements RemindersRepository {
  _DashFakeRemindersRepository({this.unreadCount = 0});

  final int unreadCount;

  @override
  Future<RemindersFeedResponse> getFeed({
    int limit = 50,
    bool unreadOnly = false,
  }) async =>
      RemindersFeedResponse(
        reminders: const [],
        unreadCount: unreadCount,
      );

  @override
  Future<DateTime> markOpened(String reminderId) async =>
      DateTime.utc(2026, 12, 11, 12, 0);
}

Future<void> _pumpDashboard(
  WidgetTester tester,
  _DashFakeDeadlineRepository deadlineRepo, {
  int unreadNotifications = 0,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        splashMinDurationProvider.overrideWithValue(Duration.zero),
        tokenStorageProvider.overrideWithValue(_DashFakeTokenStorage()),
        authRepositoryProvider.overrideWithValue(_DashFakeAuthRepository()),
        deadlineRepositoryProvider.overrideWithValue(deadlineRepo),
        remindersRepositoryProvider.overrideWithValue(
          _DashFakeRemindersRepository(unreadCount: unreadNotifications),
        ),
      ],
      child: const KheyalApp(useGoogleFonts: false),
    ),
  );
}

void main() {
  group('M2.2: Home Dashboard (Screen 06)', () {
    testWidgets('shows loading state while fetching, then populates Hero, Overdue, Progress, and Up Next', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final repo = _DashFakeDeadlineRepository();
      final completer = Completer<RankedNextResponse>();
      repo.nextCompleter = completer;
      repo.completed = [
        DeadlineModel(
          id: 'done-1',
          title: 'Completed Quiz',
          status: 'completed',
          hasDueTime: true,
          createdAt: DateTime.utc(2026, 12, 9),
          updatedAt: DateTime.utc(2026, 12, 9),
        ),
      ];

      await _pumpDashboard(tester, repo);
      await tester.pump();
      await tester.pump();

      expect(find.byType(HomeShellScreen), findsOneWidget);
      expect(find.text('Loading your deadlines...'), findsOneWidget);

      final items = [
        _makeRanked(
          id: 'd-1',
          title: 'Overdue OS Lab',
          subject: 'OS',
          rank: 1,
          dueAt: DateTime.now().subtract(const Duration(hours: 3)).toUtc(),
          effortHours: 2.0,
          isOverdue: true,
          slackHours: -5.0,
          suggestedStartBy:
              DateTime.now().subtract(const Duration(hours: 7)).toUtc(),
          reason: 'Overdue by 3h — needs immediate attention',
        ),
        _makeRanked(
          id: 'd-2',
          title: 'DBMS Normalization Sheet',
          subject: 'DBMS',
          rank: 2,
          dueAt: DateTime.now().add(const Duration(days: 2)).toUtc(),
          effortHours: 3.0,
          slackHours: 45.0,
          reason: 'Least spare time (45h slack)',
        ),
        _makeRanked(
          id: 'd-3',
          title: 'Read Faculty Notes',
          rank: 3,
          dueAt: null,
          hasDueTime: false,
          slackHours: null,
          reason: 'Undated task',
        ),
      ];

      repo.activeRanked = items;
      completer.complete(
        RankedNextResponse(rankedDeadlines: items, overdueCount: 1),
      );
      await tester.pumpAndSettle();

      // Task Progress: 1 completed, 3 remaining -> 25%
      expect(find.byType(DailyProgressHeader), findsOneWidget);
      expect(find.text('Task Progress'), findsOneWidget);
      expect(find.text('25%'), findsOneWidget);
      expect(find.text('1 of 4 completed · 3 remaining'), findsOneWidget);

      // Overdue Banner
      expect(find.byType(OverdueAlertBanner), findsOneWidget);
      expect(find.text('1 overdue deadline needs attention'), findsOneWidget);

      // Hero Task Card (#1)
      expect(find.byType(HeroTaskCard), findsOneWidget);
      expect(find.text('Overdue OS Lab'), findsOneWidget);
      expect(
        find.text('Overdue by 3h — needs immediate attention'),
        findsOneWidget,
      );

      // Upcoming Tasks (#2 and undated #3)
      expect(find.text('Upcoming Tasks'), findsOneWidget);
      expect(find.byKey(const ValueKey('home_view_all_button')), findsOneWidget);
      expect(find.byType(DeadlineListTile), findsNWidgets(2));
      expect(find.text('DBMS Normalization Sheet'), findsOneWidget);
      expect(find.text('Read Faculty Notes'), findsOneWidget);
      expect(find.textContaining('No due date · Undated'), findsOneWidget);

      // Tapping Overdue Banner navigates to Planner tab
      await tester.tap(find.byType(OverdueAlertBanner));
      await tester.pumpAndSettle();
      expect(find.text('Study Planner'), findsOneWidget);
    });

    testWidgets('renders empty state (0 tasks) and all-completed state (100%) cleanly', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final repo = _DashFakeDeadlineRepository();

      await _pumpDashboard(tester, repo);
      await tester.pumpAndSettle();

      expect(find.text('No active deadlines yet'), findsOneWidget);
      expect(find.text('0 of 0 tasks completed'), findsOneWidget);
      expect(find.byType(OverdueAlertBanner), findsNothing);

      // Now test all-completed state.
      final doneRepo = _DashFakeDeadlineRepository()
        ..completed = [
          DeadlineModel(
            id: 'c-1',
            title: 'Done 1',
            status: 'completed',
            hasDueTime: true,
            createdAt: DateTime.utc(2026, 12, 9),
            updatedAt: DateTime.utc(2026, 12, 9),
          ),
          DeadlineModel(
            id: 'c-2',
            title: 'Done 2',
            status: 'completed',
            hasDueTime: true,
            createdAt: DateTime.utc(2026, 12, 9),
            updatedAt: DateTime.utc(2026, 12, 9),
          ),
        ];

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            tokenStorageProvider.overrideWithValue(_DashFakeTokenStorage()),
            authRepositoryProvider.overrideWithValue(_DashFakeAuthRepository()),
            deadlineRepositoryProvider.overrideWithValue(doneRepo),
          ],
          child: const KheyalApp(useGoogleFonts: false),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('100%'), findsOneWidget);
      expect(find.text('2 of 2 tasks completed'), findsOneWidget);
      expect(find.text('All caught up!'), findsWidgets);
    });

    testWidgets('shows retryable error state on API failure and recovers on Retry tap', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final repo = _DashFakeDeadlineRepository()
        ..nextError = const ApiException(
          message: 'No internet connection.',
          isNetworkError: true,
        );

      await _pumpDashboard(tester, repo);
      await tester.pumpAndSettle();

      expect(find.text('No internet connection.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      // Recover and tap Retry.
      repo.nextError = null;
      repo.activeRanked = [
        _makeRanked(
          id: 'd-rec',
          title: 'Recovered Task',
          rank: 1,
          dueAt: DateTime.now().add(const Duration(hours: 12)).toUtc(),
          effortHours: 2.0,
          slackHours: 10.0,
        ),
      ];
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Recovered Task'), findsOneWidget);
    });

    testWidgets('completing a task updates dashboard, shows 5s Undo SnackBar, and Undo restores it', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final repo = _DashFakeDeadlineRepository()
        ..activeRanked = [
          _makeRanked(
            id: 'd-undo',
            title: 'DBMS Project Milestone',
            subject: 'DBMS',
            rank: 1,
            dueAt: DateTime.now().add(const Duration(hours: 10)).toUtc(),
            effortHours: 2.0,
            slackHours: 8.0,
          ),
        ];

      await _pumpDashboard(tester, repo);
      await tester.pumpAndSettle();

      expect(find.text('DBMS Project Milestone'), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, -180));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark Complete'));
      await tester.pumpAndSettle();

      // Task removed from active dashboard and Undo SnackBar shown.
      expect(find.byType(HeroTaskCard), findsNothing);
      expect(find.text('Completed "DBMS Project Milestone"'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);

      // Tap Undo -> restores task.
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(repo.updatedStatuses, ['completed', 'active']);
      expect(find.byType(HeroTaskCard), findsOneWidget);
      expect(find.text('DBMS Project Milestone'), findsOneWidget);
    });

    testWidgets('rolls back optimistic completion and shows error SnackBar on API failure', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final repo = _DashFakeDeadlineRepository()
        ..activeRanked = [
          _makeRanked(
            id: 'd-fail',
            title: 'Compiler Quiz',
            rank: 1,
            dueAt: DateTime.now().add(const Duration(hours: 8)).toUtc(),
            effortHours: 1.0,
            slackHours: 7.0,
          ),
        ]
        ..updateError = const ApiException(
          message: 'Server temporarily unavailable.',
          statusCode: 503,
        );

      await _pumpDashboard(tester, repo);
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, -180));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark Complete'));
      await tester.pumpAndSettle();

      // Rolled back cleanly and error shown.
      expect(find.text('Compiler Quiz'), findsOneWidget);
      expect(find.text('Server temporarily unavailable.'), findsOneWidget);
    });

    testWidgets('renders populated dashboard without overflow at 320x568', (tester) async {
      _setViewport(tester, const Size(320, 568));
      final repo = _DashFakeDeadlineRepository()
        ..activeRanked = [
          _makeRanked(
            id: 'd-narrow-1',
            title: 'Very Long Operating Systems Lab Submission Title For Narrow Screen',
            subject: 'OPERATING SYSTEMS',
            rank: 1,
            dueAt: DateTime.now().subtract(const Duration(hours: 2)).toUtc(),
            effortHours: 3.5,
            isOverdue: true,
            slackHours: -5.5,
            suggestedStartBy:
                DateTime.now().subtract(const Duration(hours: 7)).toUtc(),
            reason: 'Overdue by 2h — needs immediate attention',
          ),
          _makeRanked(
            id: 'd-narrow-2',
            title: 'Undated Long Research Seminar Reading List Item',
            subject: 'AI',
            rank: 2,
            dueAt: null,
            hasDueTime: false,
            slackHours: null,
            reason: 'Undated task',
          ),
        ];

      await _pumpDashboard(tester, repo);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(HeroTaskCard), findsOneWidget);
      expect(find.byType(OverdueAlertBanner), findsOneWidget);
      expect(find.byType(DeadlineListTile), findsOneWidget);

      // L-01: Completion button touch target must be >= 48x48 logical pixels.
      final tileButtonSize = tester.getSize(
        find.descendant(
          of: find.byType(DeadlineListTile),
          matching: find.byType(IconButton),
        ),
      );
      expect(tileButtonSize.width, greaterThanOrEqualTo(48.0));
      expect(tileButtonSize.height, greaterThanOrEqualTo(48.0));
    });

    testWidgets('M-01: Task Progress keeps total constant during optimistic completion and shows retryable error on completed-list failure', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final updateCompleter = Completer<void>();
      final repo = _DashFakeDeadlineRepository()
        ..completed = [
          DeadlineModel(
            id: 'done-1',
            title: 'Done Task',
            status: 'completed',
            hasDueTime: true,
            createdAt: DateTime.utc(2026, 12, 9),
            updatedAt: DateTime.utc(2026, 12, 9),
          ),
        ]
        ..activeRanked = [
          _makeRanked(
            id: 'act-1',
            title: 'Task One',
            rank: 1,
            dueAt: DateTime.now().add(const Duration(hours: 6)).toUtc(),
            effortHours: 2.0,
            slackHours: 4.0,
          ),
          _makeRanked(
            id: 'act-2',
            title: 'Task Two',
            rank: 2,
            dueAt: DateTime.now().add(const Duration(hours: 20)).toUtc(),
            effortHours: 2.0,
            slackHours: 18.0,
          ),
        ]
        ..updateCompleter = updateCompleter;

      await _pumpDashboard(tester, repo);
      await tester.pumpAndSettle();

      // Initially: 1 completed, 2 remaining -> 1 of 3 (33%).
      expect(find.text('1 of 3 completed · 2 remaining'), findsOneWidget);

      // Start optimistic completion (PATCH still in flight).
      await tester.drag(find.byType(ListView), const Offset(0, -180));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark Complete'));
      await tester.pump();

      // Total must remain 3 (2 of 3 completed · 1 remaining, 67%), never dipping to 1 of 2!
      expect(find.text('2 of 3 completed · 1 remaining'), findsOneWidget);
      expect(find.text('67%'), findsOneWidget);

      updateCompleter.complete();
      await tester.pumpAndSettle();
      expect(find.text('2 of 3 completed · 1 remaining'), findsOneWidget);

      // Completed-list failure must display retryable error rather than silently showing 0%.
      final errRepo = _DashFakeDeadlineRepository()
        ..activeRanked = [
          _makeRanked(
            id: 'act-err',
            title: 'Active Task',
            rank: 1,
            dueAt: DateTime.now().add(const Duration(hours: 10)).toUtc(),
            effortHours: 2.0,
            slackHours: 8.0,
          ),
        ]
        ..completedListError = const ApiException(
          message: 'Failed to load completed tasks',
          statusCode: 500,
        );

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            tokenStorageProvider.overrideWithValue(_DashFakeTokenStorage()),
            authRepositoryProvider.overrideWithValue(_DashFakeAuthRepository()),
            deadlineRepositoryProvider.overrideWithValue(errRepo),
          ],
          child: const KheyalApp(useGoogleFonts: false),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unable to load completed tasks.'), findsOneWidget);
      expect(find.text('0%'), findsNothing);

      // Retry recovers completed count cleanly.
      errRepo.completedListError = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('0 of 1 completed · 1 remaining'), findsOneWidget);
    });

    testWidgets('PD-L-01: HeroTaskCard shows accurate start-by copy for undated task with effort', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final repo = _DashFakeDeadlineRepository()
        ..activeRanked = [
          _makeRanked(
            id: 'd-undated-effort',
            title: 'Review DSA Concepts',
            subject: 'DSA',
            rank: 1,
            dueAt: null,
            hasDueTime: false,
            effortHours: 2.0,
            slackHours: null,
            suggestedStartBy: null,
            reason: 'Undated task',
          ),
        ];

      await _pumpDashboard(tester, repo);
      await tester.pumpAndSettle();

      expect(find.text('Review DSA Concepts'), findsOneWidget);
      expect(
        find.text('Suggested start-by: Add due date to suggest start time'),
        findsOneWidget,
      );
      expect(find.text('Estimated effort: 2h'), findsOneWidget);
    });

    testWidgets('shows Add task FAB on Home tab and hides it on Planner and Settings tabs', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final repo = _DashFakeDeadlineRepository();

      await _pumpDashboard(tester, repo);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('home_add_task_fab')), findsOneWidget);
      expect(find.byKey(const ValueKey('empty_add_task_button')), findsOneWidget);

      await tester.tap(find.text('Planner'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('home_add_task_fab')), findsNothing);

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('home_add_task_fab')), findsNothing);

      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('home_add_task_fab')), findsOneWidget);
    });

    testWidgets('M2.4: tapping Overdue banner opens Planner with Overdue tab selected', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final repo = _DashFakeDeadlineRepository()
        ..activeRanked = [
          _makeRanked(
            id: 'd-ov-1',
            title: 'Submit DBMS Assignment',
            subject: 'DBMS',
            rank: 1,
            isOverdue: true,
            dueAt: DateTime.now().subtract(const Duration(hours: 4)).toUtc(),
          ),
        ];

      await _pumpDashboard(tester, repo);
      await tester.pumpAndSettle();

      final banner = find.textContaining('overdue');
      expect(banner, findsWidgets);
      await tester.tap(banner.first);
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeShellScreen)),
      );
      expect(container.read(plannerTabProvider), PlannerTab.overdue);
      expect(find.text('Study Planner'), findsOneWidget);
    });

    testWidgets('Stitch 06: tapping View All opens Planner with Upcoming tab selected', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final repo = _DashFakeDeadlineRepository()
        ..activeRanked = [
          _makeRanked(
            id: 'd-1',
            title: 'Hero Deadline',
            subject: 'DBMS',
            rank: 1,
            dueAt: DateTime.now().add(const Duration(hours: 10)).toUtc(),
          ),
          _makeRanked(
            id: 'd-2',
            title: 'Second Deadline',
            subject: 'CN',
            rank: 2,
            dueAt: DateTime.now().add(const Duration(days: 2)).toUtc(),
          ),
        ];

      await _pumpDashboard(tester, repo);
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeShellScreen)),
      );
      container.read(plannerTabProvider.notifier).select(PlannerTab.overdue);

      final viewAll = find.byKey(const ValueKey('home_view_all_button'));
      await tester.ensureVisible(viewAll);
      await tester.tap(viewAll);
      await tester.pumpAndSettle();

      expect(container.read(plannerTabProvider), PlannerTab.upcoming);
      expect(find.text('Study Planner'), findsOneWidget);
    });

    testWidgets(
      'M3.3: Home top bar shows unread notifications badge and navigates to Notification Centre',
      (tester) async {
        _setViewport(tester, const Size(320, 568));
        final repo = _DashFakeDeadlineRepository();

        await _pumpDashboard(tester, repo, unreadNotifications: 3);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const ValueKey('home_notifications_button')),
          findsOneWidget,
        );
        expect(find.text('3'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('home_notifications_button')));
        await tester.pumpAndSettle();

        expect(find.text('Notification Centre'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
