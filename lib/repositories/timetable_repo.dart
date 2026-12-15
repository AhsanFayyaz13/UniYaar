// Reads timetable, course and attendance data for Today and reminders.

import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../logic/schedule.dart';
import '../models/attendance_record.dart';
import '../models/class_slot.dart';
import '../models/course.dart';
import '../utils/constants.dart';
import 'settings_repo.dart';

class ScheduledClass {
  final ClassOccurrence occurrence;
  final Course course;
  final AttendanceRecord? attendance;

  const ScheduledClass({
    required this.occurrence,
    required this.course,
    this.attendance,
  });

  String get displayName => course.displayName;
  String? get room => occurrence.slot.room ?? course.room;
  String? get teacher => occurrence.slot.teacher ?? course.instructor;
}

class DaySchedule {
  final DateTime semesterStart;
  final DateTime semesterEnd;
  final List<ScheduledClass> classes;

  const DaySchedule({
    required this.semesterStart,
    required this.semesterEnd,
    required this.classes,
  });
}

class TimetableRepo {
  final Future<Database> Function() _openDb;
  final SettingsRepo _settingsRepo;

  TimetableRepo({
    Future<Database> Function()? openDb,
    required SettingsRepo settingsRepo,
  }) : _openDb = openDb ?? AppDatabase.instance,
       // ignore: prefer_initializing_formals
       _settingsRepo = settingsRepo;

  /// Returns saved course records which are not archived.
  Future<Map<int, Course>> getActiveCourses() async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'courses',
      where: 'archived = ?',
      whereArgs: [0],
    );
    final Map<int, Course> courses = {};
    for (final Map<String, Object?> row in rows) {
      final Course course = Course.fromMap(row);
      final int? id = course.id;
      if (id == null) {
        throw StateError('A saved course is missing its database ID.');
      }
      courses[id] = course;
    }
    return courses;
  }

  /// Returns scheduled classes in the date range, excluding holidays and cancelled
  /// occurrences by default. Today includes cancellations so they can be corrected.
  Future<List<ClassOccurrence>> getOccurrences({
    required DateTime rangeStart,
    required DateTime rangeEnd,
    bool includeCancelled = false,
  }) async {
    final _SemesterBounds semester = await _getSemesterBounds();
    final _OccurrenceData data = await _loadOccurrences(
      rangeStart: rangeStart,
      rangeEnd: rangeEnd,
      semesterStart: semester.start,
      semesterEnd: semester.end,
      includeCancelled: includeCancelled,
    );
    return data.occurrences;
  }

  Future<_OccurrenceData> _loadOccurrences({
    required DateTime rangeStart,
    required DateTime rangeEnd,
    required DateTime semesterStart,
    required DateTime semesterEnd,
    bool includeCancelled = false,
  }) async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> slotRows = await db.rawQuery('''
SELECT class_slots.*
FROM class_slots
INNER JOIN courses ON courses.id = class_slots.course_id
WHERE courses.archived = 0
''');
    final List<ClassSlot> slots = slotRows.map(ClassSlot.fromMap).toList();

    final String startDate = calendarDateKey(rangeStart);
    final String endDate = calendarDateKey(rangeEnd);
    final List<Map<String, Object?>> attendanceRows = await db.query(
      'attendance',
      where: 'date >= ? AND date <= ?',
      whereArgs: [startDate, endDate],
    );
    final List<AttendanceRecord> attendance = attendanceRows
        .map(AttendanceRecord.fromMap)
        .toList();
    final Map<String, AttendanceRecord> attendanceByOccurrence = {};
    for (final AttendanceRecord record in attendance) {
      if (record.slotId != null) {
        attendanceByOccurrence[attendanceOccurrenceKey(
              record.courseId,
              record.slotId!,
              record.date,
            )] =
            record;
      }
    }

    final List<Map<String, Object?>> dayOffRows = await db.query(
      'days_off',
      columns: ['date'],
      where: 'date >= ? AND date <= ?',
      whereArgs: [startDate, endDate],
    );
    final Set<String> daysOff = dayOffRows
        .map((Map<String, Object?> row) => row['date'] as String)
        .toSet();

    return _OccurrenceData(
      occurrences: scheduleOccurrences(
        slots: slots,
        rangeStart: rangeStart,
        rangeEnd: rangeEnd,
        semesterStart: semesterStart,
        semesterEnd: semesterEnd,
        daysOff: daysOff,
        attendance: attendance,
        includeCancelled: includeCancelled,
      ),
      attendance: attendanceByOccurrence,
    );
  }

  Future<_SemesterBounds> _getSemesterBounds() async {
    final String? startValue = await _settingsRepo.getString(
      SettingsKeys.semesterStart,
    );
    final String? endValue = await _settingsRepo.getString(
      SettingsKeys.semesterEnd,
    );
    final DateTime? semesterStart = startValue == null
        ? null
        : DateTime.tryParse(startValue);
    final DateTime? semesterEnd = endValue == null
        ? null
        : DateTime.tryParse(endValue);
    if (semesterStart == null || semesterEnd == null) {
      throw StateError('Semester dates are missing or invalid in settings.');
    }
    return _SemesterBounds(semesterStart, semesterEnd);
  }

  /// Returns the classes scheduled for the given local calendar day.
  Future<DaySchedule> getDaySchedule(DateTime day) async {
    final _SemesterBounds semester = await _getSemesterBounds();
    final _OccurrenceData data = await _loadOccurrences(
      rangeStart: day,
      rangeEnd: day,
      semesterStart: semester.start,
      semesterEnd: semester.end,
      includeCancelled: true,
    );
    final List<ClassOccurrence> occurrences = data.occurrences;
    final Map<int, Course> courses = await getActiveCourses();
    final List<ScheduledClass> result = [];
    for (final ClassOccurrence occurrence in occurrences) {
      final int? courseId = occurrence.slot.id == null
          ? null
          : occurrence.slot.courseId;
      if (courseId == null) {
        throw StateError('A saved class slot is missing its database ID.');
      }
      final Course? course = courses[courseId];
      if (course == null) {
        throw StateError(
          'Class slot ${occurrence.slot.id} has no active course.',
        );
      }
      final AttendanceRecord? attendance =
          data.attendance[attendanceOccurrenceKey(
            courseId,
            occurrence.slot.id!,
            calendarDateKey(occurrence.date),
          )];
      result.add(
        ScheduledClass(
          occurrence: occurrence,
          course: course,
          attendance: attendance,
        ),
      );
    }
    return DaySchedule(
      semesterStart: semester.start,
      semesterEnd: semester.end,
      classes: result,
    );
  }
}

class _SemesterBounds {
  final DateTime start;
  final DateTime end;

  const _SemesterBounds(this.start, this.end);
}

class _OccurrenceData {
  final List<ClassOccurrence> occurrences;
  final Map<String, AttendanceRecord> attendance;

  const _OccurrenceData({required this.occurrences, required this.attendance});
}
