// Checks the first-run setup wizard: it starts with About you (name required,
// semester 1 to 10), suggests the semester name, then walks the other steps.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:uniyaar/models/classroom_link.dart';
import 'package:uniyaar/models/course.dart';
import 'package:uniyaar/repositories/attendance_repo.dart';
import 'package:uniyaar/repositories/bus_route_repo.dart';
import 'package:uniyaar/repositories/classroom_repo.dart';
import 'package:uniyaar/repositories/course_repo.dart';
import 'package:uniyaar/repositories/settings_repo.dart';
import 'package:uniyaar/repositories/task_repo.dart';
import 'package:uniyaar/repositories/timetable_editor_repo.dart';
import 'package:uniyaar/repositories/timetable_repo.dart';
import 'package:uniyaar/screens/setup/setup_wizard_screen.dart';
import 'package:uniyaar/services/bus_schedule_service.dart';
import 'package:uniyaar/services/classroom_service.dart';
import 'package:uniyaar/services/classroom_sync_coordinator.dart';
import 'package:uniyaar/services/notification_service.dart';
import 'package:uniyaar/utils/constants.dart';
import 'package:uniyaar/utils/theme.dart';

void main() {
  Future<void> reachNotifications(
    WidgetTester tester,
    _FakeNotificationService service, {
    _FakeSettingsRepo? repo,
    VoidCallback? onComplete,
  }) async {
    final settings = repo ?? _FakeSettingsRepo();
    await tester.pumpWidget(
      _withClassroomDependencies(
        settingsRepo: settings,
        notificationService: service,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: SetupWizardScreen(
            settingsRepo: settings,
            notificationService: service,
            onComplete: (_) => onComplete?.call(),
          ),
        ),
      ),
    );
    await _fillProfileAndContinue(tester);
    _enterValidSemester(tester);
    for (int i = 0; i < 5; i++) {
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Allow'), findsOneWidget);
    expect(find.text('Not now'), findsOneWidget);
  }

  void expectPromptClosed() {
    expect(find.text('Allow'), findsNothing);
    expect(find.text('Not now'), findsNothing);
    expect(find.textContaining('Allow notifications so'), findsNothing);
    expect(find.text('Open UniYaar'), findsNothing);
  }

  for (final granted in [true, false]) {
    testWidgets(
      'Permission choices disappear while waiting and stay closed after grant=$granted',
      (tester) async {
        final service = _FakeNotificationService();
        final response = Completer<bool>();
        service.respond = () => response.future;
        int completions = 0;
        await reachNotifications(
          tester,
          service,
          onComplete: () => completions++,
        );
        await tester.tap(find.text('Allow'));
        await tester.pump();
        expectPromptClosed();
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.text('Finish setup'), findsNothing);
        expect(find.text('Back'), findsNothing);
        response.complete(granted);
        await tester.pumpAndSettle();
        final result = find.textContaining(
          granted ? 'Notifications are allowed.' : 'Notifications are off.',
        );
        expect(result, findsOneWidget);
        expect(find.text('Back'), findsNothing);
        await tester.tap(find.text('Finish setup'));
        await tester.pumpAndSettle();
        expectPromptClosed();
        expect(find.text('Finish setup'), findsNothing);
        expect(find.text('Review setup'), findsNothing);
        expect(completions, 1);
        expect(service.requests, 1);
      },
    );
  }

  testWidgets('Not now dismisses both choices without asking Android', (
    tester,
  ) async {
    final service = _FakeNotificationService();
    await reachNotifications(tester, service);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expectPromptClosed();
    expect(service.requests, 0);
    expect(find.textContaining('Notifications skipped.'), findsOneWidget);
    await tester.tap(find.text('Finish setup'));
    await tester.pumpAndSettle();
    expectPromptClosed();
    expect(find.text('Finish setup'), findsNothing);
  });

  testWidgets(
    'Submit hides the wizard, guards repeat taps and retries a failed save',
    (tester) async {
      final settings = _FakeSettingsRepo();
      final gate = Completer<void>();
      settings.pending = gate.future;
      int completions = 0;
      await reachNotifications(
        tester,
        _FakeNotificationService(),
        repo: settings,
        onComplete: () => completions++,
      );
      final submit = find.text('Finish setup');
      await tester.tap(submit);
      await tester.tap(submit);
      await tester.pump();
      expectPromptClosed();
      expect(submit, findsNothing);
      expect(find.text('Back'), findsNothing);
      expect(find.text('Review setup'), findsNothing);
      expect(settings.saves, 1);
      expect(completions, 0);
      gate.completeError(StateError('Write failed'));
      await tester.pumpAndSettle();
      expect(completions, 0);
      settings.pending = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(settings.saves, 2);
      expect(completions, 1);
      expect(find.text('Retry'), findsNothing);
      expectPromptClosed();
    },
  );

  testWidgets('A failed request offers one retry and clears it after success', (
    tester,
  ) async {
    final service = _FakeNotificationService();
    service.respond = () async => throw StateError('Unavailable');
    await reachNotifications(tester, service);
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expectPromptClosed();
    service.respond = () async => true;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expectPromptClosed();
    expect(find.text('Try again'), findsNothing);
    expect(find.text('Notifications are allowed.'), findsOneWidget);
    expect(service.requests, 2);
  });
  testWidgets('Setup wizard opens on About you with seven-step progress', (
    WidgetTester tester,
  ) async {
    final SettingsRepo settingsRepo = SettingsRepo();
    final _FakeNotificationService notificationService =
        _FakeNotificationService();
    await tester.pumpWidget(
      _withClassroomDependencies(
        settingsRepo: settingsRepo,
        notificationService: notificationService,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: SetupWizardScreen(
            settingsRepo: settingsRepo,
            notificationService: notificationService,
            onComplete: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('Step 1 of 7'), findsOneWidget);
    expect(find.text('Welcome to UniYaar'), findsOneWidget);
    expect(find.text('Current semester'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    // The name is required before moving on.
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your name.'), findsOneWidget);
    expect(find.text('Step 1 of 7'), findsOneWidget);
  });

  testWidgets('About you is saved and the semester name is suggested', (
    WidgetTester tester,
  ) async {
    final _FakeSettingsRepo settingsRepo = _FakeSettingsRepo();
    final _FakeNotificationService notificationService =
        _FakeNotificationService();
    await tester.pumpWidget(
      _withClassroomDependencies(
        settingsRepo: settingsRepo,
        notificationService: notificationService,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: SetupWizardScreen(
            settingsRepo: settingsRepo,
            notificationService: notificationService,
            onComplete: (_) {},
          ),
        ),
      ),
    );

    await tester.enterText(find.byKey(const Key('profileName')), 'Ahsan');
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('profileDegree')),
        matching: find.byType(TextField),
      ),
      'BSCS',
    );
    await tester.ensureVisible(find.byKey(const Key('profileSemester7')));
    await tester.tap(find.byKey(const Key('profileSemester7')));
    await tester.pumpAndSettle();
    await _continueFromProfile(tester);

    expect(find.text('Semester details'), findsOneWidget);
    final TextFormField nameField = tester.widget<TextFormField>(
      find.byType(TextFormField).first,
    );
    expect(nameField.controller!.text, endsWith('· Semester 7'));

    _enterValidSemester(tester);
    for (int step = 0; step < 4; step++) {
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
    }
    // Classroom is optional: Continue moves on without connecting.
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Review setup'), findsOneWidget);
    await tester.ensureVisible(find.text('About you'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('About you'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('profileName')), 'Ali');
    await tester.tap(find.text('Return to review'));
    await tester.pumpAndSettle();
    expect(find.text('Step 7 of 7'), findsOneWidget);
    await tester.tap(find.text('Finish setup'));
    await tester.pumpAndSettle();

    expect(settingsRepo.savedProfile[SettingsKeys.studentName], 'Ali');
    expect(settingsRepo.savedProfile[SettingsKeys.studentDegree], 'BSCS');
    expect(settingsRepo.savedProfile[SettingsKeys.studentSemester], '7');
    expect(settingsRepo.savedProfile[SettingsKeys.studentPhoto], '');
  });

  testWidgets('Setup rejects a semester that ends on its start date', (
    WidgetTester tester,
  ) async {
    final SettingsRepo settingsRepo = SettingsRepo();
    final _FakeNotificationService notificationService =
        _FakeNotificationService();
    await tester.pumpWidget(
      _withClassroomDependencies(
        settingsRepo: settingsRepo,
        notificationService: notificationService,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: SetupWizardScreen(
            settingsRepo: settingsRepo,
            notificationService: notificationService,
            onComplete: (_) {},
          ),
        ),
      ),
    );

    await _fillProfileAndContinue(tester);
    await tester.enterText(find.byType(TextFormField).first, 'Fall 2026');
    await tester.tap(find.byType(TextFormField).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byType(TextFormField).at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextFormField).at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(
      find.text('The end date must be after the start date.'),
      findsOneWidget,
    );
  });

  testWidgets('Setup returns selected timetable and exam follow-up flows', (
    WidgetTester tester,
  ) async {
    final _FakeSettingsRepo settingsRepo = _FakeSettingsRepo();
    final _FakeNotificationService notificationService =
        _FakeNotificationService();
    SetupFollowUp? followUp;
    await tester.pumpWidget(
      _withClassroomDependencies(
        settingsRepo: settingsRepo,
        notificationService: notificationService,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: SetupWizardScreen(
            settingsRepo: settingsRepo,
            notificationService: notificationService,
            onComplete: (SetupFollowUp value) => followUp = value,
          ),
        ),
      ),
    );

    await _fillProfileAndContinue(tester);
    _enterValidSemester(tester);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import from Excel/CSV'));
    await tester.ensureVisible(
      find.text('I also plan to import an exam date sheet'),
    );
    await tester.tap(find.text('I also plan to import an exam date sheet'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    // Classroom is optional: Continue moves on without connecting.
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finish setup'));
    await tester.pumpAndSettle();
    expect(settingsRepo.setupSaved, isTrue);
    expect(find.text('Open UniYaar'), findsNothing);
    expect(find.text('Allow'), findsNothing);

    expect(followUp?.importTimetable, isTrue);
    expect(followUp?.importExams, isTrue);
    expect(followUp?.addManualCourses, isFalse);
  });

  testWidgets('Setup returns manual course entry when selected', (
    WidgetTester tester,
  ) async {
    final _FakeSettingsRepo settingsRepo = _FakeSettingsRepo();
    final _FakeNotificationService notificationService =
        _FakeNotificationService();
    SetupFollowUp? followUp;
    await tester.pumpWidget(
      _withClassroomDependencies(
        settingsRepo: settingsRepo,
        notificationService: notificationService,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: SetupWizardScreen(
            settingsRepo: settingsRepo,
            notificationService: notificationService,
            onComplete: (SetupFollowUp value) => followUp = value,
          ),
        ),
      ),
    );

    await _fillProfileAndContinue(tester);
    _enterValidSemester(tester);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add manually'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    // Classroom is optional: Continue moves on without connecting.
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finish setup'));
    await tester.pumpAndSettle();
    expect(find.text('Open UniYaar'), findsNothing);
    expect(find.text('Allow'), findsNothing);

    expect(followUp?.addManualCourses, isTrue);
    expect(followUp?.importTimetable, isFalse);
    expect(followUp?.importExams, isFalse);
  });
}

