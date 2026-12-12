# UniYaar: report notes

Plain-English notes for each phase, written so any group member can present them in the viva and paste them into the report.

---

## Phase 0: Database and app shell (Track A, 12–13 Dec)

### What this phase does
Phase 0 is the foundation that all three tracks share. It does not add features yet. It creates:
- the Flutter project and its Android settings
- the SQLite database with every table the app will ever need
- a Dart model class for each table
- a repository for app settings
- the theme and app-wide constants
- the main screen with the bottom navigation bar and 5 empty tabs

Doing this first means Track B (timetable and bus) and Track C (Classroom and grades) build on the same tables, so their work fits together when we merge.

### Project and Android setup
| Item | Value | Why |
|---|---|---|
| Package name | `com.uniyaar.uniyaar` | Unique app id on Android; also used for the Google OAuth client later |
| App label | "UniYaar" | Name shown under the icon |
| `minSdk` | 24 (Android 7.0) | SPEC §9: supports older student phones |
| `compileSdk` | 37 | Required by `flutter_local_notifications` 23 |
| Core library desugaring | on | Lets the notification plugin use modern Java date APIs on old Android versions, for scheduled reminders |
| `INTERNET` permission | added | Used only by Google Classroom sync; there is no other network use and no backend of our own |

**Packages added (SPEC §9, Must):**
- storage: `sqflite`, `path`
- state: `provider`
- dates: `intl`, `timezone`, `flutter_timezone`
- reminders: `flutter_local_notifications`
- import: `file_picker`, `excel_community`
- Classroom: `google_sign_in`, `extension_google_sign_in_as_googleapis_auth`, `googleapis`
- links: `url_launcher`

### Screens built
| Screen | File | Purpose | Main widgets |
|---|---|---|---|
| Home shell | `lib/screens/home_shell.dart` | Holds the 5 tabs and switches between them | `Scaffold`, `NavigationBar` with 5 `NavigationDestination`s, `IndexedStack` |
| Today (placeholder) | `lib/screens/today/today_screen.dart` | Will show the day at a glance | `Scaffold`, `AppBar`, `EmptyState` |
| Courses (placeholder) | `lib/screens/courses/courses_screen.dart` | Will list courses | same |
| Tasks (placeholder) | `lib/screens/tasks/tasks_screen.dart` | Will list tasks and deadlines | same |
| Grades (placeholder) | `lib/screens/grades/grades_screen.dart` | Will show marks, GPA and CGPA | same |
| More (placeholder) | `lib/screens/more/more_screen.dart` | Will link to Timetable, Bus, Classroom, Settings and Privacy | same |

`EmptyState` (`lib/widgets/empty_state.dart`) is a reusable widget: an icon, a title and a message in the middle of the screen. Every list screen will use it when there's no data, so the app never shows a blank screen.

**Why `IndexedStack`?** It keeps all 5 tab screens alive and only shows the selected one. When the student switches from Tasks to Today and back, Tasks keeps its scroll position.

### How the app starts (`lib/main.dart`)
1. `WidgetsFlutterBinding.ensureInitialized()` prepares Flutter before we use plugins.
2. `AppDatabase.instance()` opens (or creates) the database file `uniyaar.db`. This happens inside `try/catch`: if it fails, the error is printed and the app still opens instead of crashing (SPEC §13, reliability).
3. `runApp(UniYaarApp())` starts the UI:
   - `MultiProvider` makes shared objects available to every screen. For now this is just `SettingsRepo`; later phases add `ChangeNotifier` providers.
   - `MaterialApp` applies the theme from `buildAppTheme()` and shows `HomeShell`.

### Database (`lib/db/app_database.dart`)
The database is SQLite, stored privately on the phone through `sqflite`. It has no server and no cloud copy.

**Tables created (SPEC §7), 15 in total:**

| Table | Holds | Notes |
|---|---|---|
| `settings` | key → value pairs (semester dates, attendance rule, reminder minutes, …) | Text values; read through `SettingsRepo` |
| `grade_scale` | letter, minimum %, grade points | Filled with the IIUI table on first run |
| `courses` | name, short name, code, credit hours, colour, optional rule overrides, source | `source` = manual or import |
| `class_slots` | weekly class times per course | `weekday` CHECK 1–7; deleted with its course (CASCADE) |
| `attendance` | one record per class occurrence | `status` CHECK present/absent/cancelled; `UNIQUE (course_id, slot_id, date)` stops duplicates |
| `days_off` | holiday dates | the date is the primary key |
| `components` | assessment parts of a course (Sessional, Mid, Final) | weights total 100 |
| `marks` | marks inside a component | `total > 0` CHECK |
| `tasks` | assignments, quizzes, exams | `external_id` UNIQUE so Classroom and exam re-imports never create duplicates |
| `classroom_links` | Classroom class → app course | |
| `prev_semesters` | earlier GPA + credits, for CGPA | |
| `bus_routes`, `bus_departures` | bus routes and times | `direction` CHECK to_campus/from_campus |
| `expenses`, `focus_sessions` | Could features | created now so the schema never has to change mid-project |

