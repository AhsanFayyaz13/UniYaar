// Reads local tasks and applies Classroom sync results (SPEC §6.9).

import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../models/task.dart';
import '../utils/constants.dart';

class TaskRepo {
  final Future<Database> Function() _openDb;

  TaskRepo({Future<Database> Function()? openDb})
    : _openDb = openDb ?? AppDatabase.instance;

  /// Returns tasks in due-date order, filtered by completion and visibility.
  Future<List<Task>> getTasks({
    required bool done,
    bool includeHidden = false,
  }) async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'tasks',
      where: includeHidden ? 'done = ?' : 'done = ? AND hidden = ?',
      whereArgs: includeHidden ? [done ? 1 : 0] : [done ? 1 : 0, 0],
      orderBy: 'due_at ASC',
    );
    return rows.map(Task.fromMap).toList();
  }

  /// Returns visible, unfinished tasks due within the requested local range.
  Future<List<Task>> getDueWithin(DateTime start, DateTime end) async {
    if (end.isBefore(start)) {
      throw ArgumentError('The task range end must not be before its start.');
    }
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'tasks',
      where: 'done = ? AND hidden = ? AND due_at >= ? AND due_at <= ?',
      whereArgs: [0, 0, start.toIso8601String(), end.toIso8601String()],
      orderBy: 'due_at ASC',
    );
    return rows.map(Task.fromMap).toList();
  }

  /// Saves one completed Classroom snapshot and its last-sync time atomically.
  Future<void> applyClassroomSync({
    required List<Task> tasks,
    required Set<String> returnedCourseWorkIds,
    required Set<int> linkedCourseIds,
    required Map<String, String> submissionStates,
    required DateTime syncedAt,
  }) async {
    final Set<String> taskIds = {};
    for (final Task task in tasks) {
      if (task.source != sourceClassroom ||
          task.courseId == null ||
          task.externalId == null ||
          task.externalId!.trim().isEmpty ||
          !taskIds.add(task.externalId!)) {
        throw ArgumentError(
          'Classroom sync tasks need a course and unique external IDs.',
        );
      }
    }

    final Database db = await _openDb();
    await db.transaction((Transaction txn) async {
      for (final Task task in tasks) {
        final String externalId = task.externalId!;
        final List<Map<String, Object?>> rows = await txn.query(
          'tasks',
          where: 'external_id = ?',
          whereArgs: [externalId],
          limit: 1,
        );
        final Map<String, Object?> values = task.toMap()..remove('id');
        if (rows.isNotEmpty) {
          final Map<String, Object?> existing = rows.single;
          values['notes'] = existing['notes'];
          values['hidden'] = existing['hidden'];
          values['remind_day_before'] = existing['remind_day_before'];
          values['remind_two_hours'] = existing['remind_two_hours'];
          values['done_at'] = task.done
              ? existing['done'] == 1 && existing['done_at'] != null
                    ? existing['done_at']
                    : task.doneAt
              : null;
          await txn.update(
            'tasks',
            values,
            where: 'id = ?',
            whereArgs: [existing['id']],
          );
        } else {
          await txn.insert('tasks', values);
        }
      }

      for (final MapEntry<String, String> entry in submissionStates.entries) {
        if (entry.value != 'TURNED_IN' &&
            entry.value != 'RETURNED' &&
            entry.value != 'RECLAIMED_BY_STUDENT') {
          continue;
        }
        final bool done =
            entry.value == 'TURNED_IN' || entry.value == 'RETURNED';
        final List<Map<String, Object?>> rows = await txn.query(
          'tasks',
          where: 'external_id = ? AND source = ?',
          whereArgs: [entry.key, sourceClassroom],
          limit: 1,
        );
        if (rows.isNotEmpty) {
          final Map<String, Object?> existing = rows.single;
          await txn.update(
            'tasks',
            {
              'done': done ? 1 : 0,
              'done_at': done
                  ? existing['done'] == 1 && existing['done_at'] != null
                        ? existing['done_at']
                        : syncedAt.toIso8601String()
                  : null,
            },
            where: 'id = ?',
            whereArgs: [existing['id']],
          );
        }
      }

      for (final int courseId in linkedCourseIds) {
        final List<Map<String, Object?>> existingTasks = await txn.query(
          'tasks',
          where: 'source = ? AND course_id = ? AND done = ?',
          whereArgs: [sourceClassroom, courseId, 0],
        );
        for (final Map<String, Object?> existing in existingTasks) {
          final String? externalId = existing['external_id'] as String?;
          if (externalId != null &&
              !returnedCourseWorkIds.contains(externalId)) {
            await txn.delete(
              'tasks',
              where: 'id = ?',
              whereArgs: [existing['id']],
            );
          }
        }
      }

      await txn.insert('settings', {
        'key': SettingsKeys.classroomLastSync,
        'value': syncedAt.toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }
}
