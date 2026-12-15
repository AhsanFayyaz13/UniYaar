// Reads and saves class slots and days off for manual timetable editing.

import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../models/class_slot.dart';
import '../models/day_off.dart';

class TimetableEditorRepo {
  final Future<Database> Function() _openDb;

  TimetableEditorRepo({Future<Database> Function()? openDb})
    : _openDb = openDb ?? AppDatabase.instance;

  /// Returns saved slots, optionally limited to one course.
  Future<List<ClassSlot>> getClassSlots({int? courseId}) async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'class_slots',
      where: courseId == null ? null : 'course_id = ?',
      whereArgs: courseId == null ? null : [courseId],
      orderBy: 'weekday, start_time',
    );
    return rows.map(ClassSlot.fromMap).toList();
  }

  /// Inserts a new slot or updates an existing slot without replacing attendance.
  Future<int> saveClassSlot(ClassSlot slot) async {
    if (slot.weekday < DateTime.monday || slot.weekday > DateTime.sunday) {
      throw ArgumentError.value(
        slot.weekday,
        'weekday',
        'Must be 1 through 7.',
      );
    }
    final Database db = await _openDb();
    final Map<String, Object?> values = slot.toMap()..remove('id');
    final int? id = slot.id;
    if (id == null) {
      return db.insert('class_slots', values);
    }
    final int updated = await db.update(
      'class_slots',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
    if (updated == 0) {
      throw StateError('The class slot no longer exists.');
    }
    return id;
  }

  /// Deletes a slot; SQLite keeps its attendance history with a null slot ID.
  Future<void> deleteClassSlot(int id) async {
    final Database db = await _openDb();
    await db.delete('class_slots', where: 'id = ?', whereArgs: [id]);
  }

  /// Returns saved holidays in ISO date order.
  Future<List<DayOff>> getDaysOff() async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'days_off',
      orderBy: 'date',
    );
    return rows.map(DayOff.fromMap).toList();
  }

  /// Inserts or updates a holiday by its ISO date.
  Future<void> saveDayOff(DayOff dayOff) async {
    final Database db = await _openDb();
    await db.insert(
      'days_off',
      dayOff.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Removes a holiday by its ISO date.
  Future<void> deleteDayOff(String date) async {
    final Database db = await _openDb();
    await db.delete('days_off', where: 'date = ?', whereArgs: [date]);
  }
}
