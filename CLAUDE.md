# UniYaar: instructions for Claude Code

Docs, the reference parser and the website pages live outside the repo in `D:\ALL Projects\UniYaar-extras\` (moved 21 Dec 2026). Keep non-app files there.

## What this project is
**UniYaar** (tagline: "Your uni ka yaar"). Use the app name UniYaar in the UI, the Android label and every user-facing text.

An offline-first Flutter Android app for Pakistani university students. It:
- imports the timetable from the university's Excel file (pick your batch, e.g. "BSCS F23 C") and exams from the exam date sheet
- syncs deadlines from Google Classroom (read-only, optional)
- automates attendance (after-class notification actions, or auto-present) and shows the 75% attendance meter
- sends class, deadline and bus reminders
- calculates "What do I need in the final?" and GPA/CGPA

Money, focus timer and prayer times are optional (Could).

MAD course semester project, due 21 Dec 2026, group of 2 (Ahsan Fayyaz and Ahsan Zahid), working in **three parallel tracks** (SPEC §17).

**Read `../UniYaar-extras/docs/SPEC.md` before planning any phase.** It's the single source of truth: features (§3), formulas and rules (§6), schema (§7), architecture (§8), packages (§9), notices (§12), tests (§14) and build plan (§17).

## Hard constraints
- Every group member must be able to explain every line in a viva. Write simple, readable code: no clever one-liners, no unnecessary abstraction.
- **No backend of our own.** All data lives in local SQLite (`sqflite`). The only network use is Google Classroom sync, through `googleapis`. No Firebase, no analytics, no other HTTP calls.
- **Google Classroom is read-only.** Request only the read-only scopes in SPEC §6.9, only when the user taps Connect. Never send Classroom data anywhere; it's only for on-device tasks and reminders (Google API Services User Data Policy, Limited Use).
- Use only the packages in SPEC §9. Ask before adding anything else. Check each package's current README when adding it (`google_sign_in` 7 has a new API). No code generation (freezed, json_serializable, drift, build_runner), no other state-management libraries, no go_router.
- **All parsing, mapping and formulas live in `lib/logic/` as pure functions** (no Flutter, DB or network imports), with unit tests in `test/`. This covers: attendance, grades, gpa, semester, schedule, timetable_parser, exam_sheet_parser, classroom_mapper, bus.
- **Importers are test-first against the real files.**
  - `test/fixtures/` holds the university's real timetable and midterm date sheet, plus `expected_iiui_fcit_fall2026.json`.
  - `../UniYaar-extras/tools/reference_parser/ref_parser.py` is a readable Python reference of the same rules (SPEC §6.8 and §6.12); read it when porting to Dart, but don't ship it.
  - Build the import screens only after `timetable_parser` and `exam_sheet_parser` reproduce the expected JSON.
- **University rules come from SPEC §6.0 (IIUI official regulations).** Use its numbers exactly (grade table, pass 50%, attendance more than 75%, marks split 25/25/50). Don't invent or "fix" a rule; if something seems wrong, ask me.
- Notifications:
  - Use `AndroidScheduleMode.inexactAllowWhileIdle` by default, and `exactAllowWhileIdle` only when Precise reminders is on **and** the permission is granted. Never declare `USE_EXACT_ALARM`.
  - Use the ID ranges in SPEC §6.6.
  - The background action handler is a top-level `@pragma('vm:entry-point')` function (SPEC §6.10).
- Sync failures, import errors and expired Google logins must **never** delete or corrupt local data, and must never crash the app.
- Android only, minSdk 24 or higher. Add the `INTERNET` permission to the main manifest.

## Architecture
Screen → Provider → Repository → SQLite. External sources (Excel, Classroom) go Service → pure logic → Repository. The folder layout is in SPEC §8.

- `models/`: plain Dart classes with `fromMap` / `toMap`, matching SPEC §7 exactly (snake_case in SQL, camelCase in Dart).
- `repositories/`: all SQL lives here, always parameterised (`?`).
- `services/`: `notification_service` (the only file that touches `flutter_local_notifications`; it exposes `rescheduleAll()`), `attendance_automation`, `timetable_import_service`, `classroom_service` (the only file that touches Google packages).
- `providers/`: `ChangeNotifier`s registered with `MultiProvider` in `main.dart`.
- **Phase 0 creates every table in SPEC §7** (including the Could ones), with `version: 1` and an `onUpgrade` hook. Other tracks must not change the schema without agreeing on it in the group.
- Navigation uses plain `Navigator.push` / `pushReplacement`, with a bottom `NavigationBar` (5 tabs).

## Code style
- Start every file with a short comment saying what it does and which screen or feature it belongs to.
- In `logic/`, put a doc comment on each function with the rule or formula and one worked example from SPEC §6.
- Use `const` where possible. `flutter analyze` must be clean and `flutter test` must pass.
- Loading states for slow actions (import, sync); friendly SnackBars for errors; no crash on empty data.
- Store dates as ISO 8601 strings, local time (convert Classroom's UTC times). Weekday 1 = Monday.
- Mark data the app filled in with its `source` column and show a source badge (auto / Classroom / imported).
- Use the user-facing text in SPEC §12 word for word.

## Git and parallel work
- One branch per track: `track-a-core`, `track-b-timetable`, `track-c-classroom`. Merge into `main` every evening after `flutter analyze` and `flutter test` pass.
- Keep changes inside your track's folders. Shared files (`main.dart`, `app_database.dart`, `constants.dart`) change only in small, clearly described commits.

## How to work with me
- Work one step of SPEC §17 at a time. Start each step with a plan and wait for my approval before editing.
- When a step is finished:
  1. Run `flutter analyze` and `flutter test`, and fix any issues.
  2. List the files you created or changed.
  3. Tell me exactly how to test it on my phone, using the steps in SPEC §14.
- When I say **"explain this phase"**: append a plain-English section to `../UniYaar-extras/docs/report-notes.md` covering the screens built (purpose, widgets, file), the tables read and written, the key logic step by step with a worked example, and which standard from SPEC §15 applies. Write it so a student can present it in a viva and paste it into the report.

## Commands
- `flutter pub get` / `flutter pub add <package>`
- `flutter analyze` · `flutter test`
- `flutter run`: I run this myself on a physical Android phone. For Classroom, pass the Web OAuth client ID with `--dart-define=GOOGLE_SERVER_CLIENT_ID=YOUR_WEB_OAUTH_CLIENT_ID`.
- `flutter build apk --release`: output at `build/app/outputs/flutter-apk/app-release.apk`. The release SHA-1 must also be added to the Android OAuth client (SPEC §10), or Google sign-in will fail in the release APK.
