// Opens the UniYaar SQLite database and creates every table from SPEC §7.
// Shared by all features (all tracks). Change the schema only after the
// group agrees, and then raise the version and add an onUpgrade step.

import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../utils/constants.dart';

class AppDatabase {
  static const String fileName = 'uniyaar.db';
  static const int version = 1;

  // One shared connection for the whole app.
  static Database? _db;

  /// Returns the open database, opening it the first time.
  static Future<Database> instance() async {
    if (_db != null) {
      return _db!;
    }
    final String folder = await getDatabasesPath();
    _db = await openDatabase(
      join(folder, fileName),
      version: version,
      onConfigure: _onConfigure,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    return _db!;
  }

  /// Closes the connection (used by "Erase all data" and tests).
  static Future<void> close() async {
    if (_db != null) {
      await _db!.close();
      _db = null;
    }
  }

  /// Closes and deletes the local database for the confirmed erase-data action.
  static Future<void> eraseAllData() async {
    final String path = join(await getDatabasesPath(), fileName);
    await close();
    await deleteDatabase(path);
  }

  // Foreign keys are off by default in SQLite, so turn them on for every connection.
  static Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  static Future<void> _onCreate(Database db, int version) async {
    for (final String sql in createTableStatements) {
      await db.execute(sql);
    }
    await insertDefaults(db);
  }

  // No upgrades yet: version 1 is the first schema.
  // Example for later: if (oldVersion < 2) { await db.execute('ALTER TABLE ...'); }
  static Future<void> _onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {}

  /// Fills the default settings and the IIUI grade table (SPEC §6.0, §6.3).
  static Future<void> insertDefaults(DatabaseExecutor db) async {
    for (final MapEntry<String, String> entry in defaultSettings.entries) {
      await db.insert('settings', {
        'key': entry.key,
        'value': entry.value,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    for (final GradePresetRow row in iiuiGradeScale) {
      await db.insert('grade_scale', {
        'letter': row.letter,
        'min_percent': row.minPercent,
        'points': row.points,
      });
    }
  }

  /// Every CREATE TABLE statement from SPEC §7, in an order that respects foreign keys.
  static const List<String> createTableStatements = [
    '''
CREATE TABLE settings (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL)''',
    '''
CREATE TABLE grade_scale (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  letter TEXT NOT NULL UNIQUE,
  min_percent REAL NOT NULL,
  points REAL NOT NULL)''',
    '''
CREATE TABLE courses (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  short_name TEXT,
  code TEXT,
  section TEXT,
  credit_hours REAL NOT NULL,
  instructor TEXT,
  room TEXT,
  color INTEGER NOT NULL,
  attendance_rule REAL,
  reminder_minutes INTEGER,
  actual_grade TEXT,
  repeat_old_grade TEXT,
  source TEXT NOT NULL DEFAULT 'manual',
  archived INTEGER NOT NULL DEFAULT 0)''',
    '''
CREATE TABLE class_slots (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  course_id INTEGER NOT NULL REFERENCES courses(id) ON DELETE CASCADE,
  weekday INTEGER NOT NULL CHECK (weekday BETWEEN 1 AND 7),
  start_time TEXT NOT NULL,
  end_time TEXT NOT NULL,
  room TEXT,
  teacher TEXT,
  kind TEXT NOT NULL DEFAULT 'lecture',
  source TEXT NOT NULL DEFAULT 'manual')''',
    '''
CREATE TABLE attendance (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  course_id INTEGER NOT NULL REFERENCES courses(id) ON DELETE CASCADE,
  slot_id INTEGER REFERENCES class_slots(id) ON DELETE SET NULL,
  date TEXT NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('present','absent','cancelled')),
  source TEXT NOT NULL DEFAULT 'manual',
  UNIQUE (course_id, slot_id, date))''',
    '''
CREATE TABLE days_off (
  date TEXT PRIMARY KEY,
  reason TEXT)''',
    '''
CREATE TABLE components (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  course_id INTEGER NOT NULL REFERENCES courses(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  weight REAL NOT NULL,
  planned_total REAL,
  sort INTEGER NOT NULL DEFAULT 0)''',
    '''
CREATE TABLE marks (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  component_id INTEGER NOT NULL REFERENCES components(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  obtained REAL NOT NULL,
  total REAL NOT NULL CHECK (total > 0),
  date TEXT)''',
    '''
CREATE TABLE tasks (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  course_id INTEGER REFERENCES courses(id) ON DELETE CASCADE,
  kind TEXT NOT NULL,
  title TEXT NOT NULL,
  due_at TEXT NOT NULL,
  end_at TEXT,
  location TEXT,
  notes TEXT,
  done INTEGER NOT NULL DEFAULT 0,
  done_at TEXT,
  hidden INTEGER NOT NULL DEFAULT 0,
  remind_day_before INTEGER NOT NULL DEFAULT 1,
  remind_two_hours INTEGER NOT NULL DEFAULT 1,
  source TEXT NOT NULL DEFAULT 'manual',
  external_id TEXT UNIQUE,
  link TEXT)''',
    '''
CREATE TABLE classroom_links (
  classroom_course_id TEXT PRIMARY KEY,
  classroom_name TEXT NOT NULL,
  classroom_section TEXT,
  course_id INTEGER REFERENCES courses(id) ON DELETE SET NULL,
  ignored INTEGER NOT NULL DEFAULT 0)''',
    '''
CREATE TABLE prev_semesters (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  gpa REAL NOT NULL,
  credit_hours REAL NOT NULL)''',
    '''
CREATE TABLE bus_routes (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  my_stop TEXT,
  reminder_minutes INTEGER NOT NULL DEFAULT 15,
  travel_minutes INTEGER NOT NULL DEFAULT 45,
  enabled INTEGER NOT NULL DEFAULT 1)''',
    '''
CREATE TABLE bus_departures (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  route_id INTEGER NOT NULL REFERENCES bus_routes(id) ON DELETE CASCADE,
  direction TEXT NOT NULL CHECK (direction IN ('to_campus','from_campus')),
  stop TEXT NOT NULL,
  time TEXT NOT NULL,
  weekdays TEXT NOT NULL DEFAULT '1,2,3,4,5')''',
    // Could tables (created now so every track shares one schema)
    '''
CREATE TABLE expenses (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  amount INTEGER NOT NULL CHECK (amount > 0),
  category TEXT NOT NULL,
  note TEXT,
  date TEXT NOT NULL)''',
    '''
CREATE TABLE focus_sessions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  course_id INTEGER REFERENCES courses(id) ON DELETE SET NULL,
  started_at TEXT NOT NULL,
  planned_minutes INTEGER NOT NULL,
  actual_minutes INTEGER NOT NULL,
  completed INTEGER NOT NULL)''',
  ];
}
