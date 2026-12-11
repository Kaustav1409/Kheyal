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
import 'package:kheyal_mobile/features/deadlines/presentation/study_planner_screen.dart';
import 'package:kheyal_mobile/features/deadlines/presentation/widgets/deadline_edit_sheet.dart';
import 'package:kheyal_mobile/features/deadlines/providers/deadlines_providers.dart';

class _PlannerFakeTokenStorage implements TokenStorage {
  @override
  Future<void> deleteToken() async {}

  @override
  Future<bool> readOnboardingCompleted() async => true;

  @override
  Future<String?> readToken() async => 'tok-planner';

  @override
  Future<void> writeOnboardingCompleted(bool completed) async {}

  @override
  Future<void> writeToken(String value) async {}
}

class _PlannerFakeAuthRepository implements AuthRepository {
  @override
  Future<UserModel> getMe({bool skipUnauthorizedHandler = false}) async =>
      UserModel(
        id: 'u-planner',
        email: 'student@college.edu',
        timezone: 'Asia/Kolkata',
        createdAt: DateTime.utc(2026, 12, 9),
      );

  @override
  Future<AuthSessionResult> login({
    required String email,
    required String password,
  }) async =>
      throw UnimplementedError();

  @override
  Future<void> logout() async {}

  @override
  Future<AuthSessionResult> signup({
    required String email,
    required String password,
    String? displayName,
    String? timezone,
  }) async =>
      throw UnimplementedError();
}

class _PlannerFakeDeadlineRepository implements DeadlineRepository {
  List<DeadlineModel> activeItems = [];
  List<DeadlineModel> overdueItems = [];
  List<DeadlineModel> completedItems = [];
  ApiException? listError;

  int updateCalls = 0;
  int deleteCalls = 0;
  String? lastUpdatedId;
  String? lastUpdatedTitle;
  DateTime? lastUpdatedDueAt;
  bool? lastUpdatedHasDueTime;
  bool lastClearDueAt = false;
  bool lastClearSubject = false;
  bool lastClearEffortHours = false;
  String? lastDeletedId;

  @override
  Future<List<DeadlineModel>> list({
    String status = 'active',
    String? subject,
  }) async {
    if (listError != null) throw listError!;
    if (status == 'overdue') return List.of(overdueItems);
    if (status == 'completed') return List.of(completedItems);
    return List.of(activeItems);
  }

  @override
  Future<RankedNextResponse> getNext() async =>
      const RankedNextResponse(rankedDeadlines: [], overdueCount: 0);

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
    updateCalls++;
    lastUpdatedId = id;
    lastUpdatedTitle = title;
    lastUpdatedDueAt = dueAt;
    lastUpdatedHasDueTime = hasDueTime;
    lastClearDueAt = clearDueAt;
    lastClearSubject = clearSubject;
    lastClearEffortHours = clearEffortHours;

    return DeadlineModel(
      id: id,
      title: title ?? 'Updated',
      subject: clearSubject ? null : subject,
      dueAt: clearDueAt ? null : dueAt,
      hasDueTime: hasDueTime ?? true,
      effortHours: clearEffortHours ? null : effortHours,
      status: status ?? 'active',
      createdAt: DateTime.utc(2026, 12, 10),
      updatedAt: DateTime.utc(2026, 12, 11),
    );
  }

  @override
  Future<void> delete(String id) async {
    deleteCalls++;
    lastDeletedId = id;
    activeItems.removeWhere((d) => d.id == id);
    overdueItems.removeWhere((d) => d.id == id);
    completedItems.removeWhere((d) => d.id == id);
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
  Future<DeadlineModel> getById(String id) async => throw UnimplementedError();

  @override
  Future<ParsedDeadlinePreview> parse({
    required String text,
    String? timezone,
  }) async =>
      throw UnimplementedError();
}

