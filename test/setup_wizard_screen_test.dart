// Checks the first-run setup wizard starts with its first of six steps.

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
  testWidgets('Setup wizard opens on semester details with six-step progress', (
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

    expect(find.text('Step 1 of 6'), findsOneWidget);
    expect(find.text('Semester details'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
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

    await tester.enterText(find.byType(TextFormField).first, 'Fall 2026');
    await tester.tap(find.byType(TextFormField).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    // The mascot sits above the form, so scroll the end date into view.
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
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finish setup'));
    await tester.pumpAndSettle();
    expect(settingsRepo.setupSaved, isTrue);
    await tester.tap(find.text('Open UniYaar'));
    await tester.pump();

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
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finish setup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open UniYaar'));
    await tester.pump();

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

  @override
  Future<bool> requestNotificationPermission() async => true;
}