Widget _withClassroomDependencies({
  required SettingsRepo settingsRepo,
  required NotificationService notificationService,
  required Widget child,
}) {
  final ClassroomRepo classroomRepo = _EmptyClassroomRepo();
  final CourseRepo courseRepo = _EmptyCourseRepo();
  final TaskRepo taskRepo = TaskRepo();
  final ClassroomSyncCoordinator syncCoordinator =
      _FakeClassroomSyncCoordinator(
        settingsRepo: settingsRepo,
        classroomRepo: classroomRepo,
        courseRepo: courseRepo,
        taskRepo: taskRepo,
        notificationService: notificationService,
      );
  return MultiProvider(
    providers: [
      Provider<ClassroomService>(create: (_) => ClassroomService()),
      Provider<ClassroomRepo>.value(value: classroomRepo),
      Provider<CourseRepo>.value(value: courseRepo),
      Provider<TaskRepo>.value(value: taskRepo),
      Provider<ClassroomSyncCoordinator>.value(value: syncCoordinator),
    ],
    child: child,
  );
}

class _EmptyClassroomRepo extends ClassroomRepo {
  @override
  Future<List<ClassroomLink>> getLinks() async => [];
}

class _EmptyCourseRepo extends CourseRepo {
  @override
  Future<List<Course>> getCourses() async => [];
}

