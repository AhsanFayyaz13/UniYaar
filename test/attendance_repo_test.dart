// Tests Auto-present persistence without requiring a platform SQLite plugin.

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'package:uniyaar/models/class_slot.dart';
import 'package:uniyaar/repositories/attendance_repo.dart';
import 'package:uniyaar/repositories/settings_repo.dart';
import 'package:uniyaar/utils/constants.dart';

void main() {
  test(
    'Materializes finished classes without replacing existing marks',
    () async {
      final _MemoryDatabase db = _MemoryDatabase(
        settings: _autoSettings(),
        slots: [
          ClassSlot(
            id: 1,
            courseId: 7,
            weekday: DateTime.monday,
            startTime: '13:45',
            endTime: '14:40',
          ).toMap(),
        ],
      );
      final AttendanceRepo repo = AttendanceRepo(
        openDb: () async => db,
        settingsRepo: SettingsRepo(openDb: () async => db),
      );
      final DateTime now = DateTime(2026, 9, 14, 14, 40);

      expect(await repo.materializeAutoPresent(now), 1);
      expect(db.attendance.single['status'], 'present');
      expect(db.attendance.single['source'], sourceAuto);
      expect(await repo.materializeAutoPresent(now), 0);

      db.attendance[0]['status'] = 'absent';
      db.attendance[0]['source'] = sourceManual;
      expect(await repo.materializeAutoPresent(now), 0);
      expect(db.attendance.single['status'], 'absent');
      expect(db.attendance.single['source'], sourceManual);
    },
  );
}

List<Map<String, Object?>> _autoSettings() {
  return [
    {'key': SettingsKeys.attendanceMode, 'value': attendanceModeAuto},
    {'key': SettingsKeys.autoPresentSince, 'value': '2026-09-14'},
    {'key': SettingsKeys.semesterStart, 'value': '2026-09-14'},
    {'key': SettingsKeys.semesterEnd, 'value': '2026-09-30'},
  ];
}

class _MemoryDatabase implements Database {
  final List<Map<String, Object?>> settings;
  final List<Map<String, Object?>> slots;
  final List<Map<String, Object?>> attendance;
  final List<Map<String, Object?>> daysOff;
  int _nextAttendanceId = 1;

  _MemoryDatabase({
    required this.settings,
    required this.slots,
    List<Map<String, Object?>>? attendance,
    List<Map<String, Object?>>? daysOff,
  }) : attendance = attendance ?? [],
       daysOff = daysOff ?? [];

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) async {
    if (table == 'settings') {
      final String key = whereArgs!.single as String;
      return settings
          .where((Map<String, Object?> row) => row['key'] == key)
          .map(
            (Map<String, Object?> row) => <String, Object?>{
              'value': row['value'],
            },
          )
          .toList();
    }

    final List<Map<String, Object?>> rows = switch (table) {
      'attendance' => attendance,
      'days_off' => daysOff,
      _ => throw ArgumentError.value(table, 'table', 'Unexpected table.'),
    };
    final String start = whereArgs![0] as String;
    final String end = whereArgs[1] as String;
    return rows
        .where((Map<String, Object?> row) {
          final String date = row['date'] as String;
          return date.compareTo(start) >= 0 && date.compareTo(end) <= 0;
        })
        .map(Map<String, Object?>.from)
        .toList();
  }

  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) async {
    return slots.map(Map<String, Object?>.from).toList();
  }

  @override
  Future<T> transaction<T>(
    Future<T> Function(Transaction transaction) action, {
    bool? exclusive,
  }) {
    return action(_MemoryTransaction(this));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MemoryTransaction implements Transaction {
  final _MemoryDatabase _database;

  const _MemoryTransaction(this._database);

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    if (table != 'attendance') {
      throw ArgumentError.value(table, 'table', 'Unexpected table.');
    }

    final int existingIndex = _database.attendance.indexWhere(
      (Map<String, Object?> row) =>
          row['course_id'] == values['course_id'] &&
          row['slot_id'] == values['slot_id'] &&
          row['date'] == values['date'],
    );
    if (existingIndex >= 0) {
      if (conflictAlgorithm == ConflictAlgorithm.ignore) {
        return 0;
      }
      throw StateError('The test database received an unexpected conflict.');
    }

    final int id = _database._nextAttendanceId++;
    _database.attendance.add({...values, 'id': id});
    return id;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
