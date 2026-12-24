// Smoke test for the app shell (Phase 0): the 5 bottom tabs exist and switch.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:uniyaar/logic/attendance.dart';
import 'package:uniyaar/logic/bus_schedule.dart';
import 'package:uniyaar/logic/schedule.dart';
import 'package:uniyaar/models/attendance_record.dart';
import 'package:uniyaar/models/class_slot.dart';
import 'package:uniyaar/models/classroom_item.dart';
import 'package:uniyaar/models/course.dart';
import 'package:uniyaar/models/grade_row.dart';
import 'package:uniyaar/models/prev_semester.dart';
import 'package:uniyaar/models/task.dart';
import 'package:uniyaar/repositories/attendance_repo.dart';
import 'package:uniyaar/repositories/bus_route_repo.dart';
import 'package:uniyaar/repositories/classroom_repo.dart';
import 'package:uniyaar/repositories/course_repo.dart';
import 'package:uniyaar/repositories/marks_repo.dart';
import 'package:uniyaar/repositories/settings_repo.dart';
import 'package:uniyaar/repositories/task_repo.dart';
import 'package:uniyaar/repositories/timetable_editor_repo.dart';
import 'package:uniyaar/repositories/timetable_repo.dart';
import 'package:uniyaar/screens/home_shell.dart';
import 'package:uniyaar/services/bus_schedule_service.dart';
import 'package:uniyaar/services/classroom_service.dart';
import 'package:uniyaar/services/classroom_sync_coordinator.dart';
import 'package:uniyaar/services/notification_service.dart';
import 'package:uniyaar/utils/theme.dart';

