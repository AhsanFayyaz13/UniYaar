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

---

## Phase 1: Setup wizard, semester and Today (Track A, 13–16 Dec)

### What this phase does
The first time the app opens, a setup wizard collects the basics. After that, the **Today** tab shows the whole day at a glance: the semester week, the next class, today's classes with attendance buttons, tasks due soon, the bus and the attendance meters.

### Screens built
| Screen | File | Purpose | Main widgets |
|---|---|---|---|
| Startup gate | `lib/screens/setup/app_startup_gate.dart` | Opens the database; shows the wizard if `setup_done = 0`, otherwise the home shell | `FutureBuilder`, `ErrorState` |
| Setup wizard | `lib/screens/setup/setup_wizard_screen.dart` | About you (photo, name, degree, semester), semester dates, attendance rule, university rules, timetable, Classroom, notifications | `PageView`-style steps, `TextField`, date pickers, `SwitchListTile` |
| Today | `lib/screens/today/today_screen.dart` | Greeting, "Week N of M", exam countdown, next class, today's classes with Present / Absent / Cancelled, tasks due soon, bus card, attendance meters (short courses first) | `RefreshIndicator`, `ListView`, `Card`, `AttendanceMeterCard`, `BusScheduleCard`, `SourceBadge`, `FloatingActionButton` |
| About you | `lib/screens/settings/profile_screen.dart` | Edit name, degree, batch, photo | `StudentProfileFields`, `ProfileAvatar` |

### Tables read and written
`settings` (semester dates, rule, profile, `setup_done`), `courses`, `class_slots`, `days_off`, `attendance`, `tasks`.

### Key logic
**Semester week** (`lib/logic/semester.dart`, SPEC §6.5): `week = floor(daysSince(start) / 7) + 1`.
- Example: the semester starts on 14 Sep. On 14 Sep → week 1; on 21 Sep → 8th day after → floor(7/7)+1 = **week 2**.

**Class occurrences** (`lib/logic/schedule.dart`): turns weekly slots ("Monday 13:45–15:35") into real dated classes for a given day. It skips days off and dates outside the semester. Today, reminders and auto-present all use this one function, so they always agree.

**Friendly time labels** (`lib/logic/time_labels.dart`): "in 12 min", "Due tomorrow 14:00", "Overdue".

### Reliability points
- Every section of Today loads inside `try/catch`. If one part fails (e.g. bus data), the rest of the screen still shows (`ErrorState` with "Try again").
- The automatic Classroom sync on Today runs silently in the background. A failure never shows an error on Today and never deletes saved tasks.

### Standards (SPEC §15)
ISO 8601 dates; Material Design 3; WCAG 2.2 AA (48 dp buttons, status in words not only colour); ISO/IEC 25010 reliability (no crash on empty data).

---

## Phase 2: Courses, manual timetable and days off (Track B, 13 Dec)

### Screens built
| Screen | File | Purpose | Main widgets |
|---|---|---|---|
| Courses tab | `lib/screens/courses/courses_screen.dart` | Lists courses; shows archived ones on request | `ListView`, `ListTile`, `EmptyState` |
| Course form | `lib/screens/courses/course_form_screen.dart` | Add/edit name, code, credit hours, colour, own attendance rule and reminder minutes | `Form`, `TextFormField`, colour chips |
| Course detail | `lib/screens/courses/course_detail_screen.dart` | Tabs: Classes · Attendance · Marks · Tasks · Classroom | `DefaultTabController`, `TabBar`, `TabBarView` |
| Slot form | `lib/screens/courses/slot_form_sheet.dart` | Add, edit or delete a weekly class time; warns about overlaps | `showModalBottomSheet`, `DropdownButton`, time pickers |
| Timetable | `lib/screens/timetable/timetable_screen.dart` | Weekly view of all slots | `ListView` grouped by weekday |
| Days off | `lib/screens/timetable/days_off_screen.dart` | Holidays: every class that day counts as cancelled | date picker, `ListTile` |

### Tables
`courses`, `class_slots`, `days_off` (through `course_repo.dart` and `timetable_editor_repo.dart`).

### Key logic
**Overlap check** (`lib/logic/timetable.dart`): times are turned into minutes after midnight (13:45 → 825). Two slots on the same day overlap when `startA < endB` and `startB < endA`.
- Example: Mon 13:45–15:35 and Mon 15:00–16:00 → 825 < 960 and 900 < 935 → **overlap**, so the form warns.

**Archive instead of delete:** archiving hides a course but keeps its attendance and marks, so CGPA history is never lost.

---

## Phase 3: Timetable and exam date sheet import (Track B, 14–15 Dec)

