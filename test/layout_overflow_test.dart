// Checks that no screen has overlapping or cut-off text (SPEC §11
// accessibility: "large fonts supported"). Every tab is opened on a small
// 320 dp phone, at normal and at 200% text size, in light and dark mode,
// with long course, teacher and task names. Any RenderFlex overflow (the
// yellow-and-black stripes) fails the test.

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:uniyaar/logic/attendance.dart';
import 'package:uniyaar/logic/bus_schedule.dart';
import 'package:uniyaar/logic/schedule.dart';
import 'package:uniyaar/models/attendance_record.dart';
import 'package:uniyaar/models/class_slot.dart';
import 'package:uniyaar/models/classroom_link.dart';
import 'package:uniyaar/models/component.dart';
import 'package:uniyaar/models/course.dart';
import 'package:uniyaar/models/grade_row.dart';
import 'package:uniyaar/models/mark.dart';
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
import 'package:uniyaar/repositories/timetable_import_repo.dart';
import 'package:uniyaar/screens/classroom/classroom_screen.dart';
import 'package:uniyaar/screens/courses/course_detail_screen.dart';
import 'package:uniyaar/screens/courses/course_form_screen.dart';
import 'package:uniyaar/screens/grades/what_do_i_need_screen.dart';
import 'package:uniyaar/screens/home_shell.dart';
import 'package:uniyaar/screens/settings/grading_scale_screen.dart';
import 'package:uniyaar/screens/settings/profile_screen.dart';
import 'package:uniyaar/screens/settings/settings_screen.dart';
import 'package:uniyaar/screens/setup/setup_wizard_screen.dart';
import 'package:uniyaar/screens/tasks/task_form_screen.dart';
import 'package:uniyaar/screens/timetable/timetable_import_screen.dart';
import 'package:uniyaar/services/bus_schedule_service.dart';
import 'package:uniyaar/services/classroom_service.dart';
import 'package:uniyaar/services/classroom_sync_coordinator.dart';
import 'package:uniyaar/services/notification_service.dart';
import 'package:uniyaar/utils/constants.dart';
import 'package:uniyaar/utils/theme.dart';

// Long names, so wrapping and ellipsis are really tested.
const Course longCourse = Course(
  id: 1,
  name: 'Parallel and Distributed Computing with Advanced Cloud Systems',
  code: 'CS363',
  creditHours: 3,
  instructor: 'Dr. Muhammad Abdul Rehman Siddiqui',
  room: 'Lab 6 (R134) New Academic Block',
  color: 0xFF4F46E5,
  source: sourceImport,
);
const Course withdrawnCourse = Course(
  id: 2,
  name: 'Theory of Automata and Formal Languages',
  shortName: 'TAFL',
  creditHours: 3,
  color: 0xFF16A34A,
  actualGrade: 'W',
);

const List<GradeRow> scale = [
  GradeRow(letter: 'A', minPercent: 80, points: 4),
  GradeRow(letter: 'B+', minPercent: 75, points: 3.5),
  GradeRow(letter: 'B', minPercent: 70, points: 3),
  GradeRow(letter: 'C+', minPercent: 65, points: 2.5),
  GradeRow(letter: 'C', minPercent: 60, points: 2),
  GradeRow(letter: 'D+', minPercent: 55, points: 1.5),
  GradeRow(letter: 'D', minPercent: 50, points: 1),
  GradeRow(letter: 'F', minPercent: 0, points: 0),
];

const List<Component> components = [
  Component(id: 1, courseId: 1, name: 'Sessional', weight: 25, sort: 0),
  Component(
    id: 2,
    courseId: 1,
    name: 'Mid',
    weight: 25,
    plannedTotal: 50,
    sort: 1,
  ),
  Component(
    id: 3,
    courseId: 1,
    name: 'Final',
    weight: 50,
    plannedTotal: 100,
    sort: 2,
  ),
];

const List<Mark> marks = [
  Mark(id: 1, componentId: 1, title: 'Quiz 1', obtained: 8, total: 10),
  Mark(id: 2, componentId: 2, title: 'Mid', obtained: 31, total: 50),
];

