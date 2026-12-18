// Pure attendance meter calculations from SPEC §6.1.

import '../models/attendance_record.dart';
import '../models/course.dart';
import '../utils/constants.dart';

const int _attendanceSearchLimit = 500;
const double _attendanceEpsilon = 1e-9;

class AttendanceMeter {
  final int attended;
  final int held;
  final double? percent;
  final bool isOkay;
  final int? canMiss;
  final int? mustAttend;

  /// The rule this meter was checked against, e.g. 0.75 for "more than 75%".
  /// The meter card draws a marker at this point on its bar.
  final double threshold;

  const AttendanceMeter({
    required this.attended,
    required this.held,
    required this.percent,
    required this.isOkay,
    required this.canMiss,
    required this.mustAttend,
    required this.threshold,
  });
}

class CourseAttendance {
  final Course course;
  final AttendanceMeter meter;

  const CourseAttendance({required this.course, required this.meter});
}

/// Calculates the percentage and remaining attendance margin for one course.
/// For example, strict 19/26 attendance at 75% requires attending the next 3.
AttendanceMeter calculateAttendance({
  required int attended,
  required int held,
  required double threshold,
  required bool strict,
}) {
  if (attended < 0 || held < 0 || attended > held) {
    throw ArgumentError('Attendance counts must satisfy 0 ≤ attended ≤ held.');
  }
  if (!threshold.isFinite ||
      threshold < minAttendanceRule ||
      threshold > maxAttendanceRule) {
    throw ArgumentError.value(
      threshold,
      'threshold',
      'Must be between $minAttendanceRule and $maxAttendanceRule.',
    );
  }

  if (held == 0) {
    return AttendanceMeter(
      attended: attended,
      held: held,
      percent: null,
      isOkay: false,
      canMiss: null,
      mustAttend: null,
      threshold: threshold,
    );
  }

  final double percent = attended / held * 100;
  final bool isOkay = _attendanceIsOkay(
    attended: attended,
    held: held,
    threshold: threshold,
    strict: strict,
  );
  if (isOkay) {
    int canMiss = 0;
    while (canMiss < _attendanceSearchLimit &&
        _attendanceIsOkay(
          attended: attended,
          held: held + canMiss + 1,
          threshold: threshold,
          strict: strict,
        )) {
      canMiss++;
    }
    return AttendanceMeter(
      attended: attended,
      held: held,
      percent: percent,
      isOkay: true,
      canMiss: canMiss,
      mustAttend: null,
      threshold: threshold,
    );
  }

  int mustAttend = 0;
  while (mustAttend < _attendanceSearchLimit &&
      !_attendanceIsOkay(
        attended: attended + mustAttend,
        held: held + mustAttend,
        threshold: threshold,
        strict: strict,
      )) {
    mustAttend++;
  }
  if (mustAttend == _attendanceSearchLimit) {
    throw StateError(
      'Could not reach the attendance threshold within 500 classes.',
    );
  }
  return AttendanceMeter(
    attended: attended,
    held: held,
    percent: percent,
    isOkay: false,
    canMiss: null,
    mustAttend: mustAttend,
    threshold: threshold,
  );
}

/// Builds course meters while excluding cancelled, holiday and event records.
/// For example, an event record is ignored even when its status is `present`.
List<CourseAttendance> calculateCourseAttendanceMeters({
  required List<Course> courses,
  required List<AttendanceRecord> records,
  required Map<int, String> slotKinds,
  required Set<String> daysOff,
  required double semesterRule,
  required bool strict,
}) {
  final Map<int, _AttendanceCounts> counts = {};
  for (final Course course in courses) {
    final int? courseId = course.id;
    if (courseId == null) {
      throw ArgumentError('Every course needs a saved database ID.');
    }
    if (counts.containsKey(courseId)) {
      throw ArgumentError.value(
        courseId,
        'courses',
        'Course IDs must be unique.',
      );
    }
    counts[courseId] = _AttendanceCounts();
  }

  for (final AttendanceRecord record in records) {
    if (record.status == 'cancelled' || daysOff.contains(record.date)) {
      continue;
    }
    if (record.status != 'present' && record.status != 'absent') {
      throw ArgumentError.value(
        record.status,
        'record.status',
        'Not a valid attendance status.',
      );
    }
    final int? slotId = record.slotId;
    if (slotId != null) {
      final String? slotKind = slotKinds[slotId];
      if (slotKind == null) {
        throw StateError('Attendance refers to missing class slot $slotId.');
      }
      if (slotKind == slotKindEvent) {
        continue;
      }
    }
    final _AttendanceCounts? courseCounts = counts[record.courseId];
    if (courseCounts == null) {
      continue;
    }
    courseCounts.held++;
    if (record.status == 'present') {
      courseCounts.attended++;
    }
  }

  final List<CourseAttendance> result = [];
  for (final Course course in courses) {
    final int? courseId = course.id;
    if (courseId == null) {
      throw ArgumentError('Every course needs a saved database ID.');
    }
    final _AttendanceCounts? courseCounts = counts[courseId];
    if (courseCounts == null) {
      throw StateError('Attendance counts are missing for course $courseId.');
    }
    result.add(
      CourseAttendance(
        course: course,
        meter: calculateAttendance(
          attended: courseCounts.attended,
          held: courseCounts.held,
          threshold: course.attendanceRule ?? semesterRule,
          strict: strict,
        ),
      ),
    );
  }
  return result;
}

/// Applies the strict or inclusive threshold with the SPEC §6.1 epsilon.
/// For example, 3/4 is short at a strict 75% threshold but passes inclusively.
bool _attendanceIsOkay({
  required int attended,
  required int held,
  required double threshold,
  required bool strict,
}) {
  if (held == 0) {
    return false;
  }
  final double difference = attended / held - threshold;
  if (strict) {
    return difference > _attendanceEpsilon;
  }
  return difference >= -_attendanceEpsilon;
}

class _AttendanceCounts {
  int attended = 0;
  int held = 0;
}
