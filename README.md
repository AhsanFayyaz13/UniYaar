<h1 align="center">🎓 UniYaar</h1>

<p align="center"><b>Your uni ka yaar — an offline-first Flutter Android app for IIUI students</b></p>

<p align="center">
  <a href="https://ahsanfayyaz13.github.io/uniyaar-site/"><img src="https://img.shields.io/badge/Website-uniyaar--site-2ea44f?style=for-the-badge" alt="Website" /></a>
  <a href="https://github.com/AhsanFayyaz13/UniYaar/releases"><img src="https://img.shields.io/badge/Download-APK%20Release-blue?style=for-the-badge&logo=android&logoColor=white" alt="APK release" /></a>
  <img src="https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Dart-0175C2?style=for-the-badge&logo=dart&logoColor=white" alt="Dart" />
</p>

## Overview

UniYaar is my Mobile Application Development (MAD) semester project at IIUI (Fall 2026). It brings a student's timetable, coursework, attendance, marks and reminders into one offline-first Android app. All data stays on the phone in SQLite — there is no backend.

- 🌐 Website / privacy policy: https://ahsanfayyaz13.github.io/uniyaar-site/
- 📱 Android APK: see [Releases](https://github.com/AhsanFayyaz13/UniYaar/releases) (v1.0.0)

## Features

- 📅 Imports the class timetable and exam date sheet from the university's Excel files (pick your batch, add classes from other sections)
- 🏫 Syncs coursework, materials and announcements from Google Classroom, read-only, for one or more Google accounts
- ✅ Attendance from after-class notifications or auto-present, with the IIUI "more than 75%" meter
- ⏰ Class, deadline, exam and bus reminders
- 🎯 Marks tracking, "What do I need?" grade calculator, GPA and CGPA
- 🕌 Prayer times and student utilities
- 🔒 Offline-first: everything stored locally in SQLite

## Tech stack

| Area | Technology |
| --- | --- |
| Framework | Flutter / Dart (Android) |
| Local storage | SQLite |
| Integrations | Google Classroom (read-only), university Excel timetable/date-sheet files |
| Backend | None — fully on-device |

## Run locally

```bash
git clone https://github.com/AhsanFayyaz13/UniYaar.git
cd UniYaar
flutter pub get
flutter run
```

To build a release APK:

```bash
flutter build apk --release
```

## Project structure

```text
UniYaar/
├── lib/       # Dart application code
├── android/   # Android project
├── assets/    # App assets
├── test/      # Tests
└── docs/      # Project documentation
```

## Author

**Ahsan Fayyaz** — BSCS student at IIUI, Islamabad.
[Portfolio](https://ahsan-fayyaz-portfolio.vercel.app/) · [LinkedIn](https://www.linkedin.com/in/ahsan-fayyaz-a0a3a429a) · [GitHub](https://github.com/AhsanFayyaz13)
