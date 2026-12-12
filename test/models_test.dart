// Checks that every model survives toMap() -> fromMap() unchanged,
// using the snake_case column names from SPEC §7.

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/models/attendance_record.dart';
import 'package:uniyaar/models/bus_departure.dart';
import 'package:uniyaar/models/bus_route.dart';
import 'package:uniyaar/models/class_slot.dart';
import 'package:uniyaar/models/classroom_link.dart';
import 'package:uniyaar/models/component.dart';
import 'package:uniyaar/models/course.dart';
import 'package:uniyaar/models/day_off.dart';
import 'package:uniyaar/models/expense.dart';
import 'package:uniyaar/models/focus_session.dart';
import 'package:uniyaar/models/grade_row.dart';
import 'package:uniyaar/models/mark.dart';
import 'package:uniyaar/models/prev_semester.dart';
import 'package:uniyaar/models/task.dart';

void main() {
  test('Course round trip', () {
    const Course course = Course(
      id: 1,
      name: 'Parallel and Distributed Computing',
      shortName: 'PDC',
      code: 'CS363',
      creditHours: 3,
      color: 0xFF4F46E5,
      attendanceRule: 0.8,
      reminderMinutes: 15,
      source: 'import',
      archived: true,
    );
    final Map<String, Object?> map = course.toMap();
    expect(map['short_name'], 'PDC');
    expect(map['archived'], 1);
    expect(Course.fromMap(map).toMap(), map);
    expect(course.displayName, 'PDC');
  });

  test('ClassSlot round trip', () {
    const ClassSlot slot = ClassSlot(
      id: 3,
      courseId: 1,
      weekday: 1,
      startTime: '13:45',
      endTime: '15:35',
      room: 'R021',
      kind: 'lab',
    );
    expect(ClassSlot.fromMap(slot.toMap()).toMap(), slot.toMap());
  });

  test('AttendanceRecord round trip with a null slot (extra class)', () {
    const AttendanceRecord record = AttendanceRecord(
      courseId: 1,
      date: '2026-12-14',
      status: 'absent',
      source: 'notification',
    );
    final Map<String, Object?> map = record.toMap();
    expect(map['slot_id'], isNull);
    expect(AttendanceRecord.fromMap(map).toMap(), map);
  });

  test('Task round trip keeps booleans as 0/1', () {
    const Task task = Task(
      id: 7,
      courseId: 1,
      kind: 'mid',
      title: 'Mid: PDC',
      dueAt: '2026-10-27T16:00:00',
      endAt: '2026-10-27T17:30:00',
      done: true,
      remindTwoHours: false,
      source: 'import',
      externalId: 'exam:mid:CS363:2026-10-27:16:00',
    );
    final Map<String, Object?> map = task.toMap();
    expect(map['done'], 1);
    expect(map['remind_two_hours'], 0);
    expect(map['hidden'], 0);
    expect(Task.fromMap(map).toMap(), map);
  });

  test('Other models round trip', () {
    const DayOff dayOff = DayOff(date: '2026-12-25', reason: 'Quaid Day');
    expect(DayOff.fromMap(dayOff.toMap()).toMap(), dayOff.toMap());

    const Component component = Component(id: 2, courseId: 1, name: 'Mid', weight: 25, plannedTotal: 50, sort: 1);
    expect(Component.fromMap(component.toMap()).toMap(), component.toMap());

    const Mark mark = Mark(id: 1, componentId: 2, title: 'Mid', obtained: 38, total: 50, date: '2026-10-27');
    expect(Mark.fromMap(mark.toMap()).toMap(), mark.toMap());

    const ClassroomLink link = ClassroomLink(classroomCourseId: 'abc', classroomName: 'MAD F23', ignored: true);
    expect(ClassroomLink.fromMap(link.toMap()).toMap(), link.toMap());

    const PrevSemester prev = PrevSemester(id: 1, name: 'Fall 2025', gpa: 3.4, creditHours: 18);
    expect(PrevSemester.fromMap(prev.toMap()).toMap(), prev.toMap());

    const GradeRow grade = GradeRow(id: 1, letter: 'A', minPercent: 80, points: 4);
    expect(GradeRow.fromMap(grade.toMap()).toMap(), grade.toMap());

    const BusRoute route = BusRoute(id: 1, name: 'Route 3', myStop: 'Saddar');
    expect(BusRoute.fromMap(route.toMap()).toMap(), route.toMap());

    const Expense expense = Expense(id: 1, amount: 250, category: 'Food', date: '2026-12-14');
    expect(Expense.fromMap(expense.toMap()).toMap(), expense.toMap());

    const FocusSession focus = FocusSession(
      startedAt: '2026-12-14T10:00:00',
      plannedMinutes: 25,
      actualMinutes: 25,
      completed: true,
    );
    expect(FocusSession.fromMap(focus.toMap()).toMap(), focus.toMap());
  });

  test('BusDeparture weekday list', () {
    const BusDeparture departure = BusDeparture(
      routeId: 1,
      direction: 'to_campus',
      stop: 'Saddar',
      time: '12:30',
      weekdays: '1, 2,3',
    );
    expect(departure.weekdayList, [1, 2, 3]);
    expect(BusDeparture.fromMap(departure.toMap()).toMap(), departure.toMap());
  });

  test('SQLite numbers stored as int still read as double', () {
    final Course course = Course.fromMap({
      'id': 1,
      'name': 'MAD',
      'credit_hours': 3, // SQLite may return a REAL column as an int
      'color': 0xFF4F46E5,
      'source': 'manual',
      'archived': 0,
    });
    expect(course.creditHours, 3.0);
  });
}
