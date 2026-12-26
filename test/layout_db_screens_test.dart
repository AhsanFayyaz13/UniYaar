// Checks the screens that read the real SQLite database (Bus, Timetable,
// Days off, Bus import, Course detail tabs, Classroom, and the whole app)
// for overlapping text on a 320 dp phone. Uses a temporary on-disk
// database through sqflite_common_ffi, filled with long names.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:uniyaar/db/app_database.dart';
import 'package:uniyaar/repositories/library_repo.dart';
import 'package:uniyaar/repositories/focus_repo.dart';
import 'package:uniyaar/screens/focus/focus_screen.dart';
import 'package:uniyaar/screens/timetable/study_breaks_screen.dart';
import 'package:uniyaar/models/bus_departure.dart';
import 'package:uniyaar/models/bus_route.dart';
import 'package:uniyaar/models/class_slot.dart';
import 'package:uniyaar/models/classroom_item.dart';
import 'package:uniyaar/models/classroom_link.dart';
import 'package:uniyaar/models/course.dart';
import 'package:uniyaar/models/day_off.dart';
import 'package:uniyaar/models/task.dart';
import 'package:uniyaar/repositories/attendance_repo.dart';
import 'package:uniyaar/repositories/bus_route_repo.dart';
import 'package:uniyaar/repositories/classroom_repo.dart';
import 'package:uniyaar/repositories/course_repo.dart';
import 'package:uniyaar/repositories/marks_repo.dart';
import 'package:uniyaar/repositories/settings_repo.dart';
import 'package:uniyaar/repositories/task_repo.dart';
import 'package:uniyaar/repositories/timetable_editor_repo.dart';
import 'package:uniyaar/repositories/timetable_import_repo.dart';
import 'package:uniyaar/repositories/timetable_repo.dart';
import 'package:uniyaar/screens/bus/bus_import_screen.dart';
import 'package:uniyaar/screens/bus/bus_screen.dart';
import 'package:uniyaar/screens/classroom/classroom_screen.dart';
import 'package:uniyaar/screens/courses/course_detail_screen.dart';
import 'package:uniyaar/screens/courses/courses_screen.dart';
import 'package:uniyaar/screens/home_shell.dart';
import 'package:uniyaar/screens/timetable/days_off_screen.dart';
import 'package:uniyaar/screens/timetable/timetable_screen.dart';
import 'package:uniyaar/screens/today/today_screen.dart';
import 'package:uniyaar/services/bus_schedule_service.dart';
import 'package:uniyaar/services/classroom_service.dart';
import 'package:uniyaar/services/classroom_sync_coordinator.dart';
import 'package:uniyaar/services/notification_service.dart';
import 'package:uniyaar/utils/constants.dart';

import 'helpers/layout_check.dart';

const String longTeacher = 'Dr. Muhammad Abdul Rehman Siddiqui';
const String longRoom = 'Lab 6 (R134) New Academic Block';

