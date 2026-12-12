# UniYaar: how to start building with Claude Code

Read this once, top to bottom. Then follow it day by day.

The plan has 3 tracks (one person each), from **12 Dec** to **21 Dec**:
- **A** = core + attendance
- **B** = timetable import + bus
- **C** = Google Classroom + tasks + grades

---

## Part 1: Set up every laptop (all 3 members, once)

Do this on Windows. It takes 1–2 hours, mostly downloads.

1. **Git:** install [Git for Windows](https://git-scm.com/downloads/win). Keep the default options.
2. **VS Code:** install it, then add the **Flutter** extension. The Dart extension comes with it.
3. **Flutter SDK:**
   - In VS Code, press `Ctrl+Shift+P` and run **Flutter: New Project**.
   - When it says the SDK isn't found, choose **Download SDK**.
   - Pick a folder **without spaces**, e.g. `C:\dev`. Click **Add SDK to PATH** when it asks.
   - Close and reopen VS Code.
4. **Android Studio** (we only need its Android SDK):
   - Install it and open it once, so the setup wizard installs the Android SDK.
   - Go to **More Actions → SDK Manager → SDK Tools**, tick **Android SDK Command-line Tools**, then click **Apply**.
5. In a new terminal, run:
   ```
   flutter doctor --android-licenses
   flutter doctor
   ```
   Press `y` for every licence. In the second command, the **Flutter** and **Android toolchain** lines must have a green tick. Chrome and Visual Studio lines don't matter.
6. **Your phone** (needed to test notifications):
   - Go to **Settings → About phone** and tap **Build number** 7 times.
   - Then go to **Developer options** and turn on **USB debugging**.
   - Connect the cable, allow the pop-up on the phone, and run `flutter devices`. Your phone should be listed.
7. **Claude Code:**
   - Open **PowerShell** and run:
     ```
     irm https://claude.ai/install.ps1 | iex
     ```
   - Open a **new** terminal and run `claude --version`. It should print a version number.
   - Run `claude` and log in through the browser. You need a **Pro plan or higher**; the free plan doesn't include Claude Code.

---

## Part 2: Day 1 (12 Dec), member A creates the project

1. Create the Flutter project:
   ```
   cd C:\dev
   flutter create --org com.yourname --platforms android uniyaar
   ```
   Replace `yourname` with something of your own, e.g. `com.ahsan`. The Android package becomes `com.ahsan.uniyaar`.
2. Unzip `UniYaar-v3-files.zip` and copy these into the new `uniyaar` folder:
   - `CLAUDE.md` and `START_HERE.md`
   - the `docs` folder
   - the `tools` folder
   - the `test/fixtures` folder (put it inside `uniyaar\test\`)
   
   Keep the `prototype` folder outside the project; it's only for the design tool.
3. Save the first version:
   ```
   cd uniyaar
   git init
   git add .
   git commit -m "Flutter project + UniYaar spec"
   ```
4. **GitHub:**
   - Create a **private** repository called `uniyaar`, without a README.
   - Run the 3 commands GitHub shows under "push an existing repository".
   - In **Settings → Collaborators**, add the other 2 members.
5. Open the project in VS Code with `code .`. Open the terminal with ``Ctrl+` `` and run `claude`.
6. Paste the **Phase 0 prompt** below.
7. Claude Code shows a plan. Read it, then reply **OK, go ahead**. When it asks to run commands (`flutter pub add`, `flutter test` …), allow them.
8. When it finishes:
   - Run `flutter run` with your phone connected. The app should open with 5 empty tabs.
   - Type `explain this phase`. Claude Code writes the explanation into `docs/report-notes.md`.
   - Save and upload:
     ```
     git add .
     git commit -m "Phase 0: database and app shell"
     git push
     ```
9. Tell B and C: **"Phase 0 is pushed."**

**Phase 0 prompt:**
```
Read CLAUDE.md and docs/SPEC.md fully. We are doing Phase 0 only (SPEC §17, 12 Dec, Track A).
Do this:
1. Add the Must packages from SPEC §9 and set minSdk 24.
2. Create lib/db/app_database.dart with EVERY table from SPEC §7 (foreign keys on, version 1, onUpgrade hook).
3. Create the model classes for every table, and repositories/settings_repo.dart.
4. Create utils/theme.dart and utils/constants.dart from SPEC §11.
5. Create main.dart with an empty bottom NavigationBar: Today · Courses · Tasks · Grades · More. Each tab is a placeholder screen.
Do NOT build any feature screens yet.
Show me a short plan first and wait for my OK.
When done: run flutter analyze and flutter test, list the files you created, and tell me how to check it on my phone.
```

---

## Part 3: B and C join (after Phase 0 is pushed)

```
cd C:\dev
git clone <the GitHub link>
cd uniyaar
flutter pub get
git checkout -b track-b-timetable      (C uses: track-c-classroom)
code .
```
Member A also runs `git checkout -b track-a-core`.

Then run `claude` in the VS Code terminal, and use the daily prompt below.

---

## Part 4: The daily prompt (every member, every step)

Copy this prompt and fill in the two lines from your track's table:
```
Read CLAUDE.md. Today's step: <STEP>
Read these SPEC sections first: <SECTIONS>
Show me a short plan and wait for my OK. Write the tests first for anything in lib/logic/.
When you finish: run flutter analyze and flutter test, list the files you changed,
and tell me exactly how to test it on my phone.
```
After you have tested it on the phone:
1. Type `explain this phase`.
2. Commit:
   ```
   git add .
   git commit -m "<what you built>"
   git push -u origin <your branch>
   ```
3. Type `/clear` before starting the next step. This gives Claude Code a fresh start; it reads `CLAUDE.md` again by itself.

### Track A: core + attendance
| Day | STEP | SECTIONS |
|---|---|---|
| 12 Dec | Phase 0 (prompt in Part 2) | §7, §8, §9, §11 |
| 13 Dec | Track A: setup wizard (6 steps) + logic/schedule.dart and logic/semester.dart with tests | US-1, §4 screen 1, §6.0, §6.5, §6.7, §12 |
| 14 Dec | Track A: Today screen + notification service (class reminders with custom minutes, permission, reboot) | US-6, §6.6, §12 |
| 15 Dec | Track A: attendance meter + after-class notification with Present/Absent/Cancelled buttons and the background handler | US-7, US-9, §6.0, §6.1, §6.10 |
| 16 Dec | Track A: auto-present mode with tests + attendance buttons on Today | US-8, §6.10 |
| 17 Dec | Track A: Settings screen (all sections) + erase all data | US-2, US-22, §12 |

### Track B: timetable import + bus
| Day | STEP | SECTIONS |
|---|---|---|
| 12 Dec | Track B: write the FAILING tests for timetable_parser and exam_sheet_parser from test/fixtures/expected_iiui_fcit_fall2026.json. No parser code yet. | §6.8, §6.12, §14 |
| 13 Dec | Track B: Courses screen, course form, Timetable week view, class slot sheet, days off | US-3, US-5, §4 screens 3–7 |
| 14 Dec | Track B: write lib/logic/timetable_parser.dart and exam_sheet_parser.dart by porting tools/reference_parser/ref_parser.py, until every fixture test passes | §6.8, §6.12 |
| 15 Dec | Track B: Import screen (class timetable + exam date sheet), re-import, and the "Add your marks" card | US-4, US-4b, §4 screen 8, §11, §12 |
| 16 Dec | Track B: bus tables, Bus screen, route form, logic/bus.dart with tests | US-16, §6.11 |
| 17 Dec | Track B: bus reminders, the next-bus card on Today, and bus import | §6.6, §6.11 |

### Track C: Classroom + tasks + grades
| Day | STEP | SECTIONS |
|---|---|---|
| 12 Dec | **By hand:** Google Cloud setup (SPEC §10). Then the spike prompt below. | §6.9, §10 |
| 13 Dec | Track C: Tasks screen, task form, task reminders, exam countdown | US-13, US-14, §4 screens 9–10 |
| 14 Dec | Track C: Classroom connect + Link courses + logic/classroom_mapper.dart with tests | US-10, §6.9, §4 screen 11 |
| 15 Dec | Track C: Classroom sync (coursework → tasks), auto-done from submissions, error states | US-11, US-12, §6.9, §12 |
| 16 Dec | Track C: marks components (IIUI default 25/25/50), Add marks sheet, logic/grades.dart with tests | US-15, §6.0, §6.2 |
| 17 Dec | Track C: What do I need?, Grades, previous semesters, grading scale editor with the IIUI preset, logic/gpa.dart with tests | US-15, §6.0, §6.3, §12 |

**Track C spike prompt (12 Dec, the most important test of day 1):**
```
Read CLAUDE.md and SPEC §6.9 and §10. Build a small test only: a debug-only button on the More tab,
"Test Classroom", that signs in with google_sign_in 7, asks for classroom.courses.readonly,
and shows the names of my active Classroom courses in a list. Keep the code in
services/classroom_service.dart so we can reuse it. Plan first and wait for my OK.
```
- To get the SHA-1 for the Android OAuth client: run `cd android` and then `.\gradlew signingReport`, and copy the **SHA1** of the `debug` variant.
- First try your **university** Google account. If Google says access is blocked by your admin, use personal Gmail accounts instead: one member makes a test class on Classroom as teacher, and the others join it. Then tell the group which one works.

### 18–21 Dec (everyone)
- **18 Dec:**
  - Merge all branches into `main`.
  - Run the manual checklist in SPEC §14 on 2 phones and fix bugs.
  - Build the APK with `flutter build apk --release`. Add the **release** SHA-1 to the Android OAuth client too, or Google sign-in will fail in the APK.
  - Only if everything passes: Could features.
- **19–20 Dec:** write the report from `docs/SPEC.md` + `docs/report-notes.md` + a screenshot of every screen. Practise the viva: each member explains the others' code too.
- **21 Dec:** submit.

---

## Part 5: Every evening, merge into main

Each member does this, one after another:
```
git checkout main
git pull
git merge <your branch>
flutter analyze
flutter test
git push
git checkout <your branch>
git merge main
```
If git says **CONFLICT**, run `claude` and say: *"Help me fix this merge conflict. Explain each choice."*

---

## Part 6: Tips for working with Claude Code

- **One small step at a time.** Don't ask for "the whole app".
- **Always test on the phone** before you commit. "Done" from Claude Code is not proof.
- **Errors:** copy the full red error text and paste it in.
- **Don't understand some code?** Ask *"Explain this file line by line, as if I'm presenting it in the viva."* The teacher will ask.
- **A step went wrong?** Run `git restore .` to throw away the changes since your last commit, then try again with a clearer prompt.
- **New packages:** `CLAUDE.md` tells Claude Code to ask first. Say no unless the package is in SPEC §9.
- **IIUI rules:** grades, pass marks, attendance and GPA/CGPA must match SPEC §6.0 exactly. If Claude Code suggests a different number, say no and point it to §6.0.
- **Shared files** (`main.dart`, `app_database.dart`, `constants.dart`): tell the group before you change them.
