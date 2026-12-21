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

The spec, report notes, privacy policy and the Python reference parser are
kept outside this repository, in the `UniYaar-extras` folder next to the
project. [`CLAUDE.md`](CLAUDE.md) has the rules for working on the code.

## Commands

```
flutter pub get
flutter analyze
flutter test
flutter run --dart-define=GOOGLE_SERVER_CLIENT_ID=YOUR_WEB_OAUTH_CLIENT_ID
flutter build apk --release --dart-define=GOOGLE_SERVER_CLIENT_ID=YOUR_WEB_OAUTH_CLIENT_ID
```

The Google Cloud setup for Classroom is in SPEC §10.
