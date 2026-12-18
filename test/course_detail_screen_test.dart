// Tests Course detail: the Classes · Attendance · Marks · Tasks tabs, changing
// an auto-present mark to Absent, and archiving the course (US-3, US-8, US-9, US-13).

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:uniyaar/logic/attendance.dart';
import 'package:uniyaar/models/attendance_record.dart';
import 'package:uniyaar/models/class_slot.dart';
import 'package:uniyaar/models/course.dart';
import 'package:uniyaar/models/task.dart';
import 'package:uniyaar/repositories/attendance_repo.dart';
import 'package:uniyaar/repositories/bus_route_repo.dart';
import 'package:uniyaar/repositories/course_repo.dart';
import 'package:uniyaar/repositories/marks_repo.dart';
import 'package:uniyaar/repositories/settings_repo.dart';
import 'package:uniyaar/repositories/task_repo.dart';
import 'package:uniyaar/repositories/timetable_editor_repo.dart';
import 'package:uniyaar/repositories/timetable_repo.dart';
import 'package:uniyaar/screens/courses/course_detail_screen.dart';
import 'package:uniyaar/services/bus_schedule_service.dart';
import 'package:uniyaar/services/notification_service.dart';

const Course _mad = Course(
  id: 5,
  name: 'Mobile Application Development',
  shortName: 'MAD',
  creditHours: 4,
  color: 0xff123456,
);

void main() {
  testWidgets('Attendance tab shows the meter and changes an auto mark', (
    WidgetTester tester,
  ) async {
    final _Fakes fakes = _Fakes();
    await _pumpDetail(tester, fakes);

    await tester.tap(find.text('Attendance'));
    await tester.pumpAndSettle();

    expect(find.text('Attended 3 of 4'), findsOneWidget);
    expect(find.text('auto'), findsOneWidget);

    await tester.tap(find.text('auto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Absent'));
    await tester.pumpAndSettle();

    expect(fakes.attendance.changes, {1: 'absent'});
  });

  testWidgets('Tasks tab lists this course\'s tasks', (
    WidgetTester tester,
  ) async {
    final _Fakes fakes = _Fakes();
    await _pumpDetail(tester, fakes);

    await tester.tap(find.text('Tasks'));
    await tester.pumpAndSettle();

    expect(find.text('MAD presentation'), findsOneWidget);
    expect(find.text('Add task for this course'), findsOneWidget);
  });

  testWidgets('Archive asks first, then archives the course', (
    WidgetTester tester,
  ) async {
    final _Fakes fakes = _Fakes();
    await _pumpDetail(tester, fakes);

    await tester.tap(find.byTooltip('Archive course'));
    await tester.pumpAndSettle();
    expect(find.text('Archive MAD?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Archive'));
    await tester.pumpAndSettle();

    expect(fakes.courses.archived, {5: true});
    expect(find.text('Open'), findsOneWidget); // back on the previous screen
  });
}

Future<void> _pumpDetail(WidgetTester tester, _Fakes fakes) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<CourseRepo>.value(value: fakes.courses),
        Provider<TimetableEditorRepo>.value(value: _EmptyTimetableEditorRepo()),
        Provider<AttendanceRepo>.value(value: fakes.attendance),
        Provider<MarksRepo>.value(value: MarksRepo()),
        Provider<TaskRepo>.value(value: _CourseTaskRepo()),
        Provider<NotificationService>.value(value: fakes.notifications),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (BuildContext context) =>
                    const CourseDetailScreen(course: _mad),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

class _Fakes {
  final SettingsRepo settings = SettingsRepo();
  final _MemoryCourseRepo courses = _MemoryCourseRepo();
  late final _MemoryAttendanceRepo attendance = _MemoryAttendanceRepo(settings);
  late final _FakeNotificationService notifications = _FakeNotificationService(
    settings,
  );
}

class _MemoryCourseRepo extends CourseRepo {
  final Map<int, bool> archived = {};

  @override
  Future<void> setArchived(int id, bool archived) async {
    this.archived[id] = archived;
  }
}

class _EmptyTimetableEditorRepo extends TimetableEditorRepo {
  @override
  Future<List<ClassSlot>> getClassSlots({int? courseId}) async => [];
}

class _MemoryAttendanceRepo extends AttendanceRepo {
  final Map<int, String> changes = {};

  _MemoryAttendanceRepo(SettingsRepo settings) : super(settingsRepo: settings);

  @override
  Future<List<CourseAttendance>> getCourseMeters() async => [
    CourseAttendance(
      course: _mad,
      meter: calculateAttendance(
        attended: 3,
        held: 4,
        threshold: 0.75,
        strict: true,
      ),
    ),
  ];

  @override
  Future<List<AttendanceRecord>> getRecordsForCourse(int courseId) async => [
    const AttendanceRecord(
      id: 1,
      courseId: 5,
      slotId: 1,
      date: '2026-12-17',
      status: 'present',
      source: 'auto',
    ),
  ];

  @override
  Future<void> updateRecordStatus(int id, String status) async {
    changes[id] = status;
  }
}

class _CourseTaskRepo extends TaskRepo {
  @override
  Future<List<Task>> getTasksForCourse(int courseId) async => const [
    Task(
      id: 1,
      courseId: 5,
      kind: 'presentation',
      title: 'MAD presentation',
      dueAt: '2026-12-20T10:00:00',
    ),
  ];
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
