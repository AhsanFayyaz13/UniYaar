// Stores Classroom-to-course links in the local database (SPEC §6.9).

import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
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

  /// Refreshes names without replacing the student's link or ignore choices.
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
          await txn.update(
            'classroom_links',
            {
              'classroom_name': course.classroomName,
              'classroom_section': course.classroomSection,
            },
            where: 'classroom_course_id = ?',
            whereArgs: [course.classroomCourseId],
          );
        }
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

  /// Returns only links that are active and attached to a local course.
  Future<List<ClassroomLink>> getLinkedCourses() async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'classroom_links',
      where: 'course_id IS NOT NULL AND ignored = ?',
      whereArgs: [0],
      orderBy: 'classroom_name COLLATE NOCASE',
    );
    return rows.map(ClassroomLink.fromMap).toList();
  }

  /// Removes link records after Classroom has been disconnected.
  Future<void> disconnectClassroom({required bool keepTasks}) async {
    final Database db = await _openDb();
    await db.transaction((Transaction txn) async {
      if (keepTasks) {
        await txn.update(
          'tasks',
          {'source': sourceManual, 'external_id': null, 'link': null},
          where: 'source = ?',
          whereArgs: [sourceClassroom],
        );
      } else {
        await txn.delete(
          'tasks',
          where: 'source = ?',
          whereArgs: [sourceClassroom],
        );
      }
      await txn.delete('classroom_links');
      await txn.update(
        'settings',
        {'value': '0'},
        where: 'key = ?',
        whereArgs: [SettingsKeys.classroomConnected],
      );
      await txn.update(
        'settings',
        {'value': ''},
        where: 'key = ?',
        whereArgs: [SettingsKeys.classroomEmail],
      );
      await txn.delete(
        'settings',
        where: 'key = ?',
        whereArgs: [SettingsKeys.classroomLastSync],
      );
    });
  }
}
