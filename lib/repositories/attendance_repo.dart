// Reads, calculates and saves attendance for Today and notification actions.

import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../logic/attendance.dart';
import '../logic/schedule.dart';
import '../models/attendance_record.dart';
import '../models/course.dart';
import '../utils/constants.dart';
import 'settings_repo.dart';

class AttendanceStorageException implements Exception {
  final DatabaseException cause;

  const AttendanceStorageException(this.cause);

  @override
  String toString() => 'Attendance storage operation failed: $cause';
}

class AttendanceRepo {
  final Future<Database> Function() _openDb;
  final SettingsRepo _settingsRepo;

  AttendanceRepo({
    Future<Database> Function()? openDb,
    required SettingsRepo settingsRepo,
  }) : _openDb = openDb ?? AppDatabase.instance,
       // ignore: prefer_initializing_formals
       _settingsRepo = settingsRepo;

  /// Loads attendance facts and delegates meter rules to pure logic.
  Future<List<CourseAttendance>> getCourseMeters() async {
    final double? semesterRule = await _settingsRepo.getDouble(
      SettingsKeys.attendanceRule,
    );
    if (semesterRule == null) {
      throw StateError('The semester attendance rule is missing or invalid.');
    }
    final bool strict = await _settingsRepo.getBool(
      SettingsKeys.attendanceStrict,
      defaultValue: true,
    );
    final Database db = await _openDb();
    final List<Map<String, Object?>> courseRows = await db.query(
      'courses',
      where: 'archived = ?',
      whereArgs: [0],
    );
    final List<Course> courses = [];
    for (final Map<String, Object?> row in courseRows) {
      final Course course = Course.fromMap(row);
      final int? courseId = course.id;
      if (courseId == null) {
        throw StateError('A saved course is missing its database ID.');
      }
      courses.add(course);
    }

    final List<AttendanceRecord> records = (await db.query('attendance'))
        .map(AttendanceRecord.fromMap)
        .toList();
    final List<Map<String, Object?>> slotRows = await db.query(
      'class_slots',
      columns: ['id', 'kind'],
    );
    final Map<int, String> slotKinds = {};
    for (final Map<String, Object?> row in slotRows) {
      final int? slotId = row['id'] as int?;
      if (slotId == null) {
        throw StateError('A saved class slot is missing its database ID.');
      }
      slotKinds[slotId] = row['kind'] as String;
    }
    final List<Map<String, Object?>> dayOffRows = await db.query(
      'days_off',
      columns: ['date'],
    );
    final Set<String> daysOff = dayOffRows
        .map((Map<String, Object?> row) => row['date'] as String)
        .toSet();

    return calculateCourseAttendanceMeters(
      courses: courses,
      records: records,
      slotKinds: slotKinds,
      daysOff: daysOff,
      semesterRule: semesterRule,
      strict: strict,
    );
  }

  /// Returns all attendance marks in an inclusive date range.
  Future<List<AttendanceRecord>> getRecords({
    required DateTime rangeStart,
    required DateTime rangeEnd,
  }) async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'attendance',
      where: 'date >= ? AND date <= ?',
      whereArgs: [calendarDateKey(rangeStart), calendarDateKey(rangeEnd)],
    );
    return rows.map(AttendanceRecord.fromMap).toList();
  }

  /// Saves a manual or notification mark for a real class occurrence.
  Future<void> markOccurrence({
    required int courseId,
    required int slotId,
    required DateTime date,
    required String status,
    String source = sourceManual,
  }) async {
    if (courseId <= 0 || slotId <= 0) {
      throw ArgumentError('A saved course and class slot are required.');
    }
    if (!{'present', 'absent', 'cancelled'}.contains(status)) {
      throw ArgumentError.value(
        status,
        'status',
        'Not a valid attendance status.',
      );
    }
    if (![sourceManual, sourceNotification, sourceAuto].contains(source)) {
      throw ArgumentError.value(
        source,
        'source',
        'Not a valid attendance source.',
      );
    }

    try {
      final Database db = await _openDb();
      final List<Map<String, Object?>> slots = await db.query(
        'class_slots',
        columns: ['kind'],
        where: 'id = ? AND course_id = ?',
        whereArgs: [slotId, courseId],
      );
      if (slots.isEmpty) {
        throw StateError(
          'The class slot does not belong to the selected course.',
        );
      }
      if (slots.single['kind'] == slotKindEvent) {
        throw ArgumentError('Events do not have attendance records.');
      }

      final AttendanceRecord record = AttendanceRecord(
        courseId: courseId,
        slotId: slotId,
        date: calendarDateKey(date),
        status: status,
        source: source,
      );
      await db.insert(
        'attendance',
        record.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } on DatabaseException catch (error) {
      throw AttendanceStorageException(error);
    }
  }
}
