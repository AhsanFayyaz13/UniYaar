// Smoke test for the app shell (Phase 0): the 5 bottom tabs exist and switch.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:uniyaar/logic/attendance.dart';
import 'package:uniyaar/logic/bus_schedule.dart';
import 'package:uniyaar/logic/schedule.dart';
import 'package:uniyaar/models/attendance_record.dart';
import 'package:uniyaar/models/class_slot.dart';
import 'package:uniyaar/models/course.dart';
import 'package:uniyaar/repositories/attendance_repo.dart';
import 'package:uniyaar/repositories/bus_route_repo.dart';
import 'package:uniyaar/repositories/course_repo.dart';
import 'package:uniyaar/repositories/settings_repo.dart';
import 'package:uniyaar/repositories/timetable_editor_repo.dart';
import 'package:uniyaar/repositories/timetable_repo.dart';
import 'package:uniyaar/screens/home_shell.dart';
import 'package:uniyaar/services/bus_schedule_service.dart';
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
    final NotificationService notificationService = _FakeNotificationService(
      settingsRepo,
      timetableRepo,
      attendanceRepo,
      busScheduleService,
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<SettingsRepo>.value(value: settingsRepo),
          Provider<CourseRepo>.value(value: _FakeCourseRepo()),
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

    // Tap Grades: the Grades screen's message becomes visible.
    await tester.tap(find.widgetWithText(NavigationDestination, 'Grades'));
    await tester.pumpAndSettle();
    expect(
      find.text('Your marks, GPA and CGPA will show here.'),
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
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<SettingsRepo>.value(value: settingsRepo),
          Provider<CourseRepo>.value(value: _FakeCourseRepo()),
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
    expect(find.text('Short: attend the next 1'), findsOneWidget);
    expect(find.text('✓ Present (auto)'), findsOneWidget);
    expect(attendanceRepo.calls, containsAllInOrder(['materialize', 'meters']));
    expect(find.text('Present'), findsOneWidget);
    expect(find.text('Absent'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);

    await tester.ensureVisible(find.widgetWithText(TextButton, 'Absent'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Absent'));
    await tester.pumpAndSettle();
    expect(attendanceRepo.saved?.status, 'absent');
    expect(attendanceRepo.saved?.source, 'manual');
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

class _FakeCourseRepo extends CourseRepo {
  @override
  Future<List<Course>> getCourses() async => [];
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
  ) : super(
        settingsRepo: settingsRepo,
        timetableRepo: timetableRepo,
        attendanceRepo: attendanceRepo,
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