**Key design points (good viva answers):**
- **Foreign keys are switched on** with `PRAGMA foreign_keys = ON` in `onConfigure`. SQLite has them off by default, so without this line `ON DELETE CASCADE` would silently do nothing.
- **`ON DELETE CASCADE` vs `ON DELETE SET NULL`.** Deleting a course deletes its slots, attendance, components and marks (CASCADE). But deleting a *slot* only sets `attendance.slot_id` to NULL (SET NULL). That's why re-importing a timetable (which deletes and re-creates imported slots) keeps the student's attendance history.
- **Version 1 + `onUpgrade`.** The database records its schema version. If we change the schema later, we raise the version to 2 and add the change in `_onUpgrade`, so existing users keep their data.
- **3NF.** Each fact is stored once. For example, a slot stores `course_id`, not the course name, so renaming a course updates everywhere.
- **Defaults on first run** (`insertDefaults`):
  - Settings: attendance rule 0.75, strict = 1 (more than 75%), mode `ask`, reminders 10 minutes before, preset `iiui_ug_2023`, `setup_done` = 0.
  - The IIUI grade table: A 80 (4.00), B+ 75 (3.50), B 70 (3.00), C+ 65 (2.50), C 60 (2.00), D+ 55 (1.50), D 50 (1.00), F 0 (0.00).

### Models (`lib/models/`)
There is one plain Dart class per table: `Course`, `ClassSlot`, `AttendanceRecord`, `DayOff`, `Component`, `Mark`, `Task`, `ClassroomLink`, `PrevSemester`, `GradeRow`, `BusRoute`, `BusDeparture`, `Expense`, `FocusSession`.

Each has:
- `fromMap(Map)` to turn a database row into an object
- `toMap()` to turn the object back into a row

The rules:
- **Names:** SQL columns are snake_case (`credit_hours`); Dart fields are camelCase (`creditHours`).
- **Booleans:** SQLite has no boolean type, so `true/false` are stored as `1/0`, e.g. `done: map['done'] == 1`.
- **Numbers:** REAL columns are read with `(map['x'] as num).toDouble()`, because SQLite may return `3` (an int) for a REAL column holding 3.0.

**Worked example:**
- The row `{id: 1, name: 'Parallel and Distributed Computing', short_name: 'PDC', credit_hours: 3, color: 4283381477, archived: 0, …}` becomes `Course(id: 1, name: …, shortName: 'PDC', creditHours: 3.0, archived: false)`.
- `course.displayName` returns `'PDC'`.

### Settings repository (`lib/repositories/settings_repo.dart`)
All SQL for the `settings` table lives here. Screens never write SQL.
- `getString / getInt / getDouble / getBool(key)` read one value. They return null, or a default, if the key isn't set.
- `setString / setInt / setDouble / setBool(key, value)` insert the value, or replace it with `ConflictAlgorithm.replace`.
- **Every query is parameterised** (`where: 'key = ?', whereArgs: [key]`), so a value can never be read as SQL (OWASP, SQL injection).
- The database opener can be passed in. Later, the background notification handler (which runs in a separate isolate) can open its own connection and reuse the same repository code.

**Example:**
- `await settingsRepo.getDouble('attendance_rule')` returns `0.75` on a fresh install.
- `await settingsRepo.setInt('reminder_minutes', 15)` changes it to 15.

### Theme and constants
- **`lib/utils/theme.dart`:** Material 3 theme from SPEC §11.
  - seed colour indigo `#4F46E5`; status colours success `#16A34A`, warning `#D97706`, danger `#DC2626`
  - background `#F8FAFC`
  - 12 px rounded corners
  - buttons at least 48 dp tall (accessibility)
- **`lib/utils/constants.dart`:** has no Flutter imports, so the pure logic and the tests can use it.
  - setting keys and defaults
  - the 8-colour course palette
  - the IIUI and HEC grading presets
  - the IIUI default components (Sessional 25 · Mid 25 · Final 50)
  - the allowed values of the `source` and `kind` columns

### Tests (`test/`)
| Test file | What it checks |
|---|---|
| `constants_test.dart` | The IIUI grade table matches SPEC §6.3 exactly. The default components total 100. The default settings follow the IIUI rules. The palette has 8 colours |
| `models_test.dart` | Every model survives `toMap()` → `fromMap()` unchanged. Booleans are stored as 0/1. A REAL column returned as an int still reads as a double |
| `widget_test.dart` | The home shell shows the 5 tabs, and tapping Grades shows the Grades screen |

Result: `flutter analyze` reports no issues, and all 12 tests pass.

### Standards applied (SPEC §15)
- **Data:** SQL in 3NF; foreign keys with CASCADE / SET NULL; ISO 8601 date strings.
- **Security (OWASP MASVS-STORAGE):** data in app-private SQLite; parameterised SQL only; `INTERNET` is used only for Classroom.
- **Privacy by design:** no backend, no analytics.
- **UI:** Material Design 3. Accessibility from WCAG 2.2 AA: touch targets of at least 48 dp, and status shown in words.
- **Code:** Effective Dart and `flutter_lints` (`flutter analyze` clean); one comment at the top of every file saying what it does.
- **Reliability (ISO/IEC 25010):** the app opens even if the database fails; the DB has a `version` and an `onUpgrade` hook.
