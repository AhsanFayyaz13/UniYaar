// Tests attendance meter calculations against SPEC §6.1.

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/attendance.dart';
import 'package:uniyaar/models/attendance_record.dart';
import 'package:uniyaar/models/course.dart';
import 'package:uniyaar/utils/constants.dart';

void main() {
  const double threshold = 0.75;

  test('Calculates the IIUI strict attendance examples', () {
    final AttendanceMeter safe = calculateAttendance(
      attended: 22,
      held: 27,
      threshold: threshold,
      strict: true,
    );
    expect(safe.percent, closeTo(81.5, 0.1));
    expect(safe.canMiss, 2);

    final AttendanceMeter limited = calculateAttendance(
      attended: 21,
      held: 26,
      threshold: threshold,
      strict: true,
    );
    expect(limited.canMiss, 1);

    final AttendanceMeter zeroMargin = calculateAttendance(
      attended: 20,
      held: 26,
      threshold: threshold,
      strict: true,
    );
    expect(zeroMargin.canMiss, 0);

    final AttendanceMeter comfortable = calculateAttendance(
      attended: 24,
      held: 26,
      threshold: threshold,
      strict: true,
    );
    final AttendanceMeter comfortableNonStrict = calculateAttendance(
      attended: 24,
      held: 26,
      threshold: threshold,
      strict: false,
    );
    expect(comfortable.canMiss, 5);
    expect(comfortableNonStrict.canMiss, 6);
  });

  test('Counts future classes needed under strict and non-strict rules', () {
    final AttendanceMeter strict = calculateAttendance(
      attended: 19,
      held: 26,
      threshold: threshold,
      strict: true,
    );
    final AttendanceMeter nonStrict = calculateAttendance(
      attended: 19,
      held: 26,
      threshold: threshold,
      strict: false,
    );

    expect(strict.mustAttend, 3);
    expect(nonStrict.mustAttend, 2);
  });

  test('Exactly 75 percent is short only under the strict rule', () {
    final AttendanceMeter strict = calculateAttendance(
      attended: 3,
      held: 4,
      threshold: threshold,
      strict: true,
    );
    final AttendanceMeter nonStrict = calculateAttendance(
      attended: 3,
      held: 4,
      threshold: threshold,
      strict: false,
    );

    expect(strict.isOkay, isFalse);
    expect(strict.mustAttend, 1);
    expect(nonStrict.isOkay, isTrue);
    expect(nonStrict.canMiss, 0);
  });

  test('Applies a course threshold and returns a no-classes result', () {
    final AttendanceMeter stricterThreshold = calculateAttendance(
      attended: 4,
      held: 5,
      threshold: 0.8,
      strict: true,
    );
    final AttendanceMeter empty = calculateAttendance(
      attended: 0,
      held: 0,
      threshold: threshold,
      strict: true,
    );

    expect(stricterThreshold.isOkay, isFalse);
    expect(stricterThreshold.mustAttend, 1);
    expect(empty.percent, isNull);
    expect(empty.canMiss, isNull);
    expect(empty.mustAttend, isNull);
  });

  test('Rejects impossible attendance counts and thresholds', () {
    expect(
      () => calculateAttendance(
        attended: 2,
        held: 1,
        threshold: threshold,
        strict: true,
      ),
      throwsArgumentError,
    );
    expect(
      () => calculateAttendance(
        attended: 0,
        held: 0,
        threshold: 1.1,
        strict: true,
      ),
      throwsArgumentError,
    );
  });

  test('Excludes cancellations, holidays and events from course meters', () {
    final List<CourseAttendance> meters = calculateCourseAttendanceMeters(
      courses: const [
        Course(
          id: 7,
          name: 'Parallel and Distributed Computing',
          shortName: 'PDC',
          creditHours: 3,
          color: 0xFF4F46E5,
        ),
      ],
      records: const [
        AttendanceRecord(
          courseId: 7,
          slotId: 1,
          date: '2026-09-14',
          status: 'present',
        ),
        AttendanceRecord(
          courseId: 7,
          slotId: 1,
          date: '2026-09-15',
          status: 'absent',
        ),
        AttendanceRecord(
          courseId: 7,
          slotId: 2,
          date: '2026-09-16',
          status: 'present',
        ),
        AttendanceRecord(
          courseId: 7,
          slotId: 1,
          date: '2026-09-17',
          status: 'absent',
        ),
        AttendanceRecord(
          courseId: 7,
          slotId: null,
          date: '2026-09-18',
          status: 'present',
        ),
        AttendanceRecord(
          courseId: 7,
          slotId: 1,
          date: '2026-09-19',
          status: 'cancelled',
        ),
      ],
      slotKinds: {1: 'lecture', 2: slotKindEvent},
      daysOff: {'2026-09-17'},
      semesterRule: 0.75,
      strict: true,
    );

    expect(meters, hasLength(1));
    expect(meters.single.meter.attended, 2);
    expect(meters.single.meter.held, 3);
    expect(meters.single.meter.mustAttend, 2);
  });

  test('The meter keeps the rule it was checked against, for the bar marker', () {
    final AttendanceMeter strict = calculateAttendance(
      attended: 19,
      held: 26,
      threshold: threshold,
      strict: true,
    );
    expect(strict.threshold, 0.75);

    final AttendanceMeter noClasses = calculateAttendance(
      attended: 0,
      held: 0,
      threshold: 0.8,
      strict: true,
    );
    expect(noClasses.threshold, 0.8);
  });
}
