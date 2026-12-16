// Reads cancelled class occurrences needed to plan bus reminders.

import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';

class AttendanceRepo {
  final Future<Database> Function() _openDb;

  AttendanceRepo({Future<Database> Function()? openDb})
    : _openDb = openDb ?? AppDatabase.instance;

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
}
