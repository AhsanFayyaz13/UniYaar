# UniYaar

*Your uni ka yaar.* An offline-first Flutter Android app for IIUI students
(MAD course semester project, Fall 2026).

- Imports the class timetable and exam date sheet from the university's Excel
  files (pick your batch, add classes from other sections).
- Syncs coursework, materials and announcements from Google Classroom,
  read-only, for one or more Google accounts.
- Attendance from after-class notifications or auto-present, with the IIUI
  "more than 75%" meter.
- Class, deadline, exam and bus reminders; marks, "What do I need?", GPA and
  CGPA.

All data stays on the phone (SQLite). There is no backend.

## Docs

- [`docs/SPEC.md`](docs/SPEC.md): features, rules, schema and build plan (the
  source of truth).
- [`docs/START_HERE.md`](docs/START_HERE.md): laptop setup and the daily plan.
- [`docs/report-notes.md`](docs/report-notes.md): notes for the report and viva.
- [`docs/PRIVACY_POLICY.md`](docs/PRIVACY_POLICY.md): privacy policy.
- [`CLAUDE.md`](CLAUDE.md): rules for working on the code.

## Commands

```
flutter pub get
flutter analyze
flutter test
flutter run --dart-define=GOOGLE_SERVER_CLIENT_ID=YOUR_WEB_OAUTH_CLIENT_ID
flutter build apk --release --dart-define=GOOGLE_SERVER_CLIENT_ID=YOUR_WEB_OAUTH_CLIENT_ID
```

The Google Cloud setup for Classroom is in SPEC §10.