class _FakeClassroomSyncCoordinator extends ClassroomSyncCoordinator {
  _FakeClassroomSyncCoordinator({
    required super.settingsRepo,
    required super.classroomRepo,
    required super.courseRepo,
    required super.taskRepo,
    required super.notificationService,
  }) : super(classroomService: ClassroomService());
}

/// Types a name on About you and moves on to Semester details.
Future<void> _fillProfileAndContinue(WidgetTester tester) async {
  await tester.enterText(find.byKey(const Key('profileName')), 'Ahsan');
  await _continueFromProfile(tester);
}

Future<void> _continueFromProfile(WidgetTester tester) async {
  await tester.tap(find.text('Continue'));
  await tester.pumpAndSettle();
}

void _enterValidSemester(WidgetTester tester) {
  final List<TextFormField> fields = tester
      .widgetList<TextFormField>(find.byType(TextFormField))
      .toList();
  fields[0].controller!.text = 'Fall 2026';
  fields[1].controller!.text = '2026-08-01';
  fields[2].controller!.text = '2026-12-01';
}

class _FakeSettingsRepo extends SettingsRepo {
  bool setupSaved = false;
  int saves = 0;
  Future<void>? pending;

  _FakeSettingsRepo() : super(openDb: () async => throw StateError('Unused.'));

