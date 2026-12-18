// Tests Classroom connection state, course display and error preservation.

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
  testWidgets('Connect saves account status and shows active courses', (
    WidgetTester tester,
  ) async {
    final _MemorySettingsRepo settingsRepo = _MemorySettingsRepo();
    final _MemoryClassroomRepo classroomRepo = _MemoryClassroomRepo();
    final _MemoryCourseRepo courseRepo = _MemoryCourseRepo();
    final ClassroomLink link = ClassroomLink(
      classroomCourseId: 'course-1',
      classroomName: 'Parallel and Distributed Computing',
      classroomSection: 'Section A',
      courseId: 1,
    );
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
          courses: [link],
        );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ClassroomConnectionCard(
            syncCoordinator: coordinator,
            classroomRepo: classroomRepo,
            courseRepo: courseRepo,
            settingsRepo: settingsRepo,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Connect Google Classroom'));
    await tester.pumpAndSettle();

    expect(coordinator.connectCalls, 1);
    expect(settingsRepo.values[SettingsKeys.classroomConnected], '1');
    expect(
      settingsRepo.values[SettingsKeys.classroomEmail],
      'student@example.com',
    );
    expect(find.text('Connected as student@example.com'), findsOneWidget);
    expect(find.text('Parallel and Distributed Computing'), findsWidgets);
    expect(find.textContaining('Section A'), findsOneWidget);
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
          body: ClassroomConnectionCard(
            syncCoordinator: coordinator,
            classroomRepo: classroomRepo,
            courseRepo: courseRepo,
            settingsRepo: settingsRepo,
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

  @override
  Future<void> refreshCourses(List<ClassroomLink> courses) async {
    links = courses;
  }
}

class _MemoryCourseRepo extends CourseRepo {
  final List<Course> courses = [];

  _MemoryCourseRepo() : super();

  @override
  Future<List<Course>> getCourses() async => courses;
}

class _FakeClassroomSyncCoordinator extends ClassroomSyncCoordinator {
  final _MemorySettingsRepo settingsRepo;
  final _MemoryClassroomRepo classroomRepo;
  final List<ClassroomLink> courses;
  final Object? error;
  int connectCalls = 0;

  _FakeClassroomSyncCoordinator({
    required this.settingsRepo,
    required this.classroomRepo,
    required _MemoryCourseRepo courseRepo,
    this.courses = const [],
    this.error,
  }) : super(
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
  Future<void> connect() async {
    connectCalls++;
    final Object? failure = error;
    if (failure != null) {
      throw failure;
    }
    await classroomRepo.refreshCourses(courses);
    await settingsRepo.saveSettings({
      SettingsKeys.classroomConnected: '1',
      SettingsKeys.classroomEmail: 'student@example.com',
    });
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