/// The saved course, filled in by [_seedDatabase].
late Course savedCourse;

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    // The no-isolate factory works inside widget tests' fake clock.
    databaseFactory = databaseFactoryFfiNoIsolate;
    final Directory folder = Directory.systemTemp.createTempSync('uniyaar_');
    await databaseFactory.setDatabasesPath(folder.path);
  });

  setUp(() async {
    // A fresh database for every test.
    await AppDatabase.eraseAllData();
    await _seedDatabase();
  });

  tearDownAll(() async {
    await AppDatabase.close();
  });

  testWidgets('Courses filters by code and clears search', (tester) async {
    await tester.pumpWidget(
      _withRealRepos(testApp(1, Brightness.light, const CoursesScreen())),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'missing');
    await tester.pump();
    expect(find.text('No matching courses'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'cs363');
    await tester.pump();
    expect(find.text(savedCourse.displayName), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pump();
    expect(find.byTooltip('Clear search'), findsNothing);
  });

  testWidgets('Week preview groups slots by weekday', (tester) async {
    await tester.pumpWidget(
      _withRealRepos(testApp(1, Brightness.light, const TimetableScreen())),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    expect(find.text('Monday'), findsOneWidget);
    expect(find.text('Tuesday'), findsOneWidget);
  });

  testWidgets('Today shows the nearest deadline only once', (tester) async {
    await tester.pumpWidget(
      _withRealRepos(testApp(1, Brightness.light, const HomeShell())),
    );
    await tester.pumpAndSettle();
    expect(await _scrollUntilFound(tester, 'Assignment 3'), isTrue);
    expect(find.textContaining('Assignment 3'), findsOneWidget);
  });

  testWidgets('Today saves an overdue task, undoes it and updates Tasks', (
    tester,
  ) async {
    final TaskRepo repo = TaskRepo();
    final int id = await repo.saveTask(
      Task(
        kind: 'project',
        title: 'Lab report',
        dueAt: DateTime.now()
            .subtract(const Duration(hours: 1))
            .toIso8601String(),
      ),
    );
    await tester.pumpWidget(
      _withRealRepos(testApp(1, Brightness.light, const HomeShell())),
    );
    await tester.pumpAndSettle();
    expect(await _scrollUntilFound(tester, 'Lab report'), isTrue);
    final Finder done = find.byTooltip('Mark Lab report done');
    await tester.ensureVisible(done);
    await tester.tap(done);
    await tester.pumpAndSettle();
    expect((await repo.getTasks(done: true)).single.id, id);
    expect(find.text('Lab report'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(await repo.getTasks(done: true), isEmpty);
    expect(find.text('Lab report'), findsOneWidget);

    await tester.ensureVisible(done);
    await tester.tap(done);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, 'Tasks'));
    await tester.pumpAndSettle();
    expect(find.text('Lab report'), findsNothing);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Lab report'), findsOneWidget);
  });

  testWidgets('Today links straight to the weekly timetable', (tester) async {
    await tester.pumpWidget(
      _withRealRepos(testApp(1, Brightness.light, const TodayScreen())),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open timetable'));
    await tester.pumpAndSettle();
    expect(find.byType(TimetableScreen), findsOneWidget);
  });

  testWidgets(
    'Today changes from next to live to finished and opens the course',
    (tester) async {
      DateTime now = DateTime(2026, 12, 21, 13, 44);
      await tester.pumpWidget(
        _withRealRepos(
          testApp(1, Brightness.light, TodayScreen(now: () => now)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('in 1 min'), findsOneWidget);
      // The meter below the schedule also shows the course name.
      expect(find.textContaining(longRoom), findsOneWidget);
      expect(find.textContaining('19:30'), findsNothing);
      now = DateTime(2026, 12, 21, 13, 45);
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(find.text('In class'), findsOneWidget);
      expect(find.textContaining('19:30'), findsOneWidget);
      await tester.tap(find.text(savedCourse.displayName).first);
      await tester.pumpAndSettle();
      expect(find.byType(CourseDetailScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      now = DateTime(2026, 12, 21, 15, 35);
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(find.text('Finished'), findsOneWidget);
      expect(find.text('In class'), findsNothing);
    },
  );

  testWidgets(
    'Today lists an upcoming exam once, and stops old marks prompts',
    (tester) async {
      final DateTime now = DateTime(2026, 12, 25, 11);
      await TaskRepo().saveTask(
        Task(
          courseId: savedCourse.id,
          kind: 'mid',
          title: 'PDC mid',
          dueAt: '2026-10-27T16:00:00',
          source: sourceImport,
        ),
      );
      await TaskRepo().saveTask(
        const Task(
          kind: 'final',
          title: 'Lab exam',
          dueAt: '2026-12-26T14:00:00',
          location: 'Room 21',
        ),
      );
      tester.view.physicalSize = const Size(440, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _withRealRepos(
          testApp(1, Brightness.light, TodayScreen(now: () => now)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Lab exam'), findsOneWidget);
      expect(find.textContaining('Room 21'), findsOneWidget);
      expect(find.textContaining('PDC mid'), findsNothing);
      expect(find.text('Add marks'), findsNothing);
    },
  );

  final Map<String, Widget Function()> screens = {
    'Bus': () => const BusScreen(),
    'Bus import': () => const BusImportScreen(),
    'Timetable': () => const TimetableScreen(),
    'Course library': () =>
        CourseDetailScreen(course: savedCourse, initialTab: 5),
    'Focus': () => const FocusScreen(),
    'Free periods': () => const StudyBreaksScreen(),
    'Rooms': () => const RoomFinderScreen(),
    'Days off': () => const DaysOffScreen(),
    'Classroom': () => const ClassroomScreen(),
    'Course detail · Classes': () => CourseDetailScreen(course: savedCourse),
    'Course detail · Attendance': () =>
        CourseDetailScreen(course: savedCourse, initialTab: 1),
    'Course detail · Marks': () => CourseDetailScreen(
      course: savedCourse,
      initialTab: CourseDetailScreen.marksTab,
    ),
    'Course detail · Tasks': () =>
        CourseDetailScreen(course: savedCourse, initialTab: 3),
    'Course detail · Classroom': () =>
        CourseDetailScreen(course: savedCourse, initialTab: 4),
  };

  for (final double textScale in [1.0, 2.0]) {
    final String size = '${(textScale * 100).round()}%';
    for (final MapEntry<String, Widget Function()> screen in screens.entries) {
      testWidgets('${screen.key} fits a 320 dp phone at $size text', (
        WidgetTester tester,
      ) async {
        await withOverflowCheck(tester, textScale, () async {
          currentScreen = screen.key;
          await tester.pumpWidget(
            _withRealRepos(
              testApp(textScale, Brightness.light, screen.value()),
            ),
          );
          await tester.pumpAndSettle();
          // The fixture has weekday classes only. Check Monday even on weekends.
          if (screen.key == 'Timetable') {
            await tester.tap(find.text('Mon'));
            await tester.pumpAndSettle();
          }
          // The screen really loaded the seeded data, not an error.
          expect(find.textContaining("couldn't"), findsNothing);
          expect(find.textContaining('could not'), findsNothing);
          // Scroll down to it, as with large text it can be further down.
          expect(
            await _scrollUntilFound(tester, _expectedText[screen.key]!),
            isTrue,
            reason: '${screen.key} should show the saved data',
          );
          await scrollThrough(tester);
        });
      });
    }

    testWidgets('The whole app with real data fits at $size text', (
      WidgetTester tester,
    ) async {
      await withOverflowCheck(tester, textScale, () async {
        currentScreen = 'Today (real database)';
        await tester.pumpWidget(
          _withRealRepos(
            testApp(textScale, Brightness.dark, const HomeShell()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Today could not be loaded.'), findsNothing);
        expect(find.textContaining('Week'), findsWidgets);
        await scrollThrough(tester);
        for (final String tab in ['Courses', 'Tasks', 'Grades', 'More']) {
          currentScreen = '$tab (real database)';
          await tester.tap(find.widgetWithText(NavigationDestination, tab));
          await tester.pumpAndSettle();
          await scrollThrough(tester);
        }
      });
    });
  }
}

/// Drags the main list up step by step until [text] is on screen.
Future<bool> _scrollUntilFound(WidgetTester tester, String text) async {
  for (int step = 0; step < 15; step++) {
    if (find.textContaining(text).evaluate().isNotEmpty) {
      return true;
    }
    final Finder lists = find
        .byWidgetPredicate(
          (Widget widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        )
        .hitTestable();
    if (lists.evaluate().isEmpty) {
      return false;
    }
    await tester.drag(lists.first, const Offset(0, -200));
    await tester.pumpAndSettle();
  }
  return find.textContaining(text).evaluate().isNotEmpty;
}

/// Text from the seeded data that each screen should show.
const Map<String, String> _expectedText = {
  'Bus': 'Route 7',
  'Bus import': 'Import bus list',
  'Timetable': '13:45',
  'Days off': 'Quaid-e-Azam',
  'Classroom': 'Classroom',
  'Course library': 'Parallel computing past papers',
  'Rooms': 'Choose timetable',
  'Focus': 'Start focus',
  'Free periods': 'Next seven days',
  'Course detail · Classes': '13:45',
  'Course detail · Attendance': 'Attend',
  'Course detail · Marks': 'Sessional',
  'Course detail · Tasks': 'Assignment 3',
  'Course detail · Classroom': 'Missing',
};

/// Saves a course with a long name, two classes, a task, a day off and a
/// bus route with long stop names.
Future<void> _seedDatabase() async {
  // What the setup wizard saves on first run.
  await SettingsRepo().saveInitialSetup(
    semesterName: 'Fall 2026 (Semester 7)',
    semesterStart: '2026-09-14',
    semesterEnd: '2027-01-22',
    attendanceRule: 0.75,
    attendanceMode: attendanceModeAsk,
    attendanceStrict: true,
    rulesPreset: presetIiui,
    gradeScale: null,
    autoPresentSince: null,
  );
  final CourseRepo courseRepo = CourseRepo();
  final int courseId = await courseRepo.saveCourse(
    const Course(
      name: 'Parallel and Distributed Computing with Advanced Cloud Systems',
      code: 'CS363',
      creditHours: 3,
      instructor: longTeacher,
      room: longRoom,
      color: 0xFF4F46E5,
      source: sourceImport,
    ),
  );
  savedCourse = (await courseRepo.getCourse(courseId))!;
  await LibraryRepo().save(
    courseId: courseId,
    title: 'Parallel computing past papers and important exam questions',
    category: 'Past papers',
    semester: 'Fall 2025',
    content: 'OpenMP',
  );

  // A ticked Classroom class from a long university account, linked to the
  // course, with long coursework that is past due and not turned in.
  const String account = 'muhammad.ahsanfayyaz.bscs5007@student.iiu.edu.pk';
  await SettingsRepo().saveSettings({
    SettingsKeys.classroomConnected: '1',
    SettingsKeys.classroomAccounts: account,
  });
  final ClassroomRepo classroomRepo = ClassroomRepo();
  await classroomRepo.refreshCourses(const [
    ClassroomLink(
      classroomCourseId: 'pdc-class',
      classroomName: 'CS363 Parallel and Distributed Computing Fall 2026 BSCS',
      accountEmail: account,
    ),
  ]);
  await classroomRepo.saveCourseChoices(account, {'pdc-class': courseId});
  await classroomRepo.saveItems('pdc-class', 'work', [
    ClassroomItem(
      id: 'work-1',
      classroomCourseId: 'pdc-class',
      kind: 'work',
      title:
          'Assignment 2: Implement parallel merge sort with OpenMP and '
          'compare the speedup on four, eight and sixteen threads',
      dueAt: DateTime(2026, 10, 1, 23, 59).toIso8601String(),
      attachments: 'Assignment 2 instructions and marking rubric.pdf|https://drive.google.com/a',
      link: 'https://classroom.google.com/c/work-1',
    ),
  ]);

  final TimetableEditorRepo timetableRepo = TimetableEditorRepo();
  for (int weekday = 1; weekday <= 5; weekday++) {
    await timetableRepo.saveClassSlot(
      ClassSlot(
        courseId: courseId,
        weekday: weekday,
        startTime: '13:45',
        endTime: '15:35',
        room: longRoom,
        teacher: longTeacher,
        source: sourceImport,
      ),
    );
  }
  await timetableRepo.saveDayOff(
    const DayOff(
      date: '2026-12-25',
      reason: 'Quaid-e-Azam Day and Christmas public holiday',
    ),
  );

  await TaskRepo().saveTask(
    Task(
      courseId: courseId,
      kind: 'assignment',
      title:
          'Assignment 3: Implement a distributed matrix multiplication '
          'with MPI and write a short report',
      dueAt: DateTime.now().add(const Duration(days: 1)).toIso8601String(),
    ),
  );

  final BusRouteRepo busRepo = BusRouteRepo();
  await busRepo.saveRoute(
    const BusRoute(
      name: 'Route 7: Rawalpindi Saddar to H-10 Campus via Faizabad',
      myStop: 'Faizabad Interchange (Metro Station)',
    ),
    const [
      BusDeparture(
        routeId: 0,
        direction: 'to_campus',
        stop: 'Faizabad Interchange (Metro Station)',
        time: '12:30',
      ),
      BusDeparture(
        routeId: 0,
        direction: 'from_campus',
        stop: 'Faizabad Interchange (Metro Station)',
        time: '19:30',
      ),
    ],
  );
}

/// Real repositories on the test database; only the notification plugin
/// and Google sign-in are replaced, because they need a phone.
Widget _withRealRepos(Widget child) {
  final SettingsRepo settingsRepo = SettingsRepo();
  final CourseRepo courseRepo = CourseRepo();
  final TaskRepo taskRepo = TaskRepo();
  final TimetableEditorRepo editorRepo = TimetableEditorRepo();
  final TimetableRepo timetableRepo = TimetableRepo(settingsRepo: settingsRepo);
  final AttendanceRepo attendanceRepo = AttendanceRepo(
    settingsRepo: settingsRepo,
  );
  final BusRouteRepo busRepo = BusRouteRepo();
  final BusScheduleService busService = BusScheduleService(
    busRouteRepo: busRepo,
    timetableRepo: editorRepo,
    attendanceRepo: attendanceRepo,
  );
  final NotificationService notificationService = _NoNotifications(
    settingsRepo: settingsRepo,
    timetableRepo: timetableRepo,
    attendanceRepo: attendanceRepo,
    busScheduleService: busService,
    taskRepo: taskRepo,
  );
  final ClassroomRepo classroomRepo = ClassroomRepo();
  return MultiProvider(
    providers: [
      Provider<SettingsRepo>.value(value: settingsRepo),
      Provider<CourseRepo>.value(value: courseRepo),
      Provider<MarksRepo>.value(value: MarksRepo()),
      Provider<LibraryRepo>.value(value: LibraryRepo()),
      Provider<FocusRepo>.value(value: FocusRepo()),
      Provider<TaskRepo>.value(value: taskRepo),
      Provider<ClassroomRepo>.value(value: classroomRepo),
      Provider<TimetableEditorRepo>.value(value: editorRepo),
      Provider<TimetableImportRepo>.value(value: TimetableImportRepo()),
      Provider<TimetableRepo>.value(value: timetableRepo),
      Provider<AttendanceRepo>.value(value: attendanceRepo),
      Provider<BusRouteRepo>.value(value: busRepo),
      Provider<BusScheduleService>.value(value: busService),
      Provider<NotificationService>.value(value: notificationService),
      Provider<ClassroomService>.value(value: ClassroomService()),
      Provider<ClassroomSyncCoordinator>.value(
        value: _NoClassroomSync(
          classroomRepo: classroomRepo,
          courseRepo: courseRepo,
          settingsRepo: settingsRepo,
          taskRepo: taskRepo,
          notificationService: notificationService,
        ),
      ),
    ],
    child: child,
  );
}

/// The notification plugin needs a phone, so tests skip it.
class _NoNotifications extends NotificationService {
  _NoNotifications({
    required super.settingsRepo,
    required super.timetableRepo,
    required super.attendanceRepo,
    required super.busScheduleService,
    required super.taskRepo,
  });

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> notificationsEnabled() async => true;

  @override
  Future<void> rescheduleAll({DateTime? now}) async {}
}

/// Google sign-in needs a phone, so tests never sync.
class _NoClassroomSync extends ClassroomSyncCoordinator {
  _NoClassroomSync({
    required super.classroomRepo,
    required super.courseRepo,
    required super.settingsRepo,
    required super.taskRepo,
    required super.notificationService,
  }) : super(classroomService: ClassroomService());

  @override
  Future<bool> syncIfDue({DateTime? now, bool force = false}) async => false;
}