### What this phase does
The student picks the university's real Excel timetable, chooses their batch (e.g. "BSCS F23 C"), reviews the classes and imports them. The exam date sheet works the same way and creates exam tasks.

### Test-first approach (good viva point)
Before any import screen was built, the parsers were tested against the **real university files** in `test/fixtures/`. A readable Python reference (`tools/reference_parser/ref_parser.py`) produced the expected answers in `expected_iiui_fcit_fall2026.json`: header row 7, 12 time slots, 18 batches, **215 class sessions**, and the exact sessions for BSCS F23 A/B/C. The Dart parser must reproduce them (`test/timetable_parser_test.dart`, `test/exam_sheet_parser_test.dart`).

### Files
| File | Role |
|---|---|
| `lib/services/timetable_import_service.dart` | Picks the file (`file_picker`) and turns each sheet into a grid of strings (`excel_community`, or CSV) |
| `lib/logic/csv_reader.dart` | CSV with commas, semicolons or tabs, quotes, UTF-8 or Windows encoding |
| `lib/logic/timetable_parser.dart` | Finds the layout and reads every class cell (pure) |
| `lib/logic/timetable_import_mapper.dart` | Groups sessions into courses; suggests short name and credit hours |
| `lib/logic/exam_sheet_parser.dart`, `exam_import_mapper.dart` | Reads exams, matches batch and course |
| `lib/logic/import_extras.dart` | Remembers courses taken outside your own batch |
| `lib/repositories/timetable_import_repo.dart` | Saves the reviewed result |
| `lib/screens/timetable/timetable_import_screen.dart` | Steps: file → batch → classes → review → import |

### Key logic, step by step (SPEC §6.8)
1. **Merged cells:** a merged range gives its top-left value to every cell. That is how "Monday" in A9:A26 reaches every row.
2. **Header row:** the first row with 3 or more time ranges like "8:30 am - 09:25 am".
3. **Each class cell** → course code, type, room and teacher:
   - Code: letters + 3 digits, normalised: `CS-322` → `CS322`, `Phy 251` → `PHY251`.
   - No code → not a class (lunch, meetings).
   - Room: the **last** room match, normalised `R21` → `R021`.
   - Teacher: a title (Dr, Mr, Ms, Prof, Engr …) plus the name.
4. **Double slots merge:** neighbouring columns with the same code and type become one class. Example: I21 + J21 PDC → **Mon 13:45–15:35**.
5. **Suggested credit hours** = lecture slots + lab slots ÷ 3, rounded to 0.5. Example: 3 lectures + 3 lab slots → 3 + 1 = **4**.

**Exam sheet** (SPEC §6.12):
- Times without am/pm: hours 1–7 are pm. "2:30 -4:00" → **14:30–16:00**.
- Batch match: "BSCS F23", "BSCS F23/BSIT F23" and "BSCS F23 (C)" match BSCS F23 C; "BSCS F23 (A)" doesn't.
- Course without a code: matched by name similarity (Dice coefficient ≥ 0.75), which catches typos like "E-Comerce" vs "E-Comerece".
- Each exam becomes a task with `external_id = "exam:mid:CS322:2026-10-26:08:45"`, so a re-import updates it instead of duplicating it.

**Re-import keeps attendance:** imported slots are deleted and re-created, but `attendance.slot_id` uses `ON DELETE SET NULL`, so the student's attendance history stays.

### Standards
Excel OOXML and CSV (RFC 4180); test-driven development against real data; errors listed, never a crash.

---

## Phase 4: Attendance meter and automation (Track A, 15–16 Dec)

### Screens and widgets
| Item | File | Purpose |
|---|---|---|
| Attendance meter card | `lib/widgets/attendance_meter_card.dart` | %, progress bar with a marker at 75%, "Attended X of Y", "You can miss N more" or "Short: attend the next M" |
| Course attendance tab | `lib/screens/courses/course_attendance_tab.dart` | Every mark, newest first; tap to change it |
| Today buttons | `today_screen.dart` | Present / Absent / Cancelled for each of today's classes |

### Tables
`attendance` (`status` present/absent/cancelled, `source` manual/notification/auto, UNIQUE course+slot+date).

