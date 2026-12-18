// Reads and saves attendance for Today, notifications and bus reminders.

import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../logic/attendance.dart';
import '../logic/schedule.dart';
import '../models/attendance_record.dart';
import '../models/class_slot.dart';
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

  /// Returns cancelled slot dates in an inclusive ISO-date range.
  Future<Map<int, Set<String>>> getCancelledDatesBySlot({
    required String startDate,
    required String endDate,
  }) async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'attendance',
      columns: ['slot_id', 'date'],
      where: 'status = ? AND slot_id IS NOT NULL AND date >= ? AND date <= ?',
      whereArgs: ['cancelled', startDate, endDate],
    );
    final Map<int, Set<String>> datesBySlot = {};
    for (final Map<String, Object?> row in rows) {
      final int slotId = row['slot_id'] as int;
      final String date = row['date'] as String;
      datesBySlot.putIfAbsent(slotId, () => <String>{}).add(date);
    }
    return datesBySlot;
  }

  /// Saves finished, unmarked classes as auto-present without replacing a mark.
  Future<int> materializeAutoPresent(DateTime now) async {
    final String? mode = await _settingsRepo.getString(
      SettingsKeys.attendanceMode,
    );
    if (mode == attendanceModeAsk) {
      return 0;
    }
    if (mode != attendanceModeAuto) {
      throw StateError('The attendance mode is missing or invalid.');
    }

    final String? autoPresentValue = await _settingsRepo.getString(
      SettingsKeys.autoPresentSince,
    );
    final DateTime? autoPresentSince = autoPresentValue == null
        ? null
        : DateTime.tryParse(autoPresentValue);
    if (autoPresentSince == null) {
      throw StateError('The Auto-present start date is missing or invalid.');
    }

    final String? semesterStartValue = await _settingsRepo.getString(
      SettingsKeys.semesterStart,
    );
    final String? semesterEndValue = await _settingsRepo.getString(
      SettingsKeys.semesterEnd,
    );
    final DateTime? semesterStart = semesterStartValue == null
        ? null
        : DateTime.tryParse(semesterStartValue);
    final DateTime? semesterEnd = semesterEndValue == null
        ? null
        : DateTime.tryParse(semesterEndValue);
    if (semesterStart == null || semesterEnd == null) {
      throw StateError('The semester dates are missing or invalid.');
    }

    final Database db = await _openDb();
    final List<Map<String, Object?>> slotRows = await db.rawQuery('''
SELECT class_slots.*
FROM class_slots
INNER JOIN courses ON courses.id = class_slots.course_id
WHERE courses.archived = 0
''');
    final List<ClassSlot> slots = slotRows.map(ClassSlot.fromMap).toList();
    final String rangeStart = calendarDateKey(autoPresentSince);
    final String rangeEnd = calendarDateKey(now);
    final List<AttendanceRecord> attendance = (await db.query(
      'attendance',
      where: 'date >= ? AND date <= ?',
      whereArgs: [rangeStart, rangeEnd],
    )).map(AttendanceRecord.fromMap).toList();
    final Set<String> daysOff = (await db.query(
      'days_off',
      columns: ['date'],
      where: 'date >= ? AND date <= ?',
      whereArgs: [rangeStart, rangeEnd],
    )).map((Map<String, Object?> row) => row['date'] as String).toSet();

    final List<ClassOccurrence> occurrences = scheduleAutoPresentOccurrences(
      slots: slots,
      autoPresentSince: autoPresentSince,
      now: now,
      semesterStart: semesterStart,
      semesterEnd: semesterEnd,
      daysOff: daysOff,
      attendance: attendance,
    );
    if (occurrences.isEmpty) {
      return 0;
    }

    try {
      return await db.transaction<int>((Transaction transaction) async {
        int inserted = 0;
        for (final ClassOccurrence occurrence in occurrences) {
          final AttendanceRecord record = AttendanceRecord(
            courseId: occurrence.slot.courseId,
            slotId: occurrence.slot.id,
            date: calendarDateKey(occurrence.date),
            status: 'present',
            source: sourceAuto,
          );
          final int rowId = await transaction.insert(
            'attendance',
            record.toMap(),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
          if (rowId != 0) {
            inserted++;
          }
        }
        return inserted;
      });
    } on DatabaseException catch (error) {
      throw AttendanceStorageException(error);
    }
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

  /// Returns one course's attendance records, newest first
  /// (the Attendance tab in Course detail, US-9).
  Future<List<AttendanceRecord>> getRecordsForCourse(int courseId) async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'attendance',
      where: 'course_id = ?',
      whereArgs: [courseId],
      orderBy: 'date DESC, id DESC',
    );
    return rows.map(AttendanceRecord.fromMap).toList();
  }

  /// Changes a saved record, e.g. an auto-present class the student missed
  /// (US-8: "on the course page"). The record becomes a manual mark.
  Future<void> updateRecordStatus(int id, String status) async {
    if (!{'present', 'absent', 'cancelled'}.contains(status)) {
      throw ArgumentError.value(status, 'status', 'Not a valid status.');
    }
    try {
      final Database db = await _openDb();
      await db.update(
        'attendance',
        {'status': status, 'source': sourceManual},
        where: 'id = ?',
        whereArgs: [id],
      );
    } on DatabaseException catch (error) {
      throw AttendanceStorageException(error);
    }
  }
}