  @override
  Future<Map<String, String>> getAll() async => {};

  @override
  Future<void> saveInitialSetup({
    required String semesterName,
    required String semesterStart,
    required String semesterEnd,
    required double attendanceRule,
    required String attendanceMode,
    required bool attendanceStrict,
    required String rulesPreset,
    required List<GradePresetRow>? gradeScale,
    required String? autoPresentSince,
  }) async {
    saves++;
    await pending;
    setupSaved = true;
  }

  Map<String, String> savedProfile = {};

  @override
  Future<void> saveSettings(Map<String, String> values) async {
    savedProfile = values;
  }
}

class _FakeNotificationService extends NotificationService {
  _FakeNotificationService()
    : super(
        settingsRepo: SettingsRepo(),
        timetableRepo: TimetableRepo(settingsRepo: SettingsRepo()),
        attendanceRepo: AttendanceRepo(settingsRepo: SettingsRepo()),
        taskRepo: TaskRepo(),
        busScheduleService: BusScheduleService(
          busRouteRepo: BusRouteRepo(),
          timetableRepo: TimetableEditorRepo(),
          attendanceRepo: AttendanceRepo(settingsRepo: SettingsRepo()),
        ),
      );

  @override
  Future<void> initialize() async {}

  int requests = 0;
  Future<bool> Function() respond = () async => true;

  @override
  Future<bool> requestNotificationPermission() async {
    requests++;
    return respond();
  }
}
