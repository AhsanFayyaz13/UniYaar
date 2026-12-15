// Reads and writes the key-value `settings` table (SPEC §7).
// Used by the setup wizard, Settings screen and every feature that needs a setting.
// Keys are in utils/constants.dart (SettingsKeys).

import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../utils/constants.dart';

class SettingsRepo {
  // The database is passed in, so tests or the background isolate can give their own.
  final Future<Database> Function() _openDb;

  SettingsRepo({Future<Database> Function()? openDb})
    : _openDb = openDb ?? AppDatabase.instance;

  /// Returns the text value, or null if the key isn't set.
  Future<String?> getString(String key) async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
    );
    if (rows.isEmpty) {
      return null;
    }
    return rows.first['value'] as String;
  }

  Future<int?> getInt(String key) async {
    final String? value = await getString(key);
    if (value == null) {
      return null;
    }
    return int.tryParse(value);
  }

  Future<double?> getDouble(String key) async {
    final String? value = await getString(key);
    if (value == null) {
      return null;
    }
    return double.tryParse(value);
  }

  /// Booleans are stored as '1' (true) and '0' (false).
  Future<bool> getBool(String key, {bool defaultValue = false}) async {
    final String? value = await getString(key);
    if (value == null) {
      return defaultValue;
    }
    return value == '1';
  }

  /// Inserts the key, or replaces its value if it already exists.
  Future<void> setString(String key, String value) async {
    final Database db = await _openDb();
    await db.insert('settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> setInt(String key, int value) =>
      setString(key, value.toString());

  Future<void> setDouble(String key, double value) =>
      setString(key, value.toString());

  Future<void> setBool(String key, bool value) =>
      setString(key, value ? '1' : '0');

  /// Saves related settings together so a partial update is never visible.
  Future<void> saveSettings(Map<String, String> values) async {
    final Database db = await _openDb();
    await db.transaction((Transaction transaction) async {
      for (final MapEntry<String, String> entry in values.entries) {
        await transaction.insert('settings', {
          'key': entry.key,
          'value': entry.value,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  /// Saves first-run settings and the selected preset as one database transaction.
  Future<void> saveInitialSetup({
    required String semesterName,
    required String semesterStart,
    required String semesterEnd,
    required double attendanceRule,
    required String attendanceMode,
    required bool attendanceStrict,
    required String rulesPreset,
    required List<GradePresetRow>? gradeScale,
    required String? autoPresentSince,
  }) async {
    final Database db = await _openDb();
    await db.transaction((Transaction transaction) async {
      final Map<String, String> values = {
        SettingsKeys.semesterName: semesterName,
        SettingsKeys.semesterStart: semesterStart,
        SettingsKeys.semesterEnd: semesterEnd,
        SettingsKeys.attendanceRule: attendanceRule.toString(),
        SettingsKeys.attendanceMode: attendanceMode,
        SettingsKeys.attendanceStrict: attendanceStrict ? '1' : '0',
        SettingsKeys.rulesPreset: rulesPreset,
        SettingsKeys.setupDone: '1',
      };

      for (final MapEntry<String, String> entry in values.entries) {
        await transaction.insert('settings', {
          'key': entry.key,
          'value': entry.value,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }

      if (autoPresentSince == null) {
        await transaction.delete(
          'settings',
          where: 'key = ?',
          whereArgs: [SettingsKeys.autoPresentSince],
        );
      } else {
        await transaction.insert('settings', {
          'key': SettingsKeys.autoPresentSince,
          'value': autoPresentSince,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }

      if (gradeScale != null) {
        await transaction.delete('grade_scale');
        for (final GradePresetRow row in gradeScale) {
          await transaction.insert('grade_scale', {
            'letter': row.letter,
            'min_percent': row.minPercent,
            'points': row.points,
          });
        }
      }
    });
  }

  Future<void> remove(String key) async {
    final Database db = await _openDb();
    await db.delete('settings', where: 'key = ?', whereArgs: [key]);
  }

  /// All settings as a map, e.g. for the Settings screen.
  Future<Map<String, String>> getAll() async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query('settings');
    final Map<String, String> result = {};
    for (final Map<String, Object?> row in rows) {
      result[row['key'] as String] = row['value'] as String;
    }
    return result;
  }
}
