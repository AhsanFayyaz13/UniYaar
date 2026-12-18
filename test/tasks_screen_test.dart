// Tests task visibility, Classroom filtering and linked course labels.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:uniyaar/models/classroom_link.dart';
import 'package:uniyaar/models/course.dart';
import 'package:uniyaar/models/task.dart';
import 'package:uniyaar/repositories/attendance_repo.dart';
import 'package:uniyaar/repositories/bus_route_repo.dart';
import 'package:uniyaar/repositories/classroom_repo.dart';
import 'package:uniyaar/repositories/course_repo.dart';
import 'package:uniyaar/repositories/settings_repo.dart';
import 'package:uniyaar/repositories/task_repo.dart';
import 'package:uniyaar/repositories/timetable_editor_repo.dart';
import 'package:uniyaar/repositories/timetable_repo.dart';
import 'package:uniyaar/screens/tasks/tasks_screen.dart';
import 'package:uniyaar/services/bus_schedule_service.dart';
import 'package:uniyaar/services/classroom_service.dart';
import 'package:uniyaar/services/classroom_sync_coordinator.dart';
import 'package:uniyaar/services/notification_service.dart';

void main() {
  testWidgets('Shows tasks, course names and filters Classroom work', (
    WidgetTester tester,
  ) async {
    final _MemoryTaskRepo taskRepo = _MemoryTaskRepo(
      upcoming: [
        Task(
          id: 1,
          courseId: 5,
          kind: 'assignment',
          title: 'MAD Assignment',
          dueAt: DateTime.now().add(const Duration(days: 1)).toIso8601String(),
          source: 'classroom',
          externalId: 'work-1',
          link: 'https://classroom.google.com/',
        ),
        Task(
          id: 2,
          kind: 'presentation',
          title: 'Manual presentation',
          dueAt: DateTime.now().add(const Duration(days: 2)).toIso8601String(),
        ),
      ],
      done: [
        Task(
          id: 3,
          kind: 'quiz',
          title: 'Submitted quiz',
          dueAt: DateTime.now().toIso8601String(),
          done: true,
          source: 'classroom',
        ),
      ],
    );
    final _MemorySettingsRepo settingsRepo = _MemorySettingsRepo();
    final _MemoryCourseRepo courseRepo = _MemoryCourseRepo([
      const Course(
        id: 5,
        name: 'Mobile Application Development',
        shortName: 'MAD',
        creditHours: 3,
        color: 0xff123456,
      ),
    ]);
    final _FakeNotificationService notificationService =
        _FakeNotificationService(settingsRepo);
    final ClassroomSyncCoordinator syncCoordinator =
        _FakeClassroomSyncCoordinator(
          settingsRepo: settingsRepo,
          courseRepo: courseRepo,
          taskRepo: taskRepo,
          notificationService: notificationService,
        );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<TaskRepo>.value(value: taskRepo),
          Provider<CourseRepo>.value(value: courseRepo),
          Provider<SettingsRepo>.value(value: settingsRepo),
          Provider<ClassroomSyncCoordinator>.value(value: syncCoordinator),
        ],
        child: const MaterialApp(home: TasksScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('MAD Assignment'), findsOneWidget);
    expect(find.textContaining('MAD · assignment'), findsOneWidget);
    expect(find.text('Manual presentation'), findsOneWidget);

    await tester.tap(find.text('Classroom only'));
    await tester.pumpAndSettle();
    expect(find.text('MAD Assignment'), findsOneWidget);
    expect(find.text('Manual presentation'), findsNothing);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Submitted quiz'), findsOneWidget);
  });
}

class _MemoryTaskRepo extends TaskRepo {
  final List<Task> upcoming;
  final List<Task> done;

  _MemoryTaskRepo({required this.upcoming, required this.done});

  @override
  Future<List<Task>> getTasks({
    required bool done,
    bool includeHidden = false,
  }) async => done ? this.done : upcoming;
}

class _MemorySettingsRepo extends SettingsRepo {
  _MemorySettingsRepo() : super();

  @override
  Future<bool> getBool(String key, {bool defaultValue = false}) async => false;
}

class _MemoryCourseRepo extends CourseRepo {
  final List<Course> courses;

  _MemoryCourseRepo(this.courses) : super();

  @override
  Future<List<Course>> getCourses() async => courses;
}

class _EmptyClassroomRepo extends ClassroomRepo {
  @override
  Future<List<ClassroomLink>> getLinks() async => [];
}

class _FakeNotificationService extends NotificationService {
  _FakeNotificationService(SettingsRepo settingsRepo)
    : super(
        settingsRepo: settingsRepo,
        timetableRepo: TimetableRepo(settingsRepo: settingsRepo),
        attendanceRepo: AttendanceRepo(settingsRepo: settingsRepo),
        taskRepo: TaskRepo(),
        busScheduleService: BusScheduleService(
          busRouteRepo: BusRouteRepo(),
          timetableRepo: TimetableEditorRepo(),
          attendanceRepo: AttendanceRepo(settingsRepo: settingsRepo),
        ),
      );
}

class _FakeClassroomSyncCoordinator extends ClassroomSyncCoordinator {
  _FakeClassroomSyncCoordinator({
    required super.settingsRepo,
    required super.courseRepo,
    required super.taskRepo,
    required super.notificationService,
  }) : super(
         classroomService: ClassroomService(),
         classroomRepo: _EmptyClassroomRepo(),
       );

  @override
  Future<void> syncNow({DateTime? now}) async {}
}