### Key logic: the meter (`lib/logic/attendance.dart`, SPEC §6.1)
- `held` = present + absent (cancelled and days off don't count). `percent = attended / held × 100`.
- IIUI rule is **strict**: attendance must be **more than 75%**, so `attended / held > 0.75`.
- **Can miss:** count k = 0, 1, 2 … while `attended / (held + k + 1) > 0.75`.
- **Must attend:** the smallest k where `(attended + k) / (held + k) > 0.75`.

**Worked example (strict, IIUI):** 19 of 26 = 73.1%, short.
- k = 2: 21/28 = exactly 75% → not more than 75%, still short.
- k = 3: 22/29 = 75.9% → OK. So the card says **"Short: attend the next 3"**.

Another: 21/26 = 80.8% → can miss **1** (21/27 = 77.8% OK, 21/28 = 75% not OK).

### Automation (SPEC §6.10)
- **Ask me mode:** when a class ends, a notification asks "Did you attend PDC (13:45–15:35)?" with Present / Absent / Cancelled buttons. The tap is handled by `handleAttendanceNotificationResponse` in `notification_service.dart`, a top-level `@pragma('vm:entry-point')` function. It runs even when the app is closed, opens the database in the background and saves the mark (`source = 'notification'`). The logic is in `lib/services/attendance_automation.dart` and `lib/logic/attendance_prompts.dart`.
- **Auto-present mode:** `materializeAutoPresent(now)` in `attendance_repo.dart` marks every ended class with no record as present (`source = 'auto'`, shown with an "auto" badge). The student can change any of them to Absent.

---

## Phase 5: Tasks, reminders and notifications (Tracks A and C, 13–15 Dec)

### Screens
| Screen | File | Purpose | Main widgets |
|---|---|---|---|
| Tasks tab | `lib/screens/tasks/tasks_screen.dart` | Upcoming and Done tabs, Classroom filter, "New" badge, tick to finish, Reconnect banner if Google sign-in expired | `TabBar`, `CheckboxListTile`, `FilterChip`, `RefreshIndicator` |
| Task form | `lib/screens/tasks/task_form_screen.dart` | Add or edit your own task; for Classroom tasks only notes and reminders change | `Form`, date and time pickers, `SwitchListTile` |
| Course tasks tab | `lib/screens/courses/course_tasks_tab.dart` | One course's tasks | `ListView` |

### Notifications (`lib/services/notification_service.dart`, SPEC §6.6)
This is the only file that uses `flutter_local_notifications`. `rescheduleAll()` runs on app start, resume and after any change:
1. Cancel a whole group of reminders.
2. Schedule one-off reminders for the next 7 days (rolling window).

| Reminder | Rule | ID range |
|---|---|---|
| Class | `reminder_minutes` before (course setting or global, default 10) | 1,000,000 + slotId × 10 + dayOffset |
| Task | 1 day before and 2 hours before | 2,000,000 + taskId × 10 + k |
| After-class question | at the class end time | 5,000,000 + slotId × 10 + dayOffset |
| Bus | 15 minutes before the chosen bus | 6,000,000 + departureId × 10 + dayOffset |

- Example ID: slot 12, two days from today (dayOffset 2) → class reminder **1,000,122**. Fixed ranges mean cancelling one group never cancels another.
- **Battery-friendly:** `inexactAllowWhileIdle` by default. Only when "Precise reminders" is on and Android has granted the permission does it use `exactAllowWhileIdle`. `USE_EXACT_ALARM` is never declared.
- Reminders survive a phone restart (boot receiver, `RECEIVE_BOOT_COMPLETED`).

### Standards
Android 13 notification permission (asked after an explanation); Android 12+ exact-alarm rules.

---

## Phase 6: Google Classroom sync (Track C, 12–20 Dec)

### What this phase does
Optional and **read-only**. After the student taps Connect, the app reads their Classroom classes and coursework and turns due dates into tasks with reminders. Data never leaves the phone.

### Files
| File | Role |
|---|---|
| `lib/services/classroom_service.dart` | The **only** file using Google packages: sign-in, tokens, Classroom API calls, friendly error messages |
| `lib/services/classroom_sync_coordinator.dart` | Runs a sync for every connected account, saves results, reschedules reminders |
| `lib/logic/classroom_mapper.dart` | Pure: Classroom JSON → local tasks and links |
| `lib/logic/classroom_items.dart` | Pure: coursework status ("Turned in", "Returned 18/20", "Missing"), materials, announcements |
| `lib/repositories/classroom_repo.dart` | Tables `classroom_links` and `classroom_items` |
| `lib/widgets/classroom_connection_card.dart` | Connect, add another account, choose courses, sync, reconnect, disconnect |
| `lib/screens/classroom/classroom_course_picker_screen.dart` | "Which of these are your courses this semester?" |
| `lib/screens/courses/course_classroom_tab.dart`, `lib/widgets/classroom_items_view.dart` | Coursework, materials and announcements per course |

### Security and privacy design (very likely viva questions)
- **OAuth 2.0, least privilege:** only read-only scopes (`classroom.courses.readonly`, `coursework.me.readonly`, `student-submissions.me.readonly`, `courseworkmaterials.readonly`, `announcements.readonly`). The app cannot post, submit or change anything.
- **Asked only when the student taps Connect**, never at app start.
- **Limited Use:** Classroom data is used only for tasks and reminders on this phone (Google API Services User Data Policy). No server of our own.
- **Silent sync:** on app open, if the last sync is more than 30 minutes old, each account syncs without showing anything. A failure (offline, expired login, blocked by the university) never deletes local data and never crashes the app.
- **Published privacy policy:** https://ahsanfayyaz13.github.io/uniyaar-site/privacy.html (required by Google for production).

### Key logic, step by step
1. `courses.list(studentId: 'me', courseStates: ACTIVE)` → save each class in `classroom_links`.
2. The student ticks this semester's classes. A ticked class is linked to the app course with the same name or code; otherwise it stays "Classroom only".
3. For each ticked class, `courseWork.list` → each item with a due date becomes a task, `external_id = courseWork.id` (so syncing again updates, never duplicates).
   - Due time: Classroom gives **UTC**. Example: due 2026-12-20, 18:59 UTC → **23:59 Pakistan time** (UTC+5). No time given → 23:59 local.
   - Kind: "quiz" if it's a question or the title has "quiz"/"test"; otherwise "assignment".
4. `studentSubmissions.list` → `TURNED_IN` or `RETURNED` ticks the task as done and cancels its reminders.
5. Classroom tasks that disappeared and aren't done are removed (the teacher deleted them).

### Database version 2 (`onUpgrade`)
Adding several Google accounts needed a schema change, so the database went from **version 1 to 2**. `upgradeToVersion2` adds the `account_email` column and the `classroom_items` table, and moves the old single account into the new list. Phones with version 1 keep all their data.

### Testing-mode limit
While the Google consent screen was in "Testing", Google expired the login after 7 days. On 21 Dec the app was published to "In production", so logins stay connected.

---

## Phase 7: Marks, "What do I need?", GPA and CGPA (Track C, 16–17 Dec)

### Screens
| Screen | File | Purpose |
|---|---|---|
| Marks tab | `lib/screens/grades/marks_tab.dart` | Components with marks, current % and letter |
| Add marks | `lib/screens/grades/add_marks_sheet.dart` | e.g. Quiz 1: 8/10 |
| Component form | `lib/screens/grades/component_form_sheet.dart` | e.g. split Sessional 25 into Quizzes 10 + Assignments 15 |
| What do I need? | `lib/screens/grades/what_do_i_need_screen.dart` | For each letter: Secured, Not possible, or marks needed in the final |
| Grades tab | `lib/screens/grades/grades_screen.dart` | Each course's letter, projected GPA and CGPA, probation notice |
| Previous semesters | `lib/screens/grades/prev_semester_sheet.dart` | Past GPA + credits, for CGPA |
| Grading scale | `lib/screens/settings/grading_scale_screen.dart` | Edit the scale or reset to IIUI / HEC |

### Tables
`components`, `marks`, `grade_scale`, `prev_semesters`, `courses.actual_grade` (through `marks_repo.dart`).

### IIUI rules used (SPEC §6.0)
Marks split Sessional 25 · Mid 25 · Final 50; pass 50%; A ≥ 80 (4.00), B+ ≥ 75 (3.50), B ≥ 70 (3.00), C+ ≥ 65 (2.50), C ≥ 60 (2.00), D+ ≥ 55 (1.50), D ≥ 50 (1.00), F (0.00).

### Key logic: "What do I need?" (`lib/logic/grades.dart`, SPEC §6.2)
- Each marked component: `earned = weight × obtained / total`.
- Current % = `earned / weight done × 100`.
- Needed for a letter = `(letter minimum − earned) / remaining weight × 100`. ≤ 0 → "Secured"; > 100 → "Not possible".

**Worked example (PDC):** Quizzes 15 + Assignments 10 + Mid 25 are marked, earning 32.75 out of 50.
- Current = 32.75 / 50 × 100 = **65.5% (C+)**.
- For an A (80): (80 − 32.75) / 50 × 100 = 94.5% of the final → final out of 100 → **95/100**.
- For a B (70): (70 − 32.75) / 50 × 100 = 74.5% → **75/100**.
- To pass (D, 50): (50 − 32.75) / 50 × 100 = 34.5% → **35/100**.

### Key logic: GPA and CGPA (`lib/logic/gpa.dart`, SPEC §6.3)
- Letter: the first row of the scale where `percent ≥ minimum`, so 79.99% is B+ and 80% is A.
- `GPA = Σ(points × credits) / Σ credits`, leaving out W and I.
- `CGPA = (Σ prev GPA × prev credits + Σ points × credits) / (Σ prev credits + Σ credits)`.

**Worked example:** this semester A (4.00) in a 3-credit course and C+ (2.50) in a 3-credit course → GPA = (12 + 7.5) / 6 = **3.25**. Previous: 60 credits at CGPA 3.00 → CGPA = (180 + 19.5) / 66 = **3.02**.
- Projected CGPA below 2.00 shows the IIUI probation notice.

---

## Phase 8: Bus routes and reminders (Track B, 16–17 Dec)

### Screens
| Screen | File | Purpose |
|---|---|---|
| Bus | `lib/screens/bus/bus_screen.dart` | Saved routes and today's suggested buses |
| Route form | `lib/screens/bus/bus_route_form_screen.dart` | Route, my stop, travel time, departures |
| Bus import | `lib/screens/bus/bus_import_screen.dart` | Import a Route · Direction · Stop · Time · Days list |
| Bus card | `lib/widgets/bus_schedule_card.dart` | On Today and Bus |

### Tables
`bus_routes`, `bus_departures` (`direction` CHECK to_campus/from_campus).

### Key logic (`lib/logic/bus.dart`, `bus_schedule.dart`, SPEC §6.11)
- **Bus to campus:** the **latest** bus with `departure + travel + 10 min ≤ first class`.
  - Example: buses 07:10, 10:15, 12:30, 14:30; travel 45 min; first class 13:45 → 12:30 + 45 + 10 = 13:25 ≤ 13:45 → **take 12:30**.
  - If none fits, the earliest is shown with "You may be late".
- **Bus home:** the first bus at or after the last class end + 5 min walk. Example: class ends 19:15 → 19:20 → **19:30** bus.
- Only on days that have classes; cancelled classes and days off are ignored.

---

## Phase 9: Settings, profile, theme and release (All, 17–21 Dec)

### Screens
| Screen | File | Purpose |
|---|---|---|
| More tab | `lib/screens/more/more_screen.dart` | Profile card and links: Timetable, Bus, Google Classroom, Settings, Privacy |
| Settings | `lib/screens/settings/settings_screen.dart` | Semester, attendance rule and mode, reminders, Precise reminders, Classroom, appearance (System/Light/Dark), Erase all data |

- **Theme provider** (`lib/providers/theme_provider.dart`): a `ChangeNotifier` that saves the Appearance choice in `settings` and tells `MaterialApp` to redraw.
- **Erase all data:** closes and deletes the database and disconnects Classroom; the app restarts at the setup wizard.
- **Profile photo** (`lib/services/profile_photo_service.dart`): copied into the app's private folder; never uploaded.

### Testing summary
- `flutter analyze`: no issues.
- `flutter test`: **247 tests pass**, in about 50 test files: pure logic (attendance, grades, GPA, parsers against the real university files, Classroom mapper, bus, reminders), repositories with an in-memory database, and widget tests for the main screens (including layout-overflow checks on small screens).

### Release
- APK built with `flutter build apk --release --dart-define=GOOGLE_SERVER_CLIENT_ID=…`, output `build/app/outputs/flutter-apk/app-release.apk`.
- Version 1.0.0 (Semantic Versioning).
- Google consent screen published to production with a public homepage and privacy policy (GitHub Pages).
- Source code in a private GitHub repository with one branch per track (`track-a-core`, `track-b-timetable`, `track-c-classroom`) merged into `main`.

### Standards applied across the project (SPEC §15)
| Area | Standard | Where |
|---|---|---|
| Requirements | ISO/IEC/IEEE 29148, user stories, MoSCoW | `docs/SPEC.md` |
| Quality | ISO/IEC 25010 (reliability, usability, maintainability) | Friendly errors, no crash on empty data, 247 tests |
| University rules | IIUI UG Academic Regulations (Fall 2023) | Grade table, attendance > 75%, 25/25/50 split |
| Authorisation | OAuth 2.0, least privilege, read-only | Classroom |
| Google data | API Services User Data Policy, Limited Use | Classroom data stays on the phone |
| Privacy | Privacy by design, GDPR data minimisation | No backend, no analytics |
| Mobile security | OWASP MASVS | App-private SQLite, parameterised SQL, HTTPS only |
| Data | ISO 8601, SQL 3NF, OOXML and CSV (RFC 4180) | Database and importers |
| UI | Material Design 3, WCAG 2.2 AA | Theme, 48 dp targets, dark mode |
| Code | Effective Dart, `flutter_lints`, SemVer, Git branches | Whole codebase |