void main() {
  testWidgets('Home shell shows the 5 tabs and switches between them', (
    WidgetTester tester,
  ) async {
    final SettingsRepo settingsRepo = SettingsRepo();
    final _FakeTimetableRepo timetableRepo = _FakeTimetableRepo(settingsRepo);
    final _FakeAttendanceRepo attendanceRepo = _FakeAttendanceRepo(
      settingsRepo,
    );
    final _FakeBusScheduleService busScheduleService = _FakeBusScheduleService(
      attendanceRepo: attendanceRepo,
    );
    final _FakeCourseRepo courseRepo = _FakeCourseRepo();
    final _FakeTaskRepo taskRepo = _FakeTaskRepo();
    final NotificationService notificationService = _FakeNotificationService(
      settingsRepo,
      timetableRepo,
      attendanceRepo,
      busScheduleService,
      taskRepo,
    );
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
          Provider<SettingsRepo>.value(value: settingsRepo),
          Provider<CourseRepo>.value(value: courseRepo),
          Provider<MarksRepo>.value(value: _EmptyMarksRepo()),
          Provider<TaskRepo>.value(value: taskRepo),
          Provider<ClassroomSyncCoordinator>.value(value: syncCoordinator),
          Provider<TimetableEditorRepo>.value(value: TimetableEditorRepo()),
          Provider<TimetableRepo>.value(value: timetableRepo),
          Provider<AttendanceRepo>.value(value: attendanceRepo),
          Provider<BusScheduleService>.value(value: busScheduleService),
          Provider<NotificationService>.value(value: notificationService),
        ],
        child: MaterialApp(theme: buildAppTheme(), home: const HomeShell()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('No classes scheduled today.'), findsOneWidget);
    expect(find.text('Bus for today'), findsOneWidget);
    for (final String label in [
      'Today',
      'Courses',
      'Tasks',
      'Grades',
      'More',
    ]) {
      expect(find.widgetWithText(NavigationDestination, label), findsOneWidget);
    }

    // Tap Grades: with no courses, the Grades screen's empty message shows.
    await tester.tap(find.widgetWithText(NavigationDestination, 'Grades'));
    await tester.pumpAndSettle();
    expect(
      find.text('Add courses and marks to see your GPA and CGPA.'),
      findsOneWidget,
    );
  });

  testWidgets('Today shows the meter and saves a manual attendance action', (
    WidgetTester tester,
  ) async {
    final SettingsRepo settingsRepo = SettingsRepo();
    final _FakeTimetableRepo timetableRepo = _FakeTimetableRepo(settingsRepo);
    final _FakeAttendanceRepo attendanceRepo = _FakeAttendanceRepo(
      settingsRepo,
    );
    final _FakeBusScheduleService busScheduleService = _FakeBusScheduleService(
      attendanceRepo: attendanceRepo,
    );
    final Course course = const Course(
      id: 7,
      name: 'Parallel and Distributed Computing',
      shortName: 'PDC',
      creditHours: 3,
      color: 0xFF4F46E5,
    );
    final _FakeCourseRepo courseRepo = _FakeCourseRepo()..courses = [course];
    final _FakeTaskRepo taskRepo = _FakeTaskRepo()
      ..dueTasks = [
        Task(
          id: 21,
          courseId: 7,
          kind: 'assignment',
          title: 'PDC Assignment',
          dueAt: DateTime.now().add(const Duration(days: 1)).toIso8601String(),
          source: 'classroom',
          externalId: 'work-21',
        ),
      ];
    final DateTime now = DateTime.now();
    final DateTime date = DateTime(now.year, now.month, now.day);
    final ClassSlot slot = ClassSlot(
      id: 12,
      courseId: 7,
      weekday: date.weekday,
      startTime: '13:45',
      endTime: '14:40',
      source: 'import',
    );
    timetableRepo.classes = [
      ScheduledClass(
        course: course,
        occurrence: ClassOccurrence(
          slot: slot,
          date: date,
          startsAt: date.add(const Duration(hours: 13, minutes: 45)),
          endsAt: date.add(const Duration(hours: 14, minutes: 40)),
        ),
        attendance: AttendanceRecord(
          courseId: 7,
          slotId: 12,
          date:
              '${date.year.toString().padLeft(4, '0')}-'
              '${date.month.toString().padLeft(2, '0')}-'
              '${date.day.toString().padLeft(2, '0')}',
          status: 'present',
          source: 'auto',
        ),
      ),
    ];
    attendanceRepo.meters = [
      CourseAttendance(
        course: course,
        meter: calculateAttendance(
          attended: 3,
          held: 4,
          threshold: 0.75,
          strict: true,
        ),
      ),
    ];
    final NotificationService notificationService = _FakeNotificationService(
      settingsRepo,
      timetableRepo,
      attendanceRepo,
      busScheduleService,
      taskRepo,
    );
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
          Provider<SettingsRepo>.value(value: settingsRepo),
          Provider<CourseRepo>.value(value: courseRepo),
          Provider<MarksRepo>.value(value: _EmptyMarksRepo()),
          Provider<TaskRepo>.value(value: taskRepo),
          Provider<ClassroomSyncCoordinator>.value(value: syncCoordinator),
          Provider<TimetableEditorRepo>.value(value: TimetableEditorRepo()),
          Provider<TimetableRepo>.value(value: timetableRepo),
          Provider<AttendanceRepo>.value(value: attendanceRepo),
          Provider<BusScheduleService>.value(value: busScheduleService),
          Provider<NotificationService>.value(value: notificationService),
        ],
        child: MaterialApp(theme: buildAppTheme(), home: const HomeShell()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('75.0%'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('75.0%'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('PDC Assignment'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('PDC Assignment'), findsOneWidget);
    expect(find.text('Classroom'), findsOneWidget);
    expect(find.textContaining('PDC · assignment'), findsOneWidget);
    expect(find.text('Short: attend the next 1'), findsOneWidget);
    // Today's classes are above the tasks, so scroll back up to them.
    await tester.scrollUntilVisible(
      find.text('Present (auto)'),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    // A marked class shows its answer instead of the three buttons.
    expect(find.text('Present (auto)'), findsOneWidget);
    expect(attendanceRepo.calls, containsAllInOrder(['materialize', 'meters']));
    expect(find.byType(SegmentedButton<String>), findsNothing);

    // Change shows the buttons again to fix a mistake.
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    expect(find.text('Present'), findsOneWidget);
    expect(find.text('Absent'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);

    // The saved status (present) is shown selected in the segmented button.
    final SegmentedButton<String> buttons = tester.widget(
      find.byType(SegmentedButton<String>),
    );
    expect(buttons.selected, {'present'});

    await tester.ensureVisible(find.text('Absent'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Absent'));
    await tester.pumpAndSettle();
    expect(attendanceRepo.saved?.status, 'absent');
    expect(attendanceRepo.saved?.source, 'manual');
  });

  testWidgets('Today suggests marking a class cancelled from Classroom', (
    WidgetTester tester,
  ) async {
    final SettingsRepo settingsRepo = SettingsRepo();
    final _FakeTimetableRepo timetableRepo = _FakeTimetableRepo(settingsRepo);
    final _FakeAttendanceRepo attendanceRepo = _FakeAttendanceRepo(
      settingsRepo,
    );
    final _FakeBusScheduleService busScheduleService = _FakeBusScheduleService(
      attendanceRepo: attendanceRepo,
    );
    const Course course = Course(
      id: 7,
      name: 'Mobile App Development',
      shortName: 'MAD',
      creditHours: 3,
      color: 0xFF4F46E5,
    );
    final _FakeCourseRepo courseRepo = _FakeCourseRepo()..courses = [course];
    final _FakeTaskRepo taskRepo = _FakeTaskRepo();
    final DateTime now = DateTime.now();
    final DateTime date = DateTime(now.year, now.month, now.day);
    timetableRepo.classes = [
      ScheduledClass(
        course: course,
        occurrence: ClassOccurrence(
          slot: ClassSlot(
            id: 12,
            courseId: 7,
            weekday: date.weekday,
            startTime: '13:45',
            endTime: '14:40',
          ),
          date: date,
          startsAt: date.add(const Duration(hours: 13, minutes: 45)),
          endsAt: date.add(const Duration(hours: 14, minutes: 40)),
        ),
      ),
    ];
    final NotificationService notificationService = _FakeNotificationService(
      settingsRepo,
      timetableRepo,
      attendanceRepo,
      busScheduleService,
      taskRepo,
    );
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
          Provider<SettingsRepo>.value(value: settingsRepo),
          Provider<CourseRepo>.value(value: courseRepo),
          Provider<MarksRepo>.value(value: _EmptyMarksRepo()),
          Provider<TaskRepo>.value(value: taskRepo),
          Provider<ClassroomSyncCoordinator>.value(value: syncCoordinator),
          Provider<ClassroomRepo>.value(value: _AnnouncementsRepo()),
          Provider<TimetableEditorRepo>.value(value: TimetableEditorRepo()),
          Provider<TimetableRepo>.value(value: timetableRepo),
          Provider<AttendanceRepo>.value(value: attendanceRepo),
          Provider<BusScheduleService>.value(value: busScheduleService),
          Provider<NotificationService>.value(value: notificationService),
        ],
        child: MaterialApp(theme: buildAppTheme(), home: const HomeShell()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text("Mark today's MAD class as cancelled?"), findsOneWidget);
    expect(find.text('Classroom: No class today, sorry.'), findsOneWidget);
    await tester.tap(find.text('Mark cancelled'));
    await tester.pumpAndSettle();
    expect(attendanceRepo.saved?.status, 'cancelled');
  });

  testWidgets('Today keeps local tasks visible when Classroom sync fails', (
    WidgetTester tester,
  ) async {
    final SettingsRepo settingsRepo = SettingsRepo();
    final _FakeTimetableRepo timetableRepo = _FakeTimetableRepo(settingsRepo);
    final _FakeAttendanceRepo attendanceRepo = _FakeAttendanceRepo(
      settingsRepo,
    );
    final _FakeBusScheduleService busScheduleService = _FakeBusScheduleService(
      attendanceRepo: attendanceRepo,
    );
    final _FakeCourseRepo courseRepo = _FakeCourseRepo();
    final _FakeTaskRepo taskRepo = _FakeTaskRepo()
      ..dueTasks = [
        Task(
          id: 22,
          kind: 'assignment',
          title: 'Saved Classroom task',
          dueAt: DateTime.now().add(const Duration(days: 1)).toIso8601String(),
          source: 'classroom',
          externalId: 'work-22',
        ),
      ]
      ..dueTasks.add(
        Task(
          id: 23,
          kind: 'project',
          title: 'Final project report',
          dueAt: DateTime.now().add(const Duration(days: 5)).toIso8601String(),
        ),
      );
    final NotificationService notificationService = _FakeNotificationService(
      settingsRepo,
      timetableRepo,
      attendanceRepo,
      busScheduleService,
      taskRepo,
    );
    final ClassroomSyncCoordinator syncCoordinator =
        _FakeClassroomSyncCoordinator(
          settingsRepo: settingsRepo,
          courseRepo: courseRepo,
          taskRepo: taskRepo,
          notificationService: notificationService,
          syncError: StateError('Google session expired'),
        );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<SettingsRepo>.value(value: settingsRepo),
          Provider<CourseRepo>.value(value: courseRepo),
          Provider<MarksRepo>.value(value: _EmptyMarksRepo()),
          Provider<TaskRepo>.value(value: taskRepo),
          Provider<ClassroomSyncCoordinator>.value(value: syncCoordinator),
          Provider<TimetableEditorRepo>.value(value: TimetableEditorRepo()),
          Provider<TimetableRepo>.value(value: timetableRepo),
          Provider<AttendanceRepo>.value(value: attendanceRepo),
          Provider<BusScheduleService>.value(value: busScheduleService),
          Provider<NotificationService>.value(value: notificationService),
        ],
        child: MaterialApp(theme: buildAppTheme(), home: const HomeShell()),
      ),
    );
    await tester.pumpAndSettle();

    // The automatic sync is silent: no error card on Today.
    expect(find.text('Classroom could not sync'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Saved Classroom task'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Saved Classroom task'), findsOneWidget);
    expect(find.byTooltip('Mark Saved Classroom task done'), findsNothing);
    expect(find.textContaining('Final project report'), findsNothing);

    // With nothing due in three days the next deadline still appears.
    taskRepo.dueTasks.removeAt(0);
    await tester.tap(find.byTooltip('Refresh today and reminders'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Next due in 5 days · Final project report'),
      findsOneWidget,
    );
  });
}

class _FakeTimetableRepo extends TimetableRepo {
  _FakeTimetableRepo(SettingsRepo settingsRepo)
    : super(settingsRepo: settingsRepo);

  List<ScheduledClass> classes = [];

  @override
  Future<DaySchedule> getDaySchedule(DateTime day) async {
    return DaySchedule(
      semesterStart: DateTime(2026, 9, 14),
      semesterEnd: DateTime(2027, 1, 22),
      classes: classes,
    );
  }
}

class _EmptyMarksRepo extends MarksRepo {
  @override
  Future<List<GradeRow>> getGradeScale() async => [];

  @override
  Future<List<PrevSemester>> getPrevSemesters() async => [];
}

class _FakeCourseRepo extends CourseRepo {
  List<Course> courses = [];

  @override
  Future<List<Course>> getCourses() async => courses;
}

class _FakeTaskRepo extends TaskRepo {
  List<Task> dueTasks = [];

  @override
  Future<List<Task>> getTasks({
    required bool done,
    bool includeHidden = false,
  }) async => done ? [] : List.of(dueTasks);
}

class _FakeBusScheduleService extends BusScheduleService {
  _FakeBusScheduleService({required super.attendanceRepo})
    : super(busRouteRepo: BusRouteRepo(), timetableRepo: TimetableEditorRepo());

  @override
  Future<List<BusDayPlan>> loadWeek(DateTime now) async => [];
}

class _FakeNotificationService extends NotificationService {
  _FakeNotificationService(
    SettingsRepo settingsRepo,
    TimetableRepo timetableRepo,
    AttendanceRepo attendanceRepo,
    BusScheduleService busScheduleService,
    TaskRepo taskRepo,
  ) : super(
        settingsRepo: settingsRepo,
        timetableRepo: timetableRepo,
        attendanceRepo: attendanceRepo,
        taskRepo: taskRepo,
        busScheduleService: busScheduleService,
      );

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> notificationsEnabled() async => true;

  @override
  Future<bool> requestNotificationPermission() async => true;

  @override
  Future<void> rescheduleAll({DateTime? now}) async {}
}

class _FakeClassroomSyncCoordinator extends ClassroomSyncCoordinator {
  final Object? syncError;

  _FakeClassroomSyncCoordinator({
    required super.settingsRepo,
    required super.courseRepo,
    required super.taskRepo,
    required super.notificationService,
    this.syncError,
  }) : super(
         classroomService: ClassroomService(),
         classroomRepo: ClassroomRepo(),
       );

  @override
  Future<bool> syncIfDue({DateTime? now, bool force = false}) async {
    final Object? error = syncError;
    if (error != null) {
      throw error;
    }
    return false;
  }
}

class _FakeAttendanceRepo extends AttendanceRepo {
  _FakeAttendanceRepo(SettingsRepo settingsRepo)
    : super(settingsRepo: settingsRepo);

  List<CourseAttendance> meters = [];
  AttendanceRecord? saved;
  final List<String> calls = [];

  @override
  Future<int> materializeAutoPresent(DateTime now) async {
    calls.add('materialize');
    return 0;
  }

  @override
  Future<List<CourseAttendance>> getCourseMeters() async {
    calls.add('meters');
    return meters;
  }

  @override
  Future<List<AttendanceRecord>> getRecords({
    required DateTime rangeStart,
    required DateTime rangeEnd,
  }) async => [];

  @override
  Future<void> markOccurrence({
    required int courseId,
    required int slotId,
    required DateTime date,
    required String status,
    String source = 'manual',
  }) async {
    saved = AttendanceRecord(
      courseId: courseId,
      slotId: slotId,
      date:
          '${date.year.toString().padLeft(4, '0')}-'
          '${date.month.toString().padLeft(2, '0')}-'
          '${date.day.toString().padLeft(2, '0')}',
      status: status,
      source: source,
    );
  }
}

/// Today's Classroom announcements: MAD (course 7) says there's no class.
class _AnnouncementsRepo extends ClassroomRepo {
  @override
  Future<Map<int, List<ClassroomItem>>> getAnnouncementsOn(
    DateTime day,
  ) async => {
    7: [
      const ClassroomItem(
        id: 'a1',
        classroomCourseId: 'mad',
        kind: 'announcement',
        title: 'No class today, sorry.',
        description: 'No class today, sorry.',
      ),
    ],
  };
}
