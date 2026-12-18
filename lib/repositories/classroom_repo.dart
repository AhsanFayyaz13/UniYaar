// Stores Classroom classes, the student's course choices and the synced
// Classroom items in the local database (SPEC §6.9, §7 v2).

import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../logic/classroom_mapper.dart';
import '../models/classroom_item.dart';
import '../models/classroom_link.dart';
import '../utils/constants.dart';

class ClassroomRepo {
  final Future<Database> Function() _openDb;

  ClassroomRepo({Future<Database> Function()? openDb})
    : _openDb = openDb ?? AppDatabase.instance;

  /// Returns saved links, including unlinked and ignored Classroom courses.
  Future<List<ClassroomLink>> getLinks() async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'classroom_links',
      orderBy: 'classroom_name COLLATE NOCASE',
    );
    return rows.map(ClassroomLink.fromMap).toList();
  }

  /// Saves the classes Google returned. New classes are added unticked;
  /// for known ones only the name and section are refreshed, so the
  /// student's choices and links are never replaced.
  Future<void> refreshCourses(List<ClassroomLink> courses) async {
    final Set<String> ids = {};
    for (final ClassroomLink course in courses) {
      if (course.classroomCourseId.trim().isEmpty ||
          course.classroomName.trim().isEmpty ||
          !ids.add(course.classroomCourseId)) {
        throw ArgumentError('Classroom courses need unique IDs and names.');
      }
    }

    final Database db = await _openDb();
    await db.transaction((Transaction txn) async {
      for (final ClassroomLink course in courses) {
        final List<Map<String, Object?>> rows = await txn.query(
          'classroom_links',
          columns: ['classroom_course_id'],
          where: 'classroom_course_id = ?',
          whereArgs: [course.classroomCourseId],
          limit: 1,
        );
        if (rows.isEmpty) {
          await txn.insert('classroom_links', course.toMap());
        } else {
          // COALESCE keeps the account a class was first found in.
          await txn.rawUpdate(
            'UPDATE classroom_links SET classroom_name = ?, '
            'classroom_section = ?, '
            'account_email = COALESCE(account_email, ?) '
            'WHERE classroom_course_id = ?',
            [
              course.classroomName,
              course.classroomSection,
              course.accountEmail,
              course.classroomCourseId,
            ],
          );
        }
      }
    });
  }

  /// Returns every class from one Google account, ticked or not.
  Future<List<ClassroomLink>> getLinksForAccount(String email) async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'classroom_links',
      where: 'account_email = ?',
      whereArgs: [email],
      orderBy: 'classroom_name COLLATE NOCASE',
    );
    return rows.map(ClassroomLink.fromMap).toList();
  }

  /// Saves "Which of these are your courses this semester?" for one account.
  /// [chosen] maps each ticked class to the app course to link it to (null =
  /// Classroom only). Every other class of the account is unticked.
  Future<void> saveCourseChoices(String email, Map<String, int?> chosen) async {
    final Database db = await _openDb();
    await db.transaction((Transaction txn) async {
      await txn.update(
        'classroom_links',
        {'ignored': 1},
        where: 'account_email = ?',
        whereArgs: [email],
      );
      for (final MapEntry<String, int?> entry in chosen.entries) {
        await txn.update(
          'classroom_links',
          {'ignored': 0, 'course_id': entry.value},
          where: 'classroom_course_id = ? AND account_email = ?',
          whereArgs: [entry.key, email],
        );
      }
    });
  }

  /// Links a Classroom class to an existing local course.
  Future<void> linkCourse(String classroomCourseId, int courseId) async {
    final Database db = await _openDb();
    final int updated = await db.update(
      'classroom_links',
      {'course_id': courseId, 'ignored': 0},
      where: 'classroom_course_id = ?',
      whereArgs: [classroomCourseId],
    );
    if (updated == 0) {
      throw StateError('The Classroom course no longer exists.');
    }
  }

  /// Marks a Classroom class ignored or makes it available for linking again.
  Future<void> setIgnored(String classroomCourseId, bool ignored) async {
    final Database db = await _openDb();
    final int updated = await db.update(
      'classroom_links',
      {'ignored': ignored ? 1 : 0},
      where: 'classroom_course_id = ?',
      whereArgs: [classroomCourseId],
    );
    if (updated == 0) {
      throw StateError('The Classroom course no longer exists.');
    }
  }

  /// Makes a ticked class "Classroom only" (no app course).
  Future<void> unlinkCourse(String classroomCourseId) async {
    final Database db = await _openDb();
    await db.update(
      'classroom_links',
      {'course_id': null},
      where: 'classroom_course_id = ?',
      whereArgs: [classroomCourseId],
    );
  }

  /// Returns the ticked classes of one account (linked or Classroom only).
  Future<List<ClassroomLink>> getChosenLinks(String email) async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'classroom_links',
      where: 'ignored = ? AND account_email = ?',
      whereArgs: [0, email],
      orderBy: 'classroom_name COLLATE NOCASE',
    );
    return rows.map(ClassroomLink.fromMap).toList();
  }

  /// The ticked classes linked to one app course (for its Classroom tab).
  Future<List<ClassroomLink>> getLinksForCourse(int courseId) async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'classroom_links',
      where: 'ignored = ? AND course_id = ?',
      whereArgs: [0, courseId],
      orderBy: 'classroom_name COLLATE NOCASE',
    );
    return rows.map(ClassroomLink.fromMap).toList();
  }

  /// The saved ids of one kind of item in a class (e.g. all its coursework).
  Future<Set<String>> getItemIds(String classroomCourseId, String kind) async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'classroom_items',
      columns: ['id'],
      where: 'classroom_course_id = ? AND kind = ?',
      whereArgs: [classroomCourseId, kind],
    );
    return rows.map((Map<String, Object?> row) => row['id'] as String).toSet();
  }

  /// Replaces the saved items of one kind in a class with [items].
  Future<void> saveItems(
    String classroomCourseId,
    String kind,
    List<ClassroomItem> items,
  ) async {
    final Database db = await _openDb();
    await db.transaction((Transaction txn) async {
      await txn.delete(
        'classroom_items',
        where: 'classroom_course_id = ? AND kind = ?',
        whereArgs: [classroomCourseId, kind],
      );
      for (final ClassroomItem item in items) {
        await txn.insert(
          'classroom_items',
          item.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  /// Everything saved for one class, newest first.
  Future<List<ClassroomItem>> getItems(String classroomCourseId) async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'classroom_items',
      where: 'classroom_course_id = ?',
      whereArgs: [classroomCourseId],
      orderBy: 'COALESCE(posted_at, due_at) DESC',
    );
    return rows.map(ClassroomItem.fromMap).toList();
  }

  /// Announcements posted on [day] in ticked classes linked to a course,
  /// grouped by app course id (for "Mark today's class as cancelled?").
  Future<Map<int, List<ClassroomItem>>> getAnnouncementsOn(DateTime day) async {
    final String date =
        '${day.year.toString().padLeft(4, '0')}-'
        '${day.month.toString().padLeft(2, '0')}-'
        '${day.day.toString().padLeft(2, '0')}';
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.rawQuery(
      'SELECT classroom_items.*, classroom_links.course_id AS app_course_id '
      'FROM classroom_items JOIN classroom_links '
      'ON classroom_items.classroom_course_id = '
      'classroom_links.classroom_course_id '
      'WHERE classroom_items.kind = ? AND classroom_links.ignored = 0 '
      'AND classroom_links.course_id IS NOT NULL '
      'AND classroom_items.posted_at LIKE ?',
      ['announcement', '$date%'],
    );
    final Map<int, List<ClassroomItem>> byCourse = {};
    for (final Map<String, Object?> row in rows) {
      final int courseId = row['app_course_id'] as int;
      byCourse.putIfAbsent(courseId, () => []).add(ClassroomItem.fromMap(row));
    }
    return byCourse;
  }

  /// The Classroom class name of each synced coursework id, so Tasks can
  /// label work from a "Classroom only" class, e.g. "FYP F-23".
  Future<Map<String, String>> getClassNamesByWorkId() async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.rawQuery(
      'SELECT classroom_items.id AS id, classroom_links.classroom_name AS name '
      'FROM classroom_items JOIN classroom_links '
      'ON classroom_items.classroom_course_id = '
      'classroom_links.classroom_course_id '
      'WHERE classroom_items.kind = ?',
      ['work'],
    );
    final Map<String, String> names = {};
    for (final Map<String, Object?> row in rows) {
      names[row['id'] as String] = row['name'] as String;
    }
    return names;
  }

  /// Removes one Google account's classes after it is disconnected, and
  /// applies the student's "Keep imported tasks?" choice to its tasks.
  /// [remainingAccounts] are the accounts still connected afterwards.
  Future<void> disconnectAccount(
    String email, {
    required bool keepTasks,
    required List<String> remainingAccounts,
  }) async {
    final Database db = await _openDb();
    await db.transaction((Transaction txn) async {
      // This account's tasks: coursework saved for its classes, plus older
      // tasks (synced before version 2) of courses only it is linked to.
      String taskWhere =
          'source = ? AND (external_id IN (SELECT classroom_items.id '
          'FROM classroom_items JOIN classroom_links ON '
          'classroom_items.classroom_course_id = '
          'classroom_links.classroom_course_id '
          'WHERE classroom_links.account_email = ?) '
          'OR course_id IN (SELECT course_id FROM classroom_links '
          'WHERE account_email = ? AND course_id IS NOT NULL))';
      List<Object?> taskArgs = [sourceClassroom, email, email];
      if (remainingAccounts.isEmpty) {
        // The last account: every Classroom task goes, as in version 1.
        taskWhere = 'source = ?';
        taskArgs = [sourceClassroom];
      }
      if (keepTasks) {
        await txn.update(
          'tasks',
          {'source': sourceManual, 'external_id': null, 'link': null},
          where: taskWhere,
          whereArgs: taskArgs,
        );
      } else {
        await txn.delete('tasks', where: taskWhere, whereArgs: taskArgs);
      }

      // Its items go with the links (ON DELETE CASCADE). Rows saved before
      // version 2 have no account, so they go when the last account goes.
      if (remainingAccounts.isEmpty) {
        await txn.delete('classroom_items');
        await txn.delete('classroom_links');
      } else {
        await txn.delete(
          'classroom_links',
          where: 'account_email = ?',
          whereArgs: [email],
        );
      }

      final Map<String, String> settings = {
        SettingsKeys.classroomAccounts: joinAccounts(remainingAccounts),
        SettingsKeys.classroomConnected: remainingAccounts.isEmpty ? '0' : '1',
        SettingsKeys.classroomEmail: remainingAccounts.isEmpty
            ? ''
            : remainingAccounts.first,
      };
      for (final MapEntry<String, String> entry in settings.entries) {
        await txn.insert('settings', {
          'key': entry.key,
          'value': entry.value,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      if (remainingAccounts.isEmpty) {
        await txn.delete(
          'settings',
          where: 'key IN (?, ?)',
          whereArgs: [
            SettingsKeys.classroomLastSync,
            SettingsKeys.classroomExpiredAccounts,
          ],
        );
        await txn.insert('settings', {
          'key': SettingsKeys.classroomNeedsReconnect,
          'value': '0',
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }
}