DeadlineModel _makeDeadline({
  required String id,
  required String title,
  String? subject,
  DateTime? dueAt,
  bool hasDueTime = true,
  double? effortHours,
  String status = 'active',
  bool isOverdue = false,
}) {
  return DeadlineModel(
    id: id,
    title: title,
    subject: subject,
    dueAt: dueAt,
    hasDueTime: hasDueTime,
    effortHours: effortHours,
    status: status,
    createdAt: DateTime.utc(2026, 12, 10),
    updatedAt: DateTime.utc(2026, 12, 10),
    isOverdue: isOverdue,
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

Future<ProviderContainer> _pumpPlanner(
  WidgetTester tester,
  _PlannerFakeDeadlineRepository repo, {
  Future<void> Function(DeadlineModel)? onComplete,
  Future<void> Function(DeadlineModel)? onRestore,
  VoidCallback? onOpenCapture,
  EdgeInsets viewInsets = EdgeInsets.zero,
}) async {
  final container = ProviderContainer(
    overrides: [
      tokenStorageProvider.overrideWithValue(_PlannerFakeTokenStorage()),
      authRepositoryProvider.overrideWithValue(_PlannerFakeAuthRepository()),
      deadlineRepositoryProvider.overrideWithValue(repo),
    ],
  );
  addTearDown(container.dispose);
  await container.read(authControllerProvider.notifier).bootstrap();

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: KheyalTheme.light(useGoogleFonts: false),
        home: MediaQuery(
          data: MediaQueryData(viewInsets: viewInsets),
          child: Scaffold(
            body: StudyPlannerScreen(
              onOpenCapture: onOpenCapture ?? () {},
              onCompleteDeadline: onComplete ?? (_) async {},
              onRestoreDeadline: onRestore ?? (_) async {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  group('DeadlineEditDiff & Agenda Grouping (pure regression checks)', () {
    test('unchanged deadline produces hasChanges=false (no empty PATCH)', () {
      final original = _makeDeadline(
        id: 'd-1',
        title: 'DBMS Lab',
        subject: 'DBMS',
        dueAt: DateTime(2026, 12, 15, 17, 0).toUtc(),
        hasDueTime: true,
        effortHours: 2.0,
      );

      final diff = DeadlineEditDiff.compute(
        original: original,
        draftTitle: '  DBMS Lab  ',
        draftSubject: 'DBMS',
        draftDueAt: original.dueAt!.toLocal(),
        draftHasDueTime: true,
        draftEffortHours: 2.0,
      );

      expect(diff.hasChanges, isFalse);
    });

    test('clearing subject, dueAt, and effortHours sets explicit clear flags', () {
      final original = _makeDeadline(
        id: 'd-2',
        title: 'CN Notes',
        subject: 'CN',
        dueAt: DateTime(2026, 12, 15, 17, 0).toUtc(),
        hasDueTime: true,
        effortHours: 3.0,
      );

      final diff = DeadlineEditDiff.compute(
        original: original,
        draftTitle: 'CN Notes',
        draftSubject: null,
        draftDueAt: null,
        draftHasDueTime: false,
        draftEffortHours: null,
      );

      expect(diff.hasChanges, isTrue);
      expect(diff.title, isNull);
      expect(diff.clearSubject, isTrue);
      expect(diff.clearDueAt, isTrue);
      expect(diff.hasDueTime, isFalse);
      expect(diff.clearEffortHours, isTrue);
    });

    test('groupUpcomingByAgenda buckets Today, Tomorrow, This Week, Later, Undated and excludes overdue', () {
      final now = DateTime(2026, 12, 11, 10, 0);
      final grouped = StudyPlannerScreen.groupUpcomingByAgenda(
        [
          _makeDeadline(
            id: 'overdue',
            title: 'Overdue Task',
            dueAt: DateTime(2026, 12, 10, 18, 0),
            isOverdue: true,
          ),
          _makeDeadline(
            id: 'today',
            title: 'Today Task',
            dueAt: DateTime(2026, 12, 11, 20, 0),
          ),
          _makeDeadline(
            id: 'tomorrow',
            title: 'Tomorrow Task',
            dueAt: DateTime(2026, 12, 12, 14, 0),
          ),
          _makeDeadline(
            id: 'week',
            title: 'Week Task',
            dueAt: DateTime(2026, 12, 15, 14, 0),
          ),
          _makeDeadline(
            id: 'later',
            title: 'Later Task',
            dueAt: DateTime(2026, 12, 28, 14, 0),
          ),
          _makeDeadline(
            id: 'undated',
            title: 'Undated Task',
            dueAt: null,
            hasDueTime: false,
          ),
        ],
        now: now,
      );

      expect(
        grouped.keys.toList(),
        ['Today', 'Tomorrow', 'This Week', 'Later', 'Undated'],
      );
      expect(grouped['Today']!.single.id, 'today');
      expect(grouped['Tomorrow']!.single.id, 'tomorrow');
      expect(grouped['This Week']!.single.id, 'week');
      expect(grouped['Later']!.single.id, 'later');
      expect(grouped['Undated']!.single.id, 'undated');
    });
  });

  group('StudyPlannerScreen & DeadlineEditSheet (Stitch Screen 13)', () {
    testWidgets('renders Upcoming agenda buckets, subject filter chips, Overdue and Completed tabs', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final now = DateTime.now();
      final repo = _PlannerFakeDeadlineRepository()
        ..activeItems = [
          _makeDeadline(
            id: 'd-tomorrow',
            title: 'Complete Java Practice',
            subject: 'Java',
            dueAt: DateTime(now.year, now.month, now.day + 1, 17, 0).toUtc(),
            effortHours: 1.0,
          ),
          _makeDeadline(
            id: 'd-undated',
            title: 'Review DSA Concepts',
            subject: 'DSA',
            dueAt: null,
            hasDueTime: false,
            effortHours: 2.0,
          ),
        ]
        ..overdueItems = [
          _makeDeadline(
            id: 'd-overdue',
            title: 'Submit DBMS Assignment',
            subject: 'DBMS',
            dueAt: now.subtract(const Duration(hours: 6)).toUtc(),
            isOverdue: true,
          ),
        ]
        ..completedItems = [
          _makeDeadline(
            id: 'd-done',
            title: 'Prepare CN Notes',
            subject: 'CN',
            status: 'completed',
          ),
        ];

      await _pumpPlanner(tester, repo);

      expect(find.text('Study Planner'), findsOneWidget);
      expect(find.text('Tomorrow'), findsOneWidget);
      expect(find.text('Undated'), findsOneWidget);
      expect(find.text('Complete Java Practice'), findsOneWidget);
      expect(find.text('Review DSA Concepts'), findsOneWidget);

      // Subject filter chip narrows list to DSA only.
      await tester.tap(find.widgetWithText(ChoiceChip, 'DSA'));
      await tester.pumpAndSettle();
      expect(find.text('Review DSA Concepts'), findsOneWidget);
      expect(find.text('Complete Java Practice'), findsNothing);

      // Switch to Overdue tab.
      await tester.tap(find.byKey(const ValueKey('planner_tab_overdue')));
      await tester.pumpAndSettle();
      expect(find.text('Submit DBMS Assignment'), findsOneWidget);

      // Switch to Completed tab.
      await tester.tap(find.byKey(const ValueKey('planner_tab_completed')));
      await tester.pumpAndSettle();
      expect(find.text('Prepare CN Notes'), findsOneWidget);
    });

    testWidgets('DeadlineEditSheet skips PATCH when unchanged, and preserves 23:59 EOD when toggled', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final dueLocal = DateTime(2026, 12, 18, 17, 0);
      final repo = _PlannerFakeDeadlineRepository()
        ..activeItems = [
          _makeDeadline(
            id: 'd-edit',
            title: 'OS Lab Report',
            subject: 'OS',
            dueAt: dueLocal.toUtc(),
            hasDueTime: true,
            effortHours: 2.0,
          ),
        ];

      await _pumpPlanner(tester, repo);

      // 1. Open sheet and tap Save without changes -> zero PATCH calls.
      await tester.tap(find.byKey(const ValueKey('planner_tile_d-edit')));
      await tester.pumpAndSettle();
      expect(find.text('Edit deadline'), findsOneWidget);

      final saveBtn = find.byKey(const ValueKey('edit_save_button'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();
      expect(repo.updateCalls, 0);
      expect(find.text('Edit deadline'), findsNothing);

      // 2. Re-open, edit title & toggle End of day (11:59 PM) -> PATCH sent with 23:59 local + hasDueTime=false.
      await tester.tap(find.byKey(const ValueKey('planner_tile_d-edit')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('edit_title_field')),
        'OS Final Lab Report',
      );
      final eodToggle = find.byKey(const ValueKey('edit_end_of_day_toggle'));
      await tester.ensureVisible(eodToggle);
      await tester.tap(eodToggle);
      await tester.pumpAndSettle();

      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(repo.updateCalls, 1);
      expect(repo.lastUpdatedId, 'd-edit');
      expect(repo.lastUpdatedTitle, 'OS Final Lab Report');
      expect(repo.lastUpdatedHasDueTime, isFalse);
      expect(repo.lastUpdatedDueAt?.toLocal().hour, 23);
      expect(repo.lastUpdatedDueAt?.toLocal().minute, 59);
      // PD-M24-01: SnackBar shows the newly saved title, not the pre-edit title.
      expect(find.text('Updated "OS Final Lab Report"'), findsOneWidget);
      expect(find.text('Updated "OS Lab Report"'), findsNothing);
    });

    testWidgets('Delete requires explicit AlertDialog confirmation before calling DELETE', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final repo = _PlannerFakeDeadlineRepository()
        ..activeItems = [
          _makeDeadline(
            id: 'd-del',
            title: 'Temp Draft Task',
            subject: 'DBMS',
          ),
        ];

      await _pumpPlanner(tester, repo);

      await tester.tap(find.byKey(const ValueKey('planner_tile_d-del')));
      await tester.pumpAndSettle();

      final deleteBtn = find.byKey(const ValueKey('edit_delete_button'));
      await tester.ensureVisible(deleteBtn);
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      expect(find.text('Delete deadline?'), findsOneWidget);

      // Cancel does not delete.
      await tester.tap(find.byKey(const ValueKey('delete_cancel_button')));
      await tester.pumpAndSettle();
      expect(repo.deleteCalls, 0);

      // Confirm deletes.
      await tester.ensureVisible(deleteBtn);
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('delete_confirm_button')));
      await tester.pumpAndSettle();

      expect(repo.deleteCalls, 1);
      expect(repo.lastDeletedId, 'd-del');
    });

    testWidgets('shows retryable error state and zero overflow at 320x568 with 48x48 touch targets', (tester) async {
      _setViewport(tester, const Size(320, 568));
      final repo = _PlannerFakeDeadlineRepository()
        ..listError = const ApiException(
          message: 'Unable to reach server.',
          isNetworkError: true,
        );

      await _pumpPlanner(
        tester,
        repo,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Unable to reach server.'), findsOneWidget);

      final addSize =
          tester.getSize(find.byKey(const ValueKey('planner_add_task_button')));
      expect(addSize.width, greaterThanOrEqualTo(48));
      expect(addSize.height, greaterThanOrEqualTo(48));

      // Recover and verify populated 320px render + edit sheet at 320x568.
      repo.listError = null;
      repo.activeItems = [
        _makeDeadline(
          id: 'd-small',
          title: 'Very Long Computer Networks Assignment Title For 320px Check',
          subject: 'CN',
          dueAt: DateTime.now().add(const Duration(days: 2)).toUtc(),
          effortHours: 2.0,
        ),
      ];
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final toggleSize =
          tester.getSize(find.byKey(const ValueKey('planner_toggle_d-small')));
      expect(toggleSize.width, greaterThanOrEqualTo(48));
      expect(toggleSize.height, greaterThanOrEqualTo(48));

      // Open edit sheet on 320x568 -> zero overflow.
      await tester.tap(find.byKey(const ValueKey('planner_tile_d-small')));
      await tester.pumpAndSettle();
      expect(find.text('Edit deadline'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
