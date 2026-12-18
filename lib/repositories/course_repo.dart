// Reads, saves and archives courses for the Courses screen (SPEC §7, US-3).

import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../models/course.dart';

class CourseRepo {
  final Future<Database> Function() _openDb;

  CourseRepo({Future<Database> Function()? openDb})
    : _openDb = openDb ?? AppDatabase.instance;

  /// Returns courses that are not archived, ordered by name.
  Future<List<Course>> getCourses() async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'courses',
      where: 'archived = ?',
      whereArgs: [0],
      orderBy: 'name COLLATE NOCASE',
    );
    return rows.map(Course.fromMap).toList();
  }

  /// Reads one saved course by ID, or returns null when it no longer exists.
  Future<Course?> getCourse(int id) async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'courses',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return Course.fromMap(rows.single);
  }

  /// Inserts a new course or updates its fields without replacing related rows.
  Future<int> saveCourse(Course course) async {
    if (course.name.trim().isEmpty || course.creditHours <= 0) {
      throw ArgumentError('A course needs a name and positive credit hours.');
    }

    final Database db = await _openDb();
    final Map<String, Object?> values = course.toMap()..remove('id');
    final int? id = course.id;
    if (id == null) {
      return db.insert('courses', values);
    }
    final int updated = await db.update(
      'courses',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
    if (updated == 0) {
      throw StateError('The course no longer exists.');
    }
    return id;
  }

  /// Returns archived courses, ordered by name.
  Future<List<Course>> getArchivedCourses() async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'courses',
      where: 'archived = ?',
      whereArgs: [1],
      orderBy: 'name COLLATE NOCASE',
    );
    return rows.map(Course.fromMap).toList();
  }

  /// Archives a course (or brings it back). Archived courses keep their
  /// attendance, marks and tasks but leave Today, the timetable and reminders.
  Future<void> setArchived(int id, bool archived) async {
    final Database db = await _openDb();
    await db.update(
      'courses',
      {'archived': archived ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
