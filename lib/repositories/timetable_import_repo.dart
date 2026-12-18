// Saves reviewed timetable and exam imports without replacing related student data.

import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../logic/timetable_parser.dart';
import '../models/class_slot.dart';
import '../models/course.dart';
import '../models/task.dart';
import '../utils/constants.dart';

class TimetableImportRepo {
  final Future<Database> Function() _openDb;

  TimetableImportRepo({Future<Database> Function()? openDb})
    : _openDb = openDb ?? AppDatabase.instance;

  /// Replaces imported slots and saves the chosen batch and the classes from
  /// other sections (see logic/import_extras.dart) in one transaction.
  Future<void> importTimetable({
    required String batch,
    required List<Course> courses,
    required List<TimetableSession> sessions,
    required List<TimetableOtherItem> events,
    String extraClasses = '',
  }) async {
    if (batch.trim().isEmpty) {
      throw ArgumentError.value(batch, 'batch', 'Must not be empty.');
    }

    final Map<String, Course> coursesByCode = {};
    for (final Course course in courses) {
      final String? code = course.code;
      if (code == null || code.trim().isEmpty) {
        throw ArgumentError('Every imported timetable course needs a code.');
      }
      final String? normalizedCode = normalizeCourseCode(code);
      if (normalizedCode == null) {
        throw ArgumentError.value(code, 'course.code', 'Must contain a code.');
      }
      if (coursesByCode.containsKey(normalizedCode)) {
        throw ArgumentError('Duplicate imported course code: $code');
      }
      coursesByCode[normalizedCode] = course;
    }
    for (final TimetableSession session in sessions) {
      if (!coursesByCode.containsKey(normalizeCourseCode(session.code))) {
        throw ArgumentError(
          'No reviewed course was selected for ${session.code}.',
        );
      }
    }

    final Database db = await _openDb();
    await db.transaction((Transaction txn) async {
      final Map<String, int> courseIds = {};
      for (final MapEntry<String, Course> entry in coursesByCode.entries) {
        courseIds[entry.key] = await _saveCourse(txn, entry.value);
      }

      int? eventCourseId;
      if (events.isNotEmpty) {
        eventCourseId = await _eventCourseId(txn);
      }

      await txn.delete(
        'class_slots',
        where: 'source = ?',
        whereArgs: [sourceImport],
      );

      for (final TimetableSession session in sessions) {
        final String? code = normalizeCourseCode(session.code);
        if (code == null) {
          throw StateError(
            'The timetable parser returned an invalid course code.',
          );
        }
        await _insertSession(txn, session, courseIds[code]!);
      }
      if (eventCourseId != null) {
        for (final TimetableOtherItem event in events) {
          await _insertEvent(txn, event, eventCourseId);
        }
      }
      await txn.insert('settings', {
        'key': SettingsKeys.myBatch,
        'value': batch.trim(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      // Classes from other sections, so the next import ticks them again.
      await txn.insert('settings', {
        'key': SettingsKeys.importExtraClasses,
        'value': extraClasses,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  /// Inserts new exam tasks or updates matching imports without resetting progress.
  Future<void> importExams(List<Task> tasks) async {
    for (final Task task in tasks) {
      if (task.source != sourceImport ||
          (task.kind != 'mid' && task.kind != 'final') ||
          task.externalId == null ||
          !task.externalId!.startsWith('exam:')) {
        throw ArgumentError('Only mapped imported exam tasks can be saved.');
      }
    }

    final Database db = await _openDb();
    await db.transaction((Transaction txn) async {
      for (final Task task in tasks) {
        final Map<String, Object?> values = task.toMap()
          ..remove('id')
          ..remove('done')
          ..remove('done_at')
          ..remove('hidden')
          ..remove('remind_day_before')
          ..remove('remind_two_hours')
          ..remove('notes')
          ..remove('link');
        final int updated = await txn.update(
          'tasks',
          values,
          where: 'external_id = ?',
          whereArgs: [task.externalId],
        );
        if (updated == 0) {
          await txn.insert('tasks', task.toMap()..remove('id'));
        }
      }
    });
  }

  Future<int> _saveCourse(Transaction txn, Course course) async {
    final int? id = course.id;
    if (id == null) {
      final Map<String, Object?> values = course.toMap()..remove('id');
      values['source'] = sourceImport;
      return txn.insert('courses', values);
    }

    final List<Map<String, Object?>> rows = await txn.query(
      'courses',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw StateError('The selected course no longer exists.');
    }
    await txn.update(
      'courses',
      {
        'name': course.name,
        'short_name': course.shortName,
        'code': course.code,
        'credit_hours': course.creditHours,
        'instructor': course.instructor,
        'room': course.room,
        'color': course.color,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    return id;
  }

  Future<int> _eventCourseId(Transaction txn) async {
    final List<Map<String, Object?>> rows = await txn.query(
      'courses',
      columns: ['id'],
      where: 'name = ? AND source = ?',
      whereArgs: ['Meetings & events', sourceImport],
      limit: 1,
    );
    if (rows.isNotEmpty) {
      return rows.single['id'] as int;
    }
    return txn.insert('courses', {
      'name': 'Meetings & events',
      'credit_hours': 0,
      'color': coursePalette.last,
      'source': sourceImport,
    });
  }

  Future<void> _insertSession(
    Transaction txn,
    TimetableSession session,
    int courseId,
  ) async {
    await txn.insert(
      'class_slots',
      ClassSlot(
        courseId: courseId,
        weekday: session.day,
        startTime: session.start,
        endTime: session.end,
        room: session.room,
        teacher: session.teacher,
        kind: session.type == 'lab' ? slotKindLab : slotKindLecture,
        source: sourceImport,
      ).toMap()..remove('id'),
    );
  }

  Future<void> _insertEvent(
    Transaction txn,
    TimetableOtherItem event,
    int courseId,
  ) async {
    await txn.insert(
      'class_slots',
      ClassSlot(
        courseId: courseId,
        weekday: event.day,
        startTime: event.start,
        endTime: event.end,
        teacher: event.text,
        kind: slotKindEvent,
        source: sourceImport,
      ).toMap()..remove('id'),
    );
  }
}
