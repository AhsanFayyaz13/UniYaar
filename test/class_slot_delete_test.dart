// Checks on a real SQLite database (sqflite_common_ffi) that deleting a
// class time keeps the attendance already marked for it (SPEC §7:
// attendance.slot_id is ON DELETE SET NULL).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:uniyaar/db/app_database.dart';
import 'package:uniyaar/models/class_slot.dart';
import 'package:uniyaar/models/course.dart';
import 'package:uniyaar/repositories/attendance_repo.dart';
import 'package:uniyaar/repositories/course_repo.dart';
import 'package:uniyaar/repositories/settings_repo.dart';
import 'package:uniyaar/repositories/timetable_editor_repo.dart';

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    final Directory folder = Directory.systemTemp.createTempSync('uniyaar_');
    await databaseFactory.setDatabasesPath(folder.path);
  });

  tearDownAll(() async {
    await AppDatabase.close();
  });

  test('Deleting a class time keeps its attendance', () async {
    await AppDatabase.eraseAllData();
    final int courseId = await CourseRepo().saveCourse(
      const Course(name: 'MAD', creditHours: 3, color: 0xff123456),
    );
    final TimetableEditorRepo timetable = TimetableEditorRepo();
    final int slotId = await timetable.saveClassSlot(
      ClassSlot(
        courseId: courseId,
        weekday: DateTime.tuesday,
        startTime: '13:45',
        endTime: '14:40',
      ),
    );
    await AttendanceRepo(settingsRepo: SettingsRepo()).markOccurrence(
      courseId: courseId,
      slotId: slotId,
      date: DateTime(2026, 12, 15),
      status: 'present',
    );

    await timetable.deleteClassSlot(slotId);

    expect(await timetable.getClassSlots(courseId: courseId), isEmpty);
    final Database db = await AppDatabase.instance();
    final List<Map<String, Object?>> rows = await db.query('attendance');
    expect(rows, hasLength(1));
    expect(rows.single['slot_id'], isNull);
    expect(rows.single['status'], 'present');
  });
}
