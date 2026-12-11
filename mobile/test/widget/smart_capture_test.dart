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
import 'package:kheyal_mobile/features/deadlines/presentation/smart_capture_screen.dart';
import 'package:kheyal_mobile/features/deadlines/presentation/widgets/parse_preview_card.dart';
import 'package:kheyal_mobile/features/deadlines/providers/deadlines_providers.dart';

class _CaptureFakeTokenStorage implements TokenStorage {
  @override
  Future<void> deleteToken() async {}

  @override
  Future<bool> readOnboardingCompleted() async => true;

  @override
  Future<String?> readToken() async => 'tok-capture';

  @override
  Future<void> writeOnboardingCompleted(bool completed) async {}

  @override
  Future<void> writeToken(String value) async {}
}

class _CaptureFakeAuthRepository implements AuthRepository {
  @override
  Future<UserModel> getMe({bool skipUnauthorizedHandler = false}) async =>
      UserModel(
        id: 'u-capture',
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

class _CaptureFakeDeadlineRepository implements DeadlineRepository {
  ParsedDeadlinePreview nextPreview = ParsedDeadlinePreview(
    title: 'DBMS assignment',
    subject: 'DBMS',
    dueAt: DateTime(2026, 12, 12, 17, 0).toUtc(),
    hasDueTime: true,
    effortHours: 2.0,
    warnings: const [],
  );

  ApiException? parseError;
  ApiException? createError;
  int parseCalls = 0;
  int createCalls = 0;
  String? lastParseText;
  String? lastParseTimezone;

  String? lastCreatedTitle;
  String? lastCreatedSubject;
  DateTime? lastCreatedDueAt;
  bool? lastCreatedHasDueTime;
  double? lastCreatedEffortHours;
  int remindersScheduledToReturn = 2;

  @override
  Future<ParsedDeadlinePreview> parse({
    required String text,
    String? timezone,
  }) async {
    parseCalls++;
    lastParseText = text;
    lastParseTimezone = timezone;
    if (parseError != null) throw parseError!;
    return nextPreview;
  }

  @override
  Future<CreateDeadlineResult> create({
    required String title,
    String? subject,
    DateTime? dueAt,
    bool hasDueTime = true,
    double? effortHours,
  }) async {
    createCalls++;
    lastCreatedTitle = title;
    lastCreatedSubject = subject;
    lastCreatedDueAt = dueAt;
    lastCreatedHasDueTime = hasDueTime;
    lastCreatedEffortHours = effortHours;
    if (createError != null) throw createError!;
    return CreateDeadlineResult(
      deadline: DeadlineModel(
        id: 'd-created-$createCalls',
        title: title,
        subject: subject,
        dueAt: dueAt,
        hasDueTime: hasDueTime,
        effortHours: effortHours,
        status: 'active',
        createdAt: DateTime.utc(2026, 12, 11),
        updatedAt: DateTime.utc(2026, 12, 11),
      ),
      remindersScheduled: remindersScheduledToReturn,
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
  Future<void> delete(String id) async {}

  @override
  Future<DeadlineModel> getById(String id) async => throw UnimplementedError();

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
  }) async =>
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

Future<ProviderContainer> _pumpCaptureScreen(
  WidgetTester tester,
  _CaptureFakeDeadlineRepository repo, {
  EdgeInsets viewInsets = EdgeInsets.zero,
}) async {
  final container = ProviderContainer(
    overrides: [
      tokenStorageProvider.overrideWithValue(_CaptureFakeTokenStorage()),
      authRepositoryProvider.overrideWithValue(_CaptureFakeAuthRepository()),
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
          child: const SmartCaptureScreen(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  group('ParsePreviewCard date/time regression checks', () {
    test('resolvePickedDate on undated task sets local 23:59 with hasDueTime=false', () {
      final resolved = ParsePreviewCard.resolvePickedDate(
        pickedDate: DateTime(2026, 10, 25),
        currentDueAt: null,
        currentHasDueTime: false,
      );

      expect(resolved.hasDueTime, isFalse);
      expect(resolved.dueAt.year, 2026);
      expect(resolved.dueAt.month, 10);
      expect(resolved.dueAt.day, 25);
      expect(resolved.dueAt.hour, 23);
      expect(resolved.dueAt.minute, 59);
      expect(resolved.dueAt.isUtc, isFalse);
    });

    test('resolvePickedDate on timed task preserves local hour and minute', () {
      final existing = DateTime(2026, 10, 20, 17, 30);
      final resolved = ParsePreviewCard.resolvePickedDate(
        pickedDate: DateTime(2026, 10, 28),
        currentDueAt: existing,
        currentHasDueTime: true,
      );

      expect(resolved.hasDueTime, isTrue);
      expect(resolved.dueAt, DateTime(2026, 10, 28, 17, 30));
    });

    test('resolvePickedDate on date-only task keeps 23:59 and hasDueTime=false', () {
      final existingEod = DateTime(2026, 10, 20, 23, 59);
      final resolved = ParsePreviewCard.resolvePickedDate(
        pickedDate: DateTime(2026, 11, 2),
        currentDueAt: existingEod,
        currentHasDueTime: false,
      );

      expect(resolved.hasDueTime, isFalse);
      expect(resolved.dueAt, DateTime(2026, 11, 2, 23, 59));
    });

    test('resolvePickedTime on date-only task upgrades to explicit time', () {
      final existingEod = DateTime(2026, 10, 25, 23, 59);
      final resolved = ParsePreviewCard.resolvePickedTime(
        pickedTime: const TimeOfDay(hour: 9, minute: 30),
        currentDueAt: existingEod,
      );

      expect(resolved.hasDueTime, isTrue);
      expect(resolved.dueAt, DateTime(2026, 10, 25, 9, 30));
    });

    test('resolvePickedTime on undated task uses current date with picked time', () {
      final resolved = ParsePreviewCard.resolvePickedTime(
        pickedTime: const TimeOfDay(hour: 14, minute: 15),
        currentDueAt: null,
        now: DateTime(2026, 12, 11, 8, 0),
      );

      expect(resolved.hasDueTime, isTrue);
      expect(resolved.dueAt, DateTime(2026, 12, 11, 14, 15));
    });

    test('resolveEndOfDayToggle switches between 23:59 EOD and explicit time cleanly', () {
      final timed = DateTime(2026, 10, 25, 16, 45);
      final toEod = ParsePreviewCard.resolveEndOfDayToggle(
        useEndOfDay: true,
        currentDueAt: timed,
      );
      expect(toEod.hasDueTime, isFalse);
      expect(toEod.dueAt, DateTime(2026, 10, 25, 23, 59));

      final backToTimed = ParsePreviewCard.resolveEndOfDayToggle(
        useEndOfDay: false,
        currentDueAt: toEod.dueAt,
      );
      expect(backToTimed.hasDueTime, isTrue);
      expect(backToTimed.dueAt, DateTime(2026, 10, 25, 23, 59));
    });
  });

  group('SmartCaptureScreen (Stitch Screen 07)', () {
    testWidgets('parses example chip with user timezone, shows English warnings, and does not save until Confirm & Save', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final repo = _CaptureFakeDeadlineRepository()
        ..nextPreview = ParsedDeadlinePreview(
          title: 'CN lab report',
          subject: 'CN',
          dueAt: DateTime(2026, 10, 25, 23, 59).toUtc(),
          hasDueTime: false,
          effortHours: 3.0,
          warnings: const [
            'No time specified — defaulted to end of day (11:59 PM). Reminders will be scheduled for 10:30 PM the night before and 7:00 AM the morning of.',
          ],
        );

      await _pumpCaptureScreen(tester, repo);

      expect(find.text('Create a task'), findsOneWidget);
      expect(find.byType(ParsePreviewCard), findsNothing);

      await tester.tap(find.text('CN lab report 25/10 3h'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('parse_deadline_button')));
      await tester.pumpAndSettle();

      expect(repo.parseCalls, 1);
      expect(repo.lastParseTimezone, 'Asia/Kolkata');
      expect(repo.createCalls, 0);
      expect(find.byType(ParsePreviewCard), findsOneWidget);
      expect(find.byKey(const ValueKey('parse_warnings_banner')), findsOneWidget);
      expect(find.textContaining('defaulted to end of day'), findsOneWidget);
      expect(find.text('10:30 PM night before & 7:00 AM'), findsOneWidget);
    });

    testWidgets('editing preview fields and tapping Confirm & Save submits edited payload and renders Task saved card', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final repo = _CaptureFakeDeadlineRepository()
        ..remindersScheduledToReturn = 3;

      await _pumpCaptureScreen(tester, repo);

      await tester.enterText(
        find.byKey(const ValueKey('capture_nl_input')),
        'DBMS assignment tomorrow 5pm 2h',
      );
      await tester.tap(find.byKey(const ValueKey('parse_deadline_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('preview_title_field')),
        'Submit DBMS ER Diagram',
      );
      await tester.enterText(
        find.byKey(const ValueKey('preview_subject_field')),
        'Database Systems',
      );

      // Toggle End of day (11:59 PM)
      final eodToggle = find.byKey(const ValueKey('end_of_day_toggle'));
      await tester.ensureVisible(eodToggle);
      await tester.tap(eodToggle);
      await tester.pumpAndSettle();

      // Pick 4h effort chip
      final chip4h = find.widgetWithText(ChoiceChip, '4h');
      await tester.ensureVisible(chip4h);
      await tester.tap(chip4h);
      await tester.pumpAndSettle();

      final confirmBtn = find.byKey(const ValueKey('confirm_save_button'));
      await tester.ensureVisible(confirmBtn);
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();

      expect(repo.createCalls, 1);
      expect(repo.lastCreatedTitle, 'Submit DBMS ER Diagram');
      expect(repo.lastCreatedSubject, 'Database Systems');
      expect(repo.lastCreatedHasDueTime, isFalse);
      expect(repo.lastCreatedDueAt?.toLocal().hour, 23);
      expect(repo.lastCreatedDueAt?.toLocal().minute, 59);
      expect(repo.lastCreatedEffortHours, 4.0);

      expect(find.byKey(const ValueKey('capture_saved_card')), findsOneWidget);
      expect(find.text('Task saved'), findsOneWidget);
      expect(find.textContaining('3 reminders scheduled'), findsOneWidget);

      // Add another task resets back to input state.
      await tester.tap(find.byKey(const ValueKey('add_another_task_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('capture_saved_card')), findsNothing);
      expect(find.byType(ParsePreviewCard), findsNothing);
    });

    testWidgets('clearing due date saves undated task with dueAt=null and hasDueTime=false', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final repo = _CaptureFakeDeadlineRepository()
        ..remindersScheduledToReturn = 0;

      await _pumpCaptureScreen(tester, repo);

      await tester.enterText(
        find.byKey(const ValueKey('capture_nl_input')),
        'DBMS assignment tomorrow 5pm',
      );
      await tester.tap(find.byKey(const ValueKey('parse_deadline_button')));
      await tester.pumpAndSettle();

      final clearDateBtn = find.byKey(const ValueKey('clear_due_date_button'));
      await tester.ensureVisible(clearDateBtn);
      await tester.tap(clearDateBtn);
      await tester.pumpAndSettle();

      expect(find.text('No due date'), findsOneWidget);
      expect(find.text('Add a due date for reminders'), findsOneWidget);

      final confirmBtn = find.byKey(const ValueKey('confirm_save_button'));
      await tester.ensureVisible(confirmBtn);
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();

      expect(repo.createCalls, 1);
      expect(repo.lastCreatedDueAt, isNull);
      expect(repo.lastCreatedHasDueTime, isFalse);
    });

    testWidgets('blocks empty title and invalid effort without calling POST /deadlines', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final repo = _CaptureFakeDeadlineRepository();

      await _pumpCaptureScreen(tester, repo);

      await tester.enterText(
        find.byKey(const ValueKey('capture_nl_input')),
        'DBMS assignment tomorrow 5pm 2h',
      );
      await tester.tap(find.byKey(const ValueKey('parse_deadline_button')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const ValueKey('preview_title_field')), '   ');
      await tester.enterText(find.byKey(const ValueKey('preview_effort_field')), '-2');

      final confirmBtn = find.byKey(const ValueKey('confirm_save_button'));
      await tester.ensureVisible(confirmBtn);
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();

      expect(repo.createCalls, 0);
      expect(find.text('Title is required.'), findsOneWidget);
      expect(find.text('Enter a positive number of hours.'), findsOneWidget);
    });

    testWidgets('surfaces API save errors while keeping editable preview visible', (tester) async {
      _setViewport(tester, const Size(393, 852));
      final repo = _CaptureFakeDeadlineRepository()
        ..createError = const ApiException(
          message: 'Server unreachable. Please try again.',
          isNetworkError: true,
        );

      await _pumpCaptureScreen(tester, repo);

      await tester.enterText(
        find.byKey(const ValueKey('capture_nl_input')),
        'DBMS assignment tomorrow 5pm',
      );
      await tester.tap(find.byKey(const ValueKey('parse_deadline_button')));
      await tester.pumpAndSettle();

      final confirmBtn = find.byKey(const ValueKey('confirm_save_button'));
      await tester.ensureVisible(confirmBtn);
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();

      expect(find.text('Server unreachable. Please try again.'), findsOneWidget);
      expect(find.byType(ParsePreviewCard), findsOneWidget);
    });

    testWidgets('zero overflow at 320x568 with keyboard open (bottom: 260) and 48x48 touch targets', (tester) async {
      _setViewport(tester, const Size(320, 568));
      final repo = _CaptureFakeDeadlineRepository();

      await _pumpCaptureScreen(
        tester,
        repo,
        viewInsets: const EdgeInsets.only(bottom: 260),
      );
      expect(tester.takeException(), isNull);

      final backSize =
          tester.getSize(find.byKey(const ValueKey('capture_back_button')));
      expect(backSize.width, greaterThanOrEqualTo(48));
      expect(backSize.height, greaterThanOrEqualTo(48));

      await tester.enterText(
        find.byKey(const ValueKey('capture_nl_input')),
        'DBMS assignment tomorrow 5pm 2h',
      );
      final parseBtn = find.byKey(const ValueKey('parse_deadline_button'));
      await tester.ensureVisible(parseBtn);
      await tester.tap(parseBtn);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final pickDateSize =
          tester.getSize(find.byKey(const ValueKey('pick_date_button')));
      expect(pickDateSize.height, greaterThanOrEqualTo(48));
      expect(pickDateSize.width, greaterThanOrEqualTo(48));

      final confirmSize =
          tester.getSize(find.byKey(const ValueKey('confirm_save_button')));
      expect(confirmSize.height, greaterThanOrEqualTo(48));
    });
  });
}