void main() {
  for (final double textScale in [1.0, 2.0]) {
    for (final Brightness brightness in Brightness.values) {
      testWidgets(
        'Every tab fits a 320 dp phone at ${(textScale * 100).round()}% '
        'text, ${brightness.name} mode',
        (WidgetTester tester) async {
          await _checkAllTabs(tester, textScale, brightness);
        },
      );
    }
  }

  // Screens opened from the tabs. Each is checked at 200% text.
  final Map<String, Widget> otherScreens = {
    'Settings': const SettingsScreen(),
    'Add task': const TaskFormScreen(),
    'Add course': const CourseFormScreen(),
    'Profile': const ProfileScreen(),
    'Grading scale': const GradingScaleScreen(),
    'Import': const TimetableImportScreen(),
    'Classroom': const ClassroomScreen(),
    'Course detail · Marks': const CourseDetailScreen(
      course: longCourse,
      initialTab: CourseDetailScreen.marksTab,
    ),
  };
  for (final MapEntry<String, Widget> screen in otherScreens.entries) {
    testWidgets('${screen.key} fits at 200% text on a 320 dp phone', (
      WidgetTester tester,
    ) async {
      await _withOverflowCheck(tester, 2.0, () async {
        _currentScreen = screen.key;
        await tester.pumpWidget(
          _withProviders(_app(2.0, Brightness.light, screen.value)),
        );
        await tester.pumpAndSettle();
        await _scrollThrough(tester);
      });
    });
  }

  testWidgets('Setup wizard fits at 200% text on a 320 dp phone', (
    WidgetTester tester,
  ) async {
    await _withOverflowCheck(tester, 2.0, () async {
      _currentScreen = 'Setup wizard';
      final _FakeSettingsRepo settingsRepo = _FakeSettingsRepo();
      await tester.pumpWidget(
        _withProviders(
          _app(
            2.0,
            Brightness.light,
            Builder(
              builder: (BuildContext context) => SetupWizardScreen(
                settingsRepo: settingsRepo,
                notificationService: context.read<NotificationService>(),
                onComplete: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _scrollThrough(tester);
    });
  });

  testWidgets('What do I need? fits at 200% text on a 320 dp phone', (
    WidgetTester tester,
  ) async {
    await _withOverflowCheck(tester, 2.0, () async {
      _currentScreen = 'What do I need?';
      await tester.pumpWidget(
        _app(
          2.0,
          Brightness.light,
          const WhatDoINeedScreen(
            courseName: 'Parallel and Distributed Computing with Advanced Cloud Systems',
            components: components,
            marks: marks,
            scale: scale,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _scrollThrough(tester);
    });
  });
}

/// The screen being checked, so a failure says where the overflow was.
String _currentScreen = '';

/// Opens each tab (and the Done tab on Tasks) and scrolls to the bottom.
Future<void> _checkAllTabs(
  WidgetTester tester,
  double textScale,
  Brightness brightness,
) async {
  await _withOverflowCheck(tester, textScale, () async {
    await tester.pumpWidget(
      _withProviders(_app(textScale, brightness, const HomeShell())),
    );
    _currentScreen = 'Today';
    await tester.pumpAndSettle();
    await _scrollThrough(tester);

    for (final String tab in ['Courses', 'Tasks', 'Grades', 'More']) {
      _currentScreen = tab;
      await tester.tap(find.widgetWithText(NavigationDestination, tab));
      await tester.pumpAndSettle();
      await _scrollThrough(tester);
      if (tab == 'Tasks') {
        _currentScreen = 'Tasks · Done';
        await tester.tap(find.widgetWithText(Tab, 'Done'));
        await tester.pumpAndSettle();
        await _scrollThrough(tester);
      }
    }
  });
}

/// Runs [body] on a 320 × 640 dp screen and fails if anything overflowed.
Future<void> _withOverflowCheck(
  WidgetTester tester,
  double textScale,
  Future<void> Function() body,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 640);
  addTearDown(tester.view.reset);

  final List<String> overflows = [];
  final FlutterExceptionHandler? previous = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    final String message = details.exceptionAsString();
    if (message.contains('overflowed') || message.contains('consumes')) {
      // Say which screen and widget overflowed, to make fixing it quick.
      overflows.add(
        '[$_currentScreen] '
        '$message\n${details.informationCollector?.call().join('\n')}',
      );
    } else {
      previous?.call(details);
    }
  };
  try {
    await body();
  } finally {
    FlutterError.onError = previous;
  }
  expect(overflows, isEmpty, reason: overflows.join('\n\n'));
}

/// Drags the main vertical list up a few times so every card gets built.
Future<void> _scrollThrough(WidgetTester tester) async {
  for (int step = 0; step < 12; step++) {
    final Finder lists = find.byWidgetPredicate(
      (Widget widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    );
    if (lists.hitTestable().evaluate().isEmpty) {
      return;
    }
    await tester.drag(lists.hitTestable().first, const Offset(0, -250));
    await tester.pumpAndSettle();
  }
}

Widget _app(double textScale, Brightness brightness, Widget home) {
  return MaterialApp(
    theme: buildAppTheme(),
    darkTheme: buildDarkAppTheme(),
    themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
    builder: (BuildContext context, Widget? child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: home,
  );
}

Widget _withProviders(Widget child) {
  final _FakeSettingsRepo settingsRepo = _FakeSettingsRepo();
  final _FakeTimetableRepo timetableRepo = _FakeTimetableRepo(settingsRepo);
  final _FakeAttendanceRepo attendanceRepo = _FakeAttendanceRepo(settingsRepo);
  final _FakeBusScheduleService busService = _FakeBusScheduleService(
    attendanceRepo: attendanceRepo,
  );
  final _FakeCourseRepo courseRepo = _FakeCourseRepo();
  final _FakeTaskRepo taskRepo = _FakeTaskRepo();
  final NotificationService notificationService = _FakeNotificationService(
    settingsRepo,
    timetableRepo,
    attendanceRepo,
    busService,
    taskRepo,
  );
  return MultiProvider(
    providers: [
      Provider<SettingsRepo>.value(value: settingsRepo),
      Provider<CourseRepo>.value(value: courseRepo),
      Provider<MarksRepo>.value(value: _FakeMarksRepo()),
      Provider<TaskRepo>.value(value: taskRepo),
      Provider<ClassroomSyncCoordinator>.value(
        value: _FakeClassroomSyncCoordinator(
          settingsRepo: settingsRepo,
          courseRepo: courseRepo,
          taskRepo: taskRepo,
          notificationService: notificationService,
        ),
      ),
      Provider<TimetableEditorRepo>.value(value: _FakeTimetableEditorRepo()),
      Provider<TimetableImportRepo>.value(value: TimetableImportRepo()),
      Provider<ClassroomRepo>.value(value: _FakeClassroomRepo()),
      Provider<BusRouteRepo>.value(value: BusRouteRepo()),
      Provider<TimetableRepo>.value(value: timetableRepo),
      Provider<AttendanceRepo>.value(value: attendanceRepo),
      Provider<BusScheduleService>.value(value: busService),
      Provider<NotificationService>.value(value: notificationService),
    ],
    child: child,
  );
}

/// A class today, [startMinutes] after midnight, lasting [length] minutes.
ScheduledClass _classAt(
  int slotId,
  Course course,
  int startMinutes,
  int length, {
  AttendanceRecord? attendance,
}) {
  final DateTime now = DateTime.now();
  final DateTime date = DateTime(now.year, now.month, now.day);
  final DateTime start = date.add(Duration(minutes: startMinutes));
  final DateTime end = start.add(Duration(minutes: length));
  String hhmm(DateTime time) =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';
  return ScheduledClass(
    course: course,
    occurrence: ClassOccurrence(
      slot: ClassSlot(
        id: slotId,
        courseId: course.id!,
        weekday: date.weekday,
        startTime: hhmm(start),
        endTime: hhmm(end),
        room: 'Lab 6 (R134) New Academic Block',
        teacher: 'Dr. Muhammad Abdul Rehman Siddiqui',
        source: sourceImport,
      ),
      date: date,
      startsAt: start,
      endsAt: end,
    ),
    attendance: attendance,
  );
}

Task _task(int id, String kind, Duration dueIn, {bool done = false}) {
  return Task(
    id: id,
    courseId: 1,
    kind: kind,
    title:
        'Assignment 3: Implement a distributed matrix multiplication '
        'with MPI and write a short report',
    dueAt: DateTime.now().add(dueIn).toIso8601String(),
    source: sourceClassroom,
    externalId: 'work-$id',
    done: done,
  );
}

class _FakeSettingsRepo extends SettingsRepo {
  @override
  Future<Map<String, String>> getAll() async => {
    SettingsKeys.studentName: 'Ayesha Siddiqa Rehman Chaudhry',
    SettingsKeys.semesterName: 'Fall 2026 (Semester 7)',
    SettingsKeys.semesterStart: '2026-09-14',
    SettingsKeys.semesterEnd: '2027-01-22',
    SettingsKeys.attendanceRule: '0.75',
    SettingsKeys.attendanceStrict: '1',
    SettingsKeys.attendanceMode: attendanceModeAsk,
    SettingsKeys.reminderMinutes: '10',
    SettingsKeys.preciseReminders: '0',
  };

  @override
  Future<String?> getString(String key) async => null;

  @override
  Future<bool> getBool(String key, {bool defaultValue = false}) async =>
      defaultValue;
}

class _FakeClassroomRepo extends ClassroomRepo {
  @override
  Future<List<ClassroomLink>> getLinks() async => [];
}

class _FakeTimetableEditorRepo extends TimetableEditorRepo {
  @override
  Future<List<ClassSlot>> getClassSlots({int? courseId}) async => [
    _classAt(1, longCourse, 8 * 60 + 30, 110).occurrence.slot,
  ];
}

class _FakeTimetableRepo extends TimetableRepo {
  _FakeTimetableRepo(SettingsRepo settingsRepo)
    : super(settingsRepo: settingsRepo);

  @override
  Future<DaySchedule> getDaySchedule(DateTime day) async {
    final int nowMinutes = day.hour * 60 + day.minute;
    return DaySchedule(
      semesterStart: DateTime(2026, 9, 14),
      semesterEnd: DateTime(2027, 1, 22),
      classes: [
        _classAt(
          1,
          longCourse,
          0,
          55,
          attendance: const AttendanceRecord(
            courseId: 1,
            slotId: 1,
            date: '2026-12-18',
            status: 'present',
            source: 'auto',
          ),
        ),
        _classAt(2, withdrawnCourse, nowMinutes + 30, 110),
      ],
    );
  }
}

class _FakeAttendanceRepo extends AttendanceRepo {
  _FakeAttendanceRepo(SettingsRepo settingsRepo)
    : super(settingsRepo: settingsRepo);

  @override
  Future<int> materializeAutoPresent(DateTime now) async => 0;

  @override
  Future<List<CourseAttendance>> getCourseMeters() async => [
    CourseAttendance(
      course: longCourse,
      meter: calculateAttendance(
        attended: 19,
        held: 26,
        threshold: 0.75,
        strict: true,
      ),
    ),
    CourseAttendance(
      course: withdrawnCourse,
      meter: calculateAttendance(
        attended: 22,
        held: 24,
        threshold: 0.75,
        strict: true,
      ),
    ),
  ];
}

class _FakeCourseRepo extends CourseRepo {
  @override
  Future<List<Course>> getCourses() async => [longCourse, withdrawnCourse];

  @override
  Future<List<Course>> getArchivedCourses() async => [];
}

class _FakeMarksRepo extends MarksRepo {
  @override
  Future<List<Component>> getComponents(int courseId) async =>
      courseId == 1 ? components : [];

  @override
  Future<void> ensureDefaultComponents(int courseId) async {}

  @override
  Future<List<Mark>> getMarksForCourse(int courseId) async =>
      courseId == 1 ? marks : [];

  @override
  Future<List<GradeRow>> getGradeScale() async => scale;

  @override
  Future<List<PrevSemester>> getPrevSemesters() async => const [
    PrevSemester(
      id: 1,
      name: 'Fall 2025 (Semester 5)',
      gpa: 3.2,
      creditHours: 18,
    ),
  ];
}

class _FakeTaskRepo extends TaskRepo {
  @override
  Future<List<Task>> getTasks({
    required bool done,
    bool includeHidden = false,
  }) async {
    if (done) {
      return [_task(10, 'quiz', const Duration(days: -2), done: true)];
    }
    return [
      _task(11, 'assignment', const Duration(hours: -3)),
      _task(12, 'project', const Duration(days: 1)),
      _task(13, 'presentation', const Duration(days: 9)),
    ];
  }

  @override
  Future<List<Task>> getDueWithin(DateTime start, DateTime end) async => [
    _task(12, 'assignment', const Duration(minutes: 40)),
    _task(14, 'project', const Duration(days: 1)),
  ];

  @override
  Future<List<Task>> getExamTasks() async => [
    _task(20, 'mid', const Duration(days: 5)),
  ];

  @override
  Future<Set<String>> takeNewClassroomTaskIds() async => {'work-12'};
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
         classroomRepo: ClassroomRepo(),
       );

  @override
  Future<bool> syncIfDue({DateTime? now, bool force = false}) async => false;
}
