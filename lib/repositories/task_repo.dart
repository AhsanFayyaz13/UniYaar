// Reads and saves tasks (US-8, US-13) and applies Classroom sync results
// (SPEC §6.9). Used by Tasks, the Task form, Today and Course detail.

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

  /// Returns every mid and final exam task (for the countdown and the
  /// "Add your marks" card on Today, US-4b and US-14).
  Future<List<Task>> getExamTasks() async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'tasks',
      where: 'kind IN (?, ?)',
      whereArgs: ['mid', 'final'],
      orderBy: 'due_at ASC',
    );
    return rows.map(Task.fromMap).toList();
  }

  /// Returns a course's tasks (visible ones), done ones last.
  Future<List<Task>> getTasksForCourse(int courseId) async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'tasks',
      where: 'course_id = ? AND hidden = ?',
      whereArgs: [courseId, 0],
      orderBy: 'done ASC, due_at ASC',
    );
    return rows.map(Task.fromMap).toList();
  }

  /// Inserts a new task or updates an existing one. Returns its ID.
  ///
  /// A Classroom task keeps its title, kind, course, due time and link from
  /// Classroom: only notes, reminders and hidden can change (US-13).
  Future<int> saveTask(Task task) async {
    if (task.title.trim().isEmpty) {
      throw ArgumentError('A task needs a title.');
    }
    if (DateTime.tryParse(task.dueAt) == null) {
      throw ArgumentError('A task needs a valid due date.');
    }
    final String? endAt = task.endAt;
    if (endAt != null) {
      final DateTime? end = DateTime.tryParse(endAt);
      if (end == null || end.isBefore(DateTime.parse(task.dueAt))) {
        throw ArgumentError('The end time must be after the start.');
      }
    }

    final Database db = await _openDb();
    final int? id = task.id;
    if (id == null) {
      final Map<String, Object?> values = task.toMap()..remove('id');
      return db.insert('tasks', values);
    }

    Map<String, Object?> values;
    if (task.source == sourceClassroom) {
      values = {
        'notes': task.notes,
        'hidden': task.hidden ? 1 : 0,
        'remind_day_before': task.remindDayBefore ? 1 : 0,
        'remind_two_hours': task.remindTwoHours ? 1 : 0,
      };
    } else {
      values = task.toMap()..remove('id');
    }
    final int updated = await db.update(
      'tasks',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
    if (updated == 0) {
      throw StateError('The task no longer exists.');
    }
    return id;
  }

  /// Ticks a task off (or back on). Ticking saves the time it was done.
  Future<void> setDone(int id, bool done) async {
    final Database db = await _openDb();
    await db.update(
      'tasks',
      {
        'done': done ? 1 : 0,
        'done_at': done ? DateTime.now().toIso8601String() : null,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Hides or shows a task. Hidden tasks get no reminders.
  Future<void> setHidden(int id, bool hidden) async {
    final Database db = await _openDb();
    await db.update(
      'tasks',
      {'hidden': hidden ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Deletes a task the student added (Classroom tasks are hidden instead).
  Future<void> deleteTask(int id) async {
    final Database db = await _openDb();
    await db.delete(
      'tasks',
      where: 'id = ? AND source != ?',
      whereArgs: [id, sourceClassroom],
    );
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

  /// Returns the next visible, unfinished task due at or after [now], or null
  /// when nothing is due. Used for "Next due in N days" on Today.
  Future<Task?> getNextDue(DateTime now) async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'tasks',
      where: 'done = ? AND hidden = ? AND due_at >= ?',
      whereArgs: [0, 0, now.toIso8601String()],
      orderBy: 'due_at ASC',
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return Task.fromMap(rows.first);
  }

  /// Saves one completed Classroom snapshot and its last-sync time atomically.
  Future<void> applyClassroomSync({
    required List<Task> tasks,
    required Set<String> returnedCourseWorkIds,
    required Set<int> linkedCourseIds,
    required Map<String, String> submissionStates,
    required DateTime syncedAt,
    Set<String> staleCourseWorkIds = const {},
  }) async {
    final Set<String> taskIds = {};
    for (final Task task in tasks) {
      // courseId may be null: work from a "Classroom only" class.
      if (task.source != sourceClassroom ||
          task.externalId == null ||
          task.externalId!.trim().isEmpty ||
          !taskIds.add(task.externalId!)) {
        throw ArgumentError('Classroom sync tasks need unique external IDs.');
      }
    }

    final Database db = await _openDb();
    await db.transaction((Transaction txn) async {
      final List<String> newIds = [];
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
          newIds.add(externalId);
        }
      }

      // Remember new Classroom tasks so Tasks can flag them "New" (US-11).
      if (newIds.isNotEmpty) {
        final List<Map<String, Object?>> saved = await txn.query(
          'settings',
          where: 'key = ?',
          whereArgs: [SettingsKeys.classroomNewTaskIds],
          limit: 1,
        );
        final List<String> allNew = [];
        if (saved.isNotEmpty) {
          allNew.addAll(_splitIds(saved.single['value'] as String));
        }
        allNew.addAll(newIds);
        await txn.insert('settings', {
          'key': SettingsKeys.classroomNewTaskIds,
          'value': allNew.join(','),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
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

      // Coursework the teacher deleted (saved last time, missing now).
      // Done tasks are kept, as for linked courses above.
      for (final String externalId in staleCourseWorkIds) {
        await txn.delete(
          'tasks',
          where: 'external_id = ? AND source = ? AND done = ?',
          whereArgs: [externalId, sourceClassroom, 0],
        );
      }

      await txn.insert('settings', {
        'key': SettingsKeys.classroomLastSync,
        'value': syncedAt.toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  /// Returns the Classroom tasks that are new since the student last opened
  /// Tasks, then clears the list so each shows "New" only once (US-11).
  Future<Set<String>> takeNewClassroomTaskIds() async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'settings',
      where: 'key = ?',
      whereArgs: [SettingsKeys.classroomNewTaskIds],
      limit: 1,
    );
    if (rows.isEmpty) {
      return {};
    }
    await db.delete(
      'settings',
      where: 'key = ?',
      whereArgs: [SettingsKeys.classroomNewTaskIds],
    );
    return _splitIds(rows.single['value'] as String).toSet();
  }

  List<String> _splitIds(String value) {
    final List<String> ids = [];
    for (final String part in value.split(',')) {
      if (part.trim().isNotEmpty) {
        ids.add(part.trim());
      }
    }
    return ids;
  }
}
