// Tests the Google Classroom card: connecting asks which courses are this
// semester's, accounts that need reconnecting, and error preservation.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
import 'package:uniyaar/services/bus_schedule_service.dart';
import 'package:uniyaar/services/classroom_service.dart';
import 'package:uniyaar/services/classroom_sync_coordinator.dart';
import 'package:uniyaar/services/notification_service.dart';
import 'package:uniyaar/utils/constants.dart';
import 'package:uniyaar/widgets/classroom_connection_card.dart';

void main() {
  testWidgets(
    'Connect asks which courses are this semester\'s, then shows them',
    (WidgetTester tester) async {
      final _MemorySettingsRepo settingsRepo = _MemorySettingsRepo();
      final _MemoryClassroomRepo classroomRepo = _MemoryClassroomRepo();
      final _MemoryCourseRepo courseRepo = _MemoryCourseRepo();
      courseRepo.courses.add(
        const Course(
          id: 1,
          name: 'Parallel and Distributed Computing',
          creditHours: 3,
          color: 0xff123456,
        ),
      );
      final _FakeClassroomSyncCoordinator coordinator =
          _FakeClassroomSyncCoordinator(
            settingsRepo: settingsRepo,
            classroomRepo: classroomRepo,
            courseRepo: courseRepo,
            courses: const [
              ClassroomLink(
                classroomCourseId: 'pdc',
                classroomName: 'PDC Fall 2026',
                classroomSection: 'Section A',
                ignored: true,
                accountEmail: 'student@iiu.edu.pk',
              ),
              ClassroomLink(
                classroomCourseId: 'fyp',
                classroomName: 'FYP F-23',
                ignored: true,
                accountEmail: 'student@iiu.edu.pk',
              ),
              ClassroomLink(
                classroomCourseId: 'old',
                classroomName: 'Discrete Maths',
                ignored: true,
                accountEmail: 'student@iiu.edu.pk',
              ),
            ],
          );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ClassroomConnectionCard(
                syncCoordinator: coordinator,
                classroomRepo: classroomRepo,
                courseRepo: courseRepo,
                settingsRepo: settingsRepo,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Connect Google Classroom'));
      await tester.pumpAndSettle();

      // The course list opens; PDC is ticked because it matches a course.
      expect(
        find.text('Which of these are your courses this semester?'),
        findsOneWidget,
      );
      expect(find.text('Save 1 course'), findsOneWidget);
      await tester.tap(find.text('FYP F-23'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save 2 courses'));
      await tester.pumpAndSettle();

      expect(coordinator.savedChoices, {'pdc': 1, 'fyp': null});
      expect(find.text('student@iiu.edu.pk'), findsOneWidget);
      expect(
        find.text('Linked to Parallel and Distributed Computing'),
        findsOneWidget,
      );
      expect(find.text('Classroom only · work goes to Tasks'), findsOneWidget);
      expect(find.text('Discrete Maths'), findsNothing);
      expect(find.text('Add another account'), findsOneWidget);
    },
  );

  testWidgets('An account Google wants reconnected shows Reconnect', (
    WidgetTester tester,
  ) async {
    final _MemorySettingsRepo settingsRepo = _MemorySettingsRepo();
    final _FakeClassroomSyncCoordinator coordinator =
        _FakeClassroomSyncCoordinator(
          settingsRepo: settingsRepo,
          classroomRepo: _MemoryClassroomRepo(),
          courseRepo: _MemoryCourseRepo(),
        );
    settingsRepo.values[SettingsKeys.classroomAccounts] =
        'student@iiu.edu.pk,student@gmail.com';
    settingsRepo.values[SettingsKeys.classroomExpiredAccounts] =
        'student@gmail.com';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ClassroomConnectionCard(
              syncCoordinator: coordinator,
              classroomRepo: coordinator.memoryClassroomRepo,
              courseRepo: _MemoryCourseRepo(),
              settingsRepo: settingsRepo,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('student@iiu.edu.pk'), findsOneWidget);
    expect(find.text('student@gmail.com'), findsOneWidget);
    expect(find.text('Reconnect Classroom'), findsOneWidget);
    await tester.tap(find.text('Reconnect Classroom'));
    await tester.pumpAndSettle();
    expect(coordinator.reconnected, ['student@gmail.com']);
  });

  testWidgets('Shows a connection error without changing saved status', (
    WidgetTester tester,
  ) async {
    final _MemorySettingsRepo settingsRepo = _MemorySettingsRepo();
    final _MemoryClassroomRepo classroomRepo = _MemoryClassroomRepo();
    final _MemoryCourseRepo courseRepo = _MemoryCourseRepo();
    final _FakeClassroomSyncCoordinator coordinator =
        _FakeClassroomSyncCoordinator(
          settingsRepo: settingsRepo,
          classroomRepo: classroomRepo,
          courseRepo: courseRepo,
          error: StateError('OAuth is not configured'),
        );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ClassroomConnectionCard(
              syncCoordinator: coordinator,
              classroomRepo: classroomRepo,
              courseRepo: courseRepo,
              settingsRepo: settingsRepo,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Connect Google Classroom'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('saved courses and tasks were kept.'),
      findsOneWidget,
    );
    expect(settingsRepo.values[SettingsKeys.classroomConnected], isNull);
  });
}

class _MemorySettingsRepo extends SettingsRepo {
  final Map<String, String> values = {};

  _MemorySettingsRepo() : super();

  @override
  Future<Map<String, String>> getAll() async => Map.of(values);

  @override
  Future<void> saveSettings(Map<String, String> updates) async {
    values.addAll(updates);
  }
}

class _MemoryClassroomRepo extends ClassroomRepo {
  List<ClassroomLink> links = [];

  _MemoryClassroomRepo() : super();

  @override
  Future<List<ClassroomLink>> getLinks() async => links;
}

class _MemoryCourseRepo extends CourseRepo {
  final List<Course> courses = [];

  _MemoryCourseRepo() : super();

  @override
  Future<List<Course>> getCourses() async => courses;
}

class _FakeClassroomSyncCoordinator extends ClassroomSyncCoordinator {
  final _MemorySettingsRepo settingsRepo;
  final _MemoryClassroomRepo memoryClassroomRepo;
  final _MemoryCourseRepo memoryCourseRepo;
  final List<ClassroomLink> courses;
  final Object? error;
  final List<String> accounts = [];
  final List<String> reconnected = [];
  Map<String, int?>? savedChoices;

  _FakeClassroomSyncCoordinator({
    required this.settingsRepo,
    required _MemoryClassroomRepo classroomRepo,
    required _MemoryCourseRepo courseRepo,
    this.courses = const [],
    this.error,
  }) : memoryClassroomRepo = classroomRepo,
       memoryCourseRepo = courseRepo,
       super(
         classroomService: ClassroomService(),
         classroomRepo: classroomRepo,
         courseRepo: courseRepo,
         settingsRepo: settingsRepo,
         taskRepo: TaskRepo(),
         notificationService: _notificationService(settingsRepo),
       );

  @override
  bool get isConfigured => true;

  @override
  Future<List<String>> getAccounts() async => List.of(accounts);

  @override
  Future<String> connectAccount() async {
    final Object? failure = error;
    if (failure != null) {
      throw failure;
    }
    memoryClassroomRepo.links = List.of(courses);
    accounts.add('student@iiu.edu.pk');
    await settingsRepo.saveSettings({
      SettingsKeys.classroomConnected: '1',
      SettingsKeys.classroomAccounts: accounts.join(','),
    });
    return 'student@iiu.edu.pk';
  }

  @override
  Future<List<ClassroomCourseChoice>> getCourseChoices(String email) async {
    return [
      for (final ClassroomLink link in memoryClassroomRepo.links)
        ClassroomCourseChoice(
          link: link,
          chosen: link.classroomCourseId == 'pdc',
          courseId: link.classroomCourseId == 'pdc' ? 1 : null,
        ),
    ];
  }

  @override
  Future<ClassroomSyncReport> saveCourseChoices(
    String email,
    Map<String, int?> chosen,
  ) async {
    savedChoices = chosen;
    memoryClassroomRepo.links = [
      for (final ClassroomLink link in memoryClassroomRepo.links)
        ClassroomLink(
          classroomCourseId: link.classroomCourseId,
          classroomName: link.classroomName,
          classroomSection: link.classroomSection,
          courseId: chosen[link.classroomCourseId],
          ignored: !chosen.containsKey(link.classroomCourseId),
          accountEmail: link.accountEmail,
        ),
    ];
    return const ClassroomSyncReport();
  }

  @override
  Future<ClassroomSyncReport> reconnectAccount(String email) async {
    reconnected.add(email);
    settingsRepo.values[SettingsKeys.classroomExpiredAccounts] = '';
    return const ClassroomSyncReport();
  }
}

NotificationService _notificationService(SettingsRepo settingsRepo) {
  final AttendanceRepo attendanceRepo = AttendanceRepo(
    settingsRepo: settingsRepo,
  );
  return NotificationService(
    settingsRepo: settingsRepo,
    timetableRepo: TimetableRepo(settingsRepo: settingsRepo),
    attendanceRepo: attendanceRepo,
    taskRepo: TaskRepo(),
    busScheduleService: BusScheduleService(
      busRouteRepo: BusRouteRepo(),
      timetableRepo: TimetableEditorRepo(),
      attendanceRepo: attendanceRepo,
    ),
  );
}
