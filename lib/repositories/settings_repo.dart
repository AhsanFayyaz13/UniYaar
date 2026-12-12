// Reads and writes the key-value `settings` table (SPEC §7).
// Used by the setup wizard, Settings screen and every feature that needs a setting.
// Keys are in utils/constants.dart (SettingsKeys).

import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';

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
    await db.insert(
      'settings',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> setInt(String key, int value) => setString(key, value.toString());

  Future<void> setDouble(String key, double value) => setString(key, value.toString());

  Future<void> setBool(String key, bool value) => setString(key, value ? '1' : '0');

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
