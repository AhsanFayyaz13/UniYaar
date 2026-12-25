// Tests task visibility, Classroom filtering, linked course labels, the
// "New from Classroom" badge, ticking tasks off and adding a task (US-11–US-13).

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
import 'package:uniyaar/services/notification_service.dart'
    show NotificationService;
import 'package:uniyaar/services/bus_schedule_service.dart';
import 'package:uniyaar/services/classroom_service.dart';
import 'package:uniyaar/services/classroom_sync_coordinator.dart';
import 'package:uniyaar/services/notification_service.dart';

void main() {
  testWidgets('Saving from Done shows the new task even after filtering', (
    tester,
  ) async {
    final repo = _MemoryTaskRepo(upcoming: [], done: []);
    await _pumpTasks(tester, repo);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Classroom only'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add task'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('taskTitle')),
      'Read chapter 4',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Save task'));
    await tester.pumpAndSettle();
    expect(find.text('Read chapter 4'), findsOneWidget);
    expect(find.text('Tomorrow'), findsOneWidget);
  });

  testWidgets('Search combines with a course and can be reset', (tester) async {
    final repo = _MemoryTaskRepo(
      upcoming: [
        const Task(
          id: 1,
          courseId: 5,
          kind: 'assignment',
          title: 'Lab report',
          notes: 'Submit PDF',
          dueAt: '2026-11-02T15:00',
        ),
        const Task(
          id: 2,
          kind: 'quiz',
          title: 'Practice quiz',
          dueAt: '2026-10-01T09:00',
        ),
      ],
      done: [],
    );
    await _pumpTasks(tester, repo);
    await tester.tap(find.text('All courses'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MAD'));
    await tester.pumpAndSettle();
    expect(find.text('Practice quiz'), findsNothing);
    await tester.tap(find.byTooltip('Search tasks'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'pdf');
    await tester.pumpAndSettle();
    expect(find.text('Lab report'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'practice');
    await tester.pumpAndSettle();
    expect(find.text('No matching tasks.'), findsOneWidget);
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('Practice quiz'), findsOneWidget);
    expect(find.text('Lab report'), findsOneWidget);
  });

  testWidgets('Date groups switch to alphabetical order', (tester) async {
    final repo = _MemoryTaskRepo(
      upcoming: [
        const Task(
          id: 1,
          kind: 'assignment',
          title: 'Write report',
          dueAt: '2020-01-01T10:00',
        ),
        const Task(
          id: 2,
          kind: 'project',
          title: 'Build model',
          dueAt: '2035-01-01T10:00',
        ),
      ],
      done: [],
    );
    await _pumpTasks(tester, repo);
    expect(find.text('Overdue'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
    await tester.tap(find.byTooltip('Sort tasks'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Title A–Z'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Build model')).dy,
      lessThan(tester.getTopLeft(find.text('Write report')).dy),
    );
  });

  testWidgets(
    'Adding from a course filter preselects the course and a quick date saves',
    (tester) async {
      final repo = _MemoryTaskRepo(upcoming: [], done: []);
      await _pumpTasks(tester, repo);
      await tester.tap(find.text('All courses'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('MAD'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add task'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('taskTitle')), 'Demo');
      await tester.tap(find.text('Tonight'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Save task'));
      await tester.pumpAndSettle();
      expect(repo.saved.single.courseId, 5);
      final due = DateTime.parse(repo.saved.single.dueAt);
      expect(DateUtils.isSameDay(due, DateTime.now()), isTrue);
      expect(due.hour, 23);
      expect(due.minute, 59);
    },
  );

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
          Provider<NotificationService>.value(value: notificationService),
        ],
        child: const MaterialApp(home: TasksScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('MAD Assignment'), findsOneWidget);
    expect(find.textContaining('MAD · Assignment'), findsOneWidget);
    expect(find.text('Manual presentation'), findsOneWidget);
    // work-1 arrived in the last sync, so it is flagged once.
    expect(find.text('New from Classroom'), findsOneWidget);

    // A manual task can be ticked off; Classroom tasks have no checkbox.
    expect(find.byType(Checkbox), findsOneWidget);
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(taskRepo.doneIds, [2]);

    await tester.tap(find.text('Classroom only'));
    await tester.pumpAndSettle();
    expect(find.text('MAD Assignment'), findsOneWidget);
    expect(find.text('Manual presentation'), findsNothing);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Submitted quiz'), findsOneWidget);
  });

  testWidgets('Add task saves a manual task', (WidgetTester tester) async {
    final _MemoryTaskRepo taskRepo = _MemoryTaskRepo(upcoming: [], done: []);
    await _pumpTasks(tester, taskRepo);

    await tester.tap(find.text('Add task'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('taskTitle')),
      'MAD presentation',
    );
    // Save appears once something was typed.
    await tester.pump();
    await tester.tap(find.byTooltip('Save task'));
    await tester.pumpAndSettle();

    expect(taskRepo.saved.single.title, 'MAD presentation');
    expect(taskRepo.saved.single.source, 'manual');
  });

  testWidgets('A task needs a title', (WidgetTester tester) async {
    final _MemoryTaskRepo taskRepo = _MemoryTaskRepo(upcoming: [], done: []);
    await _pumpTasks(tester, taskRepo);

    await tester.tap(find.text('Add task'));
    await tester.pumpAndSettle();
    // Nothing changed yet, so there is no Save button.
    expect(find.byTooltip('Save task'), findsNothing);

    // A room but no title: Save appears, but the title is required.
    await tester.enterText(find.byKey(const Key('taskLocation')), 'Lab 5');
    await tester.pump();
    await tester.tap(find.byTooltip('Save task'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a title.'), findsOneWidget);
    expect(taskRepo.saved, isEmpty);
  });
}

Future<void> _pumpTasks(WidgetTester tester, _MemoryTaskRepo taskRepo) async {
  final _MemorySettingsRepo settingsRepo = _MemorySettingsRepo();
  final _MemoryCourseRepo courseRepo = _MemoryCourseRepo(const [
    Course(
      id: 5,
      name: 'Mobile Application Development',
      shortName: 'MAD',
      creditHours: 3,
      color: 0xff123456,
    ),
  ]);
  final _FakeNotificationService notificationService = _FakeNotificationService(
    settingsRepo,
  );
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<TaskRepo>.value(value: taskRepo),
        Provider<CourseRepo>.value(value: courseRepo),
        Provider<SettingsRepo>.value(value: settingsRepo),
        Provider<ClassroomSyncCoordinator>.value(
          value: _FakeClassroomSyncCoordinator(
            settingsRepo: settingsRepo,
            courseRepo: courseRepo,
            taskRepo: taskRepo,
            notificationService: notificationService,
          ),
        ),
        Provider<NotificationService>.value(value: notificationService),
      ],
      child: const MaterialApp(home: TasksScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

class _MemoryTaskRepo extends TaskRepo {
  final List<Task> upcoming;
  final List<Task> done;
  final List<int> doneIds = [];
  final List<Task> saved = [];
  Set<String> newIds = {'work-1'};

  _MemoryTaskRepo({required this.upcoming, required this.done});

  @override
  Future<List<Task>> getTasks({
    required bool done,
    bool includeHidden = false,
  }) async => done ? this.done : [...upcoming, ...saved];

  @override
  Future<Set<String>> takeNewClassroomTaskIds() async {
    final Set<String> ids = newIds;
    newIds = {};
    return ids;
  }

  @override
  Future<void> setDone(int id, bool done) async {
    doneIds.add(id);
  }

  @override
  Future<int> saveTask(Task task) async {
    saved.add(task);
    return 99;
  }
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

  @override
  Future<void> rescheduleAll({DateTime? now}) async {}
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
  Future<ClassroomSyncReport> syncNow({DateTime? now}) async =>
      const ClassroomSyncReport();
}
