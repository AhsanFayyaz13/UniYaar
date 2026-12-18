# UniYaar: Project Specification (v3)

A personal student app for Pakistani university students · Flutter · offline-first, with optional Google Classroom sync · MAD semester project · Due 21 Dec 2026

**App name: UniYaar.** Tagline: *"Your uni ka yaar."* (*Yaar* is how Pakistani students say "mate" or "friend".) Suggested Android package: `com.<yourname>.uniyaar`.

This is the single source of truth for the app. It combines the product requirements (PRD), the software requirements (SRS), the MVP scope, user stories, screens, formulas, the database schema and the architecture. Claude Code reads it before every phase, and most sections can go straight into the project report.

**IIUI rules (v3.1):** attendance, grades, pass marks, GPA/CGPA, probation and the marks split now follow IIUI's official *Academic Regulations for Undergraduate Studies (Fall 2023)*, which apply to students admitted from Fall 2023 (§6.0). Other universities can switch to another preset.

**What changed in v3:** the importer is now built for the university's **real files**: the FCIT class timetable grid (pick your batch, e.g. "BSCS F23 C") and the **exam date sheet** (mids now; finals when they're published). A reference parser and expected results are in `tools/reference_parser/` and `test/fixtures/`. Courses get short names (PDC, TBW, MAD). Meetings in your timetable row can become weekly reminders. After each exam, the app asks you to add your marks.

**What changed in v2:**
- **Less typing for the student:** the timetable is imported from the university's Excel file, deadlines come from Google Classroom, attendance is one tap from a notification (or automatic), and class reminders can be any number of minutes before.
- **Added:** university bus timings.
- **Moved to optional (Could):** money, focus timer and prayer times.

---

## 1. Product overview

**Problem.** A university student juggles six or more courses, each with its own timetable, attendance rule, quizzes, assignments, mid-term and final. The information is scattered: the timetable is in a shared Excel file, deadlines are in Google Classroom, announcements are in WhatsApp groups, and bus times are on a notice board. Students regularly:
- fall below the attendance requirement without noticing, and get barred from the final exam
- miss deadlines because they didn't check Classroom
- miss the university bus
- don't know what they need in the final to reach a target grade

Existing planner apps make students type everything in by hand, so they stop using them after a week.

**Solution.** One phone app that fills itself in as much as possible:
- **Timetable from the university's Excel file:** pick the file, choose your batch (e.g. "BSCS F23 C"), untick anything you don't take, and the timetable and class reminders are created.
- **Exams from the university's date sheet:** pick the midterm (or final) date sheet; your batch's exams become exam tasks with reminders and a countdown. After each exam, the app asks you to add your marks.
- **Deadlines from Google Classroom:** sign in once; new assignments appear with reminders, and are ticked off automatically when you turn them in.
- **Attendance in one tap, or zero:** after each class, a notification asks "Did you attend?" with Present / Absent / Cancelled buttons. Or turn on auto-present, so every class counts as attended unless you say otherwise.
- **Attendance meter:** "You can miss 2 more Networks classes" or "Attend the next 2 SE classes".
- **Bus reminders:** "Your bus leaves Saddar in 15 min", and the first bus home after your last class.
- **"What do I need?":** "You need 75/100 in the PDC final for a B", plus projected GPA and CGPA, using IIUI's grading table and rules.

**User.** One student on their own phone. There's no app account and no server of our own. All data is stored on the phone. The internet is used only to sync Google Classroom, and only if the student connects it.

**Why it has to be an app:** reminders before classes, buses and deadlines; one-tap answers from notifications; offline use; frequent short use during the day.

**Success criteria for the demo:**
1. Import the timetable from the university's Excel file and pick the batch ("BSCS F23 C"); the week view fills in under 2 minutes. Import the midterm date sheet; the batch's exams appear.
2. Connect Google Classroom; deadlines appear as tasks with reminders. Turning in an assignment on Classroom ticks it off after the next sync.
3. A class reminder arrives the chosen number of minutes before class.
4. After class, tap **Absent** on the notification without opening the app; the meter updates.
5. A bus reminder arrives before the right bus for that day's first class.
6. Entering a mid-term mark updates "What do I need?" and the projected GPA.

---

## 2. Scope (MoSCoW) and build order

Build in this order (the tracks in §17 run in parallel). If time runs out, cut from the **bottom** of the list.

| # | Feature | Priority |
|---|---|---|
| 1 | Setup wizard: semester, attendance rule and mode, grading scale, timetable import, Classroom connect | **Must** |
| 2 | Courses: add, edit, archive (manual and created by import) | **Must** |
| 3 | Timetable: week view and manual slots; days off | **Must** |
| 4 | **Timetable import from Excel/CSV**: pick your batch, untick or add classes, other items as optional reminders | **Must** |
| 4b | **Exam date sheet import** (mids/finals): your batch's exams become exam tasks; "add your marks" prompt after each exam | **Must** |
| 5 | Today screen | **Must** |
| 6 | Class reminders, any number of minutes before (global, with an optional per-course setting) | **Must** |
| 7 | **Attendance automation:** after-class notification with action buttons; auto-present mode; one tap on Today; the 75% meter | **Must** |
| 8 | Tasks and deadlines with reminders; exam countdown | **Must** |
| 9 | **Google Classroom sync:** link courses; coursework becomes tasks; auto-done when turned in | **Must** |
| 10 | Marks, "What do I need?", GPA and CGPA, grading scale editor, university rules preset (IIUI default) | **Must** |
| 11 | **University bus timings:** routes, my stop, the right bus for each day's first class, reminders, first bus after the last class | **Should** |
| 12 | Erase all data | **Should** |
| 13 | Classroom announcements in course detail, with "Class cancelled?" suggestions | **Could** |
| 14 | Classroom returned grades suggested into Marks | **Could** |
| 15 | Prayer times, showing whether each falls in a free period (secondary; improve later) | **Could** |
| 16 | Money: monthly budget, expenses, safe spend per day | **Could** |
| 17 | Focus timer | **Could** |
| 18 | Daily background Classroom sync (`workmanager`); backup and restore; home-screen widget | **Could** |
| — | Automatic attendance by GPS/Wi-Fi, live bus tracking, campus issues and complaints, campus activities feed, cloud account, iOS, Urdu interface | **Won't** (future work) |

---

## 3. User stories and acceptance criteria

### Setup and settings
- **US-1 First-run setup.** As a new student, I want a short setup so the app fits my university without much typing.
  1. Semester name, start and end dates.
  2. Attendance rule (default 75%, range 50–95%) and attendance mode: **Ask me after each class** (default) or **Auto-present**.
  3. University rules: preset **"IIUI: UG regulations (Fall 2023)"** (grading table, pass marks, attendance > 75%, marks split; §6.0), or "HEC Uniform Semester System", or "Custom". Editable later.
  4. Timetable: **Import from Excel/CSV** (US-4), **Add manually**, or **Skip**. Then optionally **Import exam date sheet** (US-4b).
  5. Google Classroom: **Connect** (US-10) or **Skip**.
  6. Explanation, then the notification permission request (Android 13+).
- **US-2 Settings.**
  - Change any setup value.
  - **Class reminder:** any number of minutes before, from 0 (off) to 120. Quick chips 5 / 10 / 15 / 30, plus a custom value.
  - Precise reminders; attendance mode.
  - Google Classroom: status, last sync, **Sync now**, **Link courses**, **Disconnect**.
  - Bus; grading scale; erase all data; privacy.

### Courses and timetable
- **US-3 Courses and slots by hand.**
  - A course has: name, code, credit hours, instructor, room, colour, an optional attendance rule, an optional reminder-minutes override, and assessment components.
  - Slots are weekly: weekday, start, end, room, and lecture or lab. Overlaps show a warning.
- **US-4 Import timetable from Excel.** As a student, I want to load the timetable my university shares, so I don't type it.
  1. Pick a `.xlsx`, `.xls` or `.csv` file.
  2. The app reads every sheet and detects the layout (§6.8), for example "Grid: days down the side, time slots across the top, one row per batch". If it's unsure, it asks the student to confirm the columns.
  3. **Choose your batch** from the list the app found (e.g. 18 batches: "BSCS F23 C", "BSIT F24 B", …, "BS MISC"). The app remembers the choice.
  4. **Your classes:** the batch's weekly classes are grouped by course (e.g. 10 classes in 5 courses), all ticked. Untick anything you don't attend. Use **Add from another row** to add a repeat course or an elective from another batch or "BS MISC".
  5. **Other items in your row** (e.g. "Faculty Meeting", "GRC Meeting 1:15–2:40") are listed unticked. Tick one to add it as a weekly reminder that doesn't count for attendance. Lunch and prayer breaks are never shown.
  6. **Review:**
     - courses to create or match to existing ones, with suggested short name and credit hours (§6.8), both editable
     - the number of weekly slots, and the reminder time
     - any problems, with the cell address (e.g. "I77: '1' isn't a class")
  7. **Import:** courses and slots are created, and reminders are scheduled.
  - Re-importing an updated file (e.g. "V2.2") replaces the imported slots and keeps attendance, marks and tasks.
- **US-4b Import exam date sheet.** As a student, I want my exam dates without typing them.
  1. Pick the date sheet file. The app detects "Midterm" or "Final" from its title and finds the date, time, course, instructor, batch and room columns (§6.12).
  2. Using the saved batch, the app shows "5 midterms for BSCS F23", matched to your courses by course code (or by name if the code is missing). Exams for other batches are hidden.
  3. **Review:** each exam shows the date, time, course and room (if the sheet has one). Exams in the past are unticked by default ("Import anyway as a record?").
  4. **Import:** each exam becomes a task of kind `mid` or `final`, with start and end time and location, reminders 1 day and 2 hours before, and the exam countdown on Today.
  - **After the exam:** the next day, Today shows "How did your PDC mid go? **Add marks**". This opens Add marks with the course's Mid (or Final) component already chosen.
  - Re-importing a newer version updates changed times and rooms, and doesn't create duplicates.
- **US-5 Days off.** Mark a date as a holiday. All its classes count as cancelled and get no reminders.

### Today
- **US-6 Today screen.** Shows:
  - the date and "Week N of M"
  - the next class (countdown, room)
  - today's classes as upcoming / now / finished, with Present / Absent / Cancelled buttons, or chips such as "✓ Present (auto)"
  - the next bus (US-16)
  - attendance alerts
  - tasks due within 3 days, with a Classroom icon on synced ones
  - an exam countdown
  - Could cards (prayer, money), if enabled
  - a "+" button

### Attendance (automation)
- **US-7 Mark attendance from a notification.**
  - In **Ask me** mode, when a class ends, a notification says "Did you attend MAD (13:45–14:40)?" with buttons **Present · Absent · Cancelled**.
  - Tapping a button records it **without opening the app**, and the notification disappears.
  - If it's ignored, the class stays unmarked and shows buttons on Today.
- **US-8 Auto-present.**
  - In **Auto-present** mode, every finished class without a record counts as **Present (auto)**.
  - The student only needs to act for absences or cancellations: on Today, on the course page, or from the optional quiet notification "Missed PDC? Tap Absent".
  - Auto-present applies only from the date the mode was turned on.
- **US-9 Attendance meter.**
  - For each course: %, "Attended X of Y", and either "You can miss N more" (green if N ≥ 2, amber if 0–1) or "Short: attend the next M" (red).
  - With the IIUI preset, the rule is **more than 75%**, so exactly 75% counts as short (§6.0, §6.1).
  - Auto-marked classes show a small "auto" tag. The formula is in §6.1.

### Tasks and Google Classroom
- **US-10 Connect Google Classroom.**
  - Tap **Connect**, sign in with the university (or personal) Google account, and approve **read-only** access to classes and coursework (§6.9).
  - Then **Link courses:** each Classroom class is matched to an app course (best guess pre-selected), or **Create new course**, or **Ignore**.
- **US-11 Synced deadlines.**
  - Every Classroom assignment or quiz with a due date in a linked course becomes a task, with the due time in local time, the course, a type (§6.9), and a link that opens it in Classroom.
  - Reminders: 1 day before and 2 hours before.
  - Sync runs on app open (if the last sync was over 30 minutes ago), on pull-to-refresh, and on **Sync now**.
  - New tasks are flagged "New from Classroom".
- **US-12 Auto-done.** When the student has **turned in** the work on Classroom (or it has been returned), the task is ticked off on the next sync and its reminders are cancelled. Unsubmitting un-ticks it.
- **US-13 Own tasks.** The student can still add tasks by hand (presentations, mids). Classroom tasks can't be edited (only notes and reminders), but they can be hidden.
- **US-14 Exam countdown.** The nearest mid or final task (imported from the date sheet or added by hand) appears on Today as a chip, e.g. "Finals in 21 days". If there is no finals task yet, the chip uses IIUI's rule that finals are in week 17: "Finals expected from 4 Jan" (§6.0).

### Marks and grades
- **US-15 Marks, "What do I need?", GPA and CGPA.**
  - Assessment components with weights totalling 100%, and an optional planned total (e.g. "Final out of 50"). New courses start with the IIUI split: **Sessional 25 · Mid 25 · Final 50** (§6.0); the sessional 25 can be split (e.g. Quizzes 10 + Assignments 15).
  - Add marks items; see the current % and letter.
  - The letter table: "Secured", "Not possible", the % needed, or marks.
  - Projected and actual GPA, and CGPA with previous semesters (or the CGPA and credits from the transcript).
  - A course with grade **W** or **I** is left out of GPA and CGPA. A projected CGPA below 2.00 shows the IIUI probation notice (§12).
  - Grading scale editor.
  - Formulas in §6.2–6.3.

### Bus (Should)
- **US-16 Bus timings.**
  - Add routes, either by hand or by importing an Excel/CSV list in the format Route · Direction · Stop · Time · Days.
  - Choose **my stop** and the **travel time** to campus (default 45 min) for each route.
  - **The app picks the bus for each day by itself:** the latest bus to campus that gets you there at least 10 minutes before that day's first class. Example (BSCS F23 C): Monday's first class is 13:45, so the 12:30 bus; Tuesday 11:15, so the 10:15 bus; Wednesday 15:35, so the 14:30 bus; Thursday and Friday have no classes, so no bus reminder.
  - Today shows the next bus: before classes, "Bus to campus: 12:30 from Saddar"; after the last class, "Last class ends 19:15 → next bus from campus 19:30".
  - Reminders, X minutes before (default 15): for that day's bus to campus, and for the first bus home after the last class. Days off and cancelled first classes are taken into account.
  - No live tracking.

### Could
- **US-17 Classroom announcements.** The course detail shows the latest Classroom posts. If a post from today mentions cancel / postponed / "no class" / off, Today suggests "Mark today's MAD class as cancelled?"
- **US-18 Returned grades.** When Classroom returns a grade (e.g. 9/10), suggest "Add to PDC Marks → Quizzes?"
- **US-19 Prayer times** (secondary): choose a city; calculated offline (Karachi method, Hanafi Asr by default); tagged "free" or "during {course}"; optional reminders.
- **US-20 Money:** budget, expenses, and safe spend per day (§6.4).
- **US-21 Focus timer:** a timer for a course, a notification at the end, and minutes per course.
- **US-22 Data:** erase all data (Should); backup and restore; daily background Classroom sync; home-screen widget.

---

## 4. Screens

**Must / Should (18):**

| # | Screen | File (`lib/screens/…`) |
|---|---|---|
| 1 | Setup wizard (6 steps) | `setup/setup_wizard_screen.dart` |
| 2 | Today | `today/today_screen.dart` |
| 3 | Courses | `courses/courses_screen.dart` |
| 4 | Course detail (tabs **Attendance · Marks · Tasks**) | `courses/course_detail_screen.dart` |
| 5 | Course form | `courses/course_form_screen.dart` |
| 6 | Timetable (week view) | `timetable/timetable_screen.dart` |
| 7 | Class slot sheet | `timetable/slot_form_sheet.dart` |
| 8 | **Import** (choose *Class timetable* or *Exam date sheet* → pick file → layout → choose batch → your classes / your exams → review) | `timetable/import_screen.dart` |
| 9 | Tasks (tabs Upcoming · Done; Classroom filter) | `tasks/tasks_screen.dart` |
| 10 | Task form | `tasks/task_form_screen.dart` |
| 11 | **Google Classroom** (connect, status, sync, link courses, disconnect) | `classroom/classroom_screen.dart` |
| 12 | Grades | `grades/grades_screen.dart` |
| 13 | What do I need? | `grades/what_do_i_need_screen.dart` |
| 14 | Add marks sheet | `grades/add_marks_sheet.dart` |
| 15 | **Bus** (routes, next departures, my stop, this week's buses) | `bus/bus_screen.dart` |
| 16 | **Bus route form** (manual and import) | `bus/bus_route_form_screen.dart` |
| 17 | Settings | `settings/settings_screen.dart` |
| 18 | Grading scale editor | `settings/grading_scale_screen.dart` |

**Could (4):** Prayer times (`prayer/prayer_screen.dart`), Money (`money/money_screen.dart`) with the expense sheet, and Focus timer (`focus/focus_screen.dart`).

**Navigation:**
- Bottom bar: **Today · Courses · Tasks · Grades · More**.
- *More*: Timetable, Bus, Google Classroom, Settings, Privacy; Could screens appear here when built.

---

## 5. User flows

```
First launch → Setup: semester → attendance rule + mode → grading scale
             → Timetable: Import Excel → pick file → batch "BSCS F23 C" → 10 classes, 5 courses → Import
             → Exams: Import date sheet → "5 midterms for BSCS F23" → Import
             → Classroom: Connect → Google sign-in → allow read-only → Link courses
             → notification permission → Today

Class day:  "PDC in 10 min · Lab 5" reminder
            → class ends → notification "Did you attend MAD?" [Present][Absent][Cancelled] → tap → done (app stays closed)
            (Auto-present mode: nothing to do unless absent)
Deadlines:  teacher posts an assignment on Classroom → next app open → task + reminders created
            → student turns it in on Classroom → next sync → task ticked
Bus:        Monday: "Route 3 leaves Saddar in 15 min" (12:30, for the 13:45 class) · after the last class: "Next bus from campus 19:30"
Grades:     Course → Marks → Add marks → What do I need? → Grades → projected GPA/CGPA
```

---

## 6. Rules and formulas

Pure functions live in `lib/logic/` and all have unit tests.

### 6.0 University rules: IIUI (the default preset)

The app's numbers follow IIUI's official rules, so a student can trust them. The source is the **"Academic Regulations for Admission, Registration, Performance and Examinations for Undergraduate Studies (Fall 2023)"**, printed in the *IIUI Policy Compendium 2020–2023* (Directorate of Academics and Examinations, published 1 Jan 2024). It applies to "students who will be admitted in the university from Fall 2023 semester" (Ch. 1, Sec. 1, cl. 3), so it covers the F23 batch. The *Academic Regulations for Undergraduate Studies (Spring 2024)*, for later intakes, repeat the same rules. IIUI's grade table has been the same since Fall 2010 (iiu.edu.pk).

| Rule | IIUI official rule | Where | What the app does |
|---|---|---|---|
| Attendance | "The minimum attendance (>75 %) in a course is mandatory" to sit the terminal exam. A student can be put on attendance probation and then barred from the terminal exam. | Ch. 2, Sec. 6, cl. 1–2 | Rule 0.75, **strict** (more than 75%). Exactly 75% shows as short (§6.1). |
| Attendance (other wording) | Exam eligibility needs "at least 75% attendance in the respective course". | Ch. 5, Sec. 1, cl. 3(c) | The two clauses differ at exactly 75%. The app uses the stricter one, the safe side for the student. Settings can switch to "75% or more". |
| Grading method | "Absolute Grading System shall be adopted." | Ch. 2, Sec. 9, cl. 1 | "What do I need?" uses fixed marks boundaries (no curve). |
| Grade table | A 80+ (4.00) · B+ 75–79 (3.50) · B 70–74 (3.00) · C+ 65–69 (2.50) · C 60–64 (2.00) · D+ 55–59 (1.50) · D 50–54 (1.00) · F below 50 (0.00) | Ch. 2, Sec. 9, cl. 2 | The default grading scale (§6.3). There is no A- or B- at IIUI. |
| Pass marks | Passing marks 50%. | Ch. 2, Sec. 9, cl. 4(a) | "To pass" = grade D (50%). Below 50% is shown in red as F. |
| Marks split | Semester evaluation 50 = **Mid-term 25** + **Quizzes/Projects/Assignments/Presentations/Term paper 25**; **Terminal (or practical) exam 50**. For a 4(3+1) course, the practical part "may be considered 25%". | Ch. 2, Sec. 7, cl. 2 | New courses start with Sessional 25 · Mid 25 · Final 50. The student can split Sessional into quizzes, assignments and project, and change it if a teacher announces a different split. |
| GPA | Sum of (credit hours × grade points) of the semester's credit courses ÷ credit hours taken. | Ch. 1, Sec. 2, cl. 11; Ch. 2, Sec. 9, cl. 3 | §6.3. |
| CGPA | "Cumulative GPA = Sum of (Pi x Ni) / Sum of Ni" over all semesters (Pi = grade point, Ni = credit hours). | Ch. 1, Sec. 2, cl. 12 | §6.3. No rounding rule is given, so the app calculates with full precision and shows 2 decimals. |
| W and I grades | "W" has no effect on CGPA. "I" (incomplete) does not affect CGPA; it needs 75%+ attendance and 70%+ internal marks, and the student reappears within 4 weeks. There are no special exams. | Ch. 2, Sec. 4, cl. 3; Sec. 9, cl. 5 | A course whose actual grade is W or I is left out of GPA and CGPA. |
| Repeating courses | F must be repeated. Courses passed with D or D+ may be repeated (up to 6 in the degree); both grades stay on the transcript, but only the better one counts in CGPA. | Ch. 2, Sec. 9, cl. 6 | *(Could)* Mark a course as a repeat and enter the old grade; the CGPA projection replaces the old grade points with the better grade (§6.3). |
| Probation and degree | Probation when CGPA is 1.00–2.00 (3 semesters to clear it: POP, PC-1 Contd., PC-2 Ceased). Admission is cancelled below 1.00. The degree needs CGPA **2.00**. | Ch. 2, Sec. 9, cl. 4(a); Ch. 3, Sec. 4, cl. 1(e) | Grades shows a red notice if the projected CGPA is below 2.00 (§12). |
| Credit hours | One credit hour = one teaching hour (at least 50 minutes) per week for 16 weeks. For lab work, one credit hour = two or three hours a week. | Ch. 1, Sec. 2, cl. 8 | Credit suggestion in §6.8: lecture slots + lab slots ÷ 3. Always editable. |
| Exam week | Terminal exams take place in the **17th week**, after 16 weeks of study. | Ch. 5, Sec. 1, cl. 1(b) | If no finals task exists yet, Today shows "Finals expected from {semester start + 16 weeks}" (e.g. 4 Jan 2027 for a 14 Sep start). An imported finals date sheet replaces it. |

- **The app is a planner, not the official record.** The regulations say the grading system can be amended. The grading scale screen shows the preset's name and source, and the line "Check the latest IIUI regulations and your teacher's course outline."
- **Other presets:** "HEC Uniform Semester System" (A 85, A- 80 (3.66), B+ 75 (3.33), B 71, B- 68 (2.66), C+ 64 (2.33), C 61, C- 58 (1.66), D+ 54 (1.33), D 50, F; attendance 75% or more) and "Custom". Choosing a preset fills `grade_scale`, `attendance_rule` and `attendance_strict`; everything stays editable.

### 6.1 Attendance meter (`logic/attendance.dart`)
- `held` is the number of present + absent records (cancelled ones, days off and `event` slots are not counted; auto-present records count as present); `attended` is the number of present records; `t` is the rule (0.75 by default, or the course's own rule).
- `percent = attended / held × 100`. When `held = 0`, show "No classes yet".
- `isOk(a, h)`: **strict** (IIUI default): `a / h > t`; **non-strict**: `a / h ≥ t`. Compare with a tiny epsilon (1e-9).
- **Use simple loops** (easy to explain in the viva):
  - If `isOk(attended, held)`: `canMiss` = how many more absences keep it OK, i.e. count `k = 0, 1, 2, …` while `isOk(attended, held + k + 1)`.
  - Otherwise: `mustAttend` = the smallest `k` with `isOk(attended + k, held + k)`.
  - Stop after 500 steps (a safety limit).
- **Examples, t = 0.75:**

| Attended / held | % | Strict (IIUI) | Non-strict |
|---|---|---|---|
| 22/27 | 81.5% | can miss **2** | can miss **2** |
| 20/26 | 76.9% | can miss **0** | can miss **0** |
| 21/26 | 80.8% | can miss **1** (21/28 = 75% exactly is short) | can miss **2** |
| 19/26 | 73.1% | attend the next **3** (21/28 = 75% isn't enough; 22/29 = 75.9%) | attend the next **2** |
| 24/26 | 92.3% | can miss **5** | can miss **6** |

### 6.2 Course marks and "What do I need?" (`logic/grades.dart`)
- For a component with marks: `avg_c = Σ obtained / Σ total`, and `earned_c = w_c × avg_c`. A component without marks is **remaining**.
- `doneWeight = Σ w_c` over marked components; `earned = Σ earned_c`; `remainingWeight = 100 − doneWeight`.
- **Current %** = `earned / doneWeight × 100`.
- **Needed for letter L** = `(m_L − earned) / remainingWeight × 100`.
  - ≤ 0 → "Secured"; > 100 → "Not possible".
  - If exactly one remaining component has a planned total `P`: marks = `ceil(need / 100 × P)`.
  - If `remainingWeight = 0`, show the final letter.
  - The D row is labelled **"To pass"** (IIUI pass mark 50%).
- **Default components for a new course (IIUI, §6.0):** Sessional 25 · Mid 25 (planned total 50) · Final 50 (planned total 100).
- **Assumptions shown on screen:** partly marked components count at the average so far; absolute grading (IIUI Ch. 2, Sec. 9, cl. 1).
- **Projected % for GPA** = the current %. The actual grade, once entered, overrides it.
- **Example (PDC, IIUI scale):** Quizzes 15 + Assignments 10 + Mid 25 marked; earned 32.75 from 50 done → current 65.5% (**C+**, 2.50). Final (out of 100, weight 50): A needs 94.5% → **95/100**; B+ → 85/100; B needs 74.5% → **75/100**; C → 55/100; to pass (D) → **35/100**.

### 6.3 Letters, GPA and CGPA (`logic/gpa.dart`)
- `letterFor(percent, scale)`: the first row (sorted by minimum, descending) where `percent ≥ min`. So 79.99% is B+ and 80% is A.
- GPA = `Σ(points × credits) / Σ credits`, over courses whose grade is not W or I.
- CGPA = `(Σ prevGpa × prevCredits + Σ points × credits) / (Σ prevCredits + Σ credits)`.
  - Previous work can be entered either per semester (GPA + credits) or as one line from the transcript (CGPA so far + credits so far). Both give the same `Σ prevGpa × prevCredits`.
  - *(Could)* **Repeat of a D/D+ course:** the course stores `repeat_old_grade`. Its credits are not added again: `prevPoints − oldPoints × credits + max(oldPoints, newPoints) × credits`, over the same total credits.
- **Probation check:** projected CGPA < 2.00 → red notice; < 1.00 → stronger notice (§12).
- **Default preset "IIUI: UG regulations (Fall 2023)"** (editable; source and clauses in §6.0):

| Letter | A | B+ | B | C+ | C | D+ | D | F |
|---|---|---|---|---|---|---|---|---|
| Min % | 80 | 75 | 70 | 65 | 60 | 55 | 50 | 0 |
| Points | 4.00 | 3.50 | 3.00 | 2.50 | 2.00 | 1.50 | 1.00 | 0.00 |

### 6.4 Money (Could, `logic/budget.dart`)
- `left = budget − spent` (this month); `safePerDay = left > 0 ? floor(left / daysLeftIncludingToday) : 0`.
- Status: green under 80% spent, amber from 80%, red at 100%.

### 6.5 Semester week (`logic/semester.dart`)
`week = floor(daysSince(start) / 7) + 1`, shown as "Week N of M".

### 6.6 Reminders and notifications (`services/notification_service.dart`)
- **Library:** `flutter_local_notifications` + `timezone` + `flutter_timezone`.
- **Schedule mode:** `inexactAllowWhileIdle` by default (no special permission). If **Precise reminders** is on and the permission is granted, use `exactAllowWhileIdle`.
- **Rolling 7-day window:** each time, cancel a whole group, then schedule one-off notifications for the next 7 days. Reschedule on app start, app resume, and any change to the timetable, days off, attendance, tasks, bus or settings.
- **Class reminders:** `minutesBefore = course.reminder_minutes ?? settings.reminder_minutes` (0–120; 0 means off). Skip days off, cancelled classes, past times and dates outside the semester. Text: "{Course} in {N} min · {Room}".
- **After-class prompts** (Ask-me mode): at the slot's end time, show "Did you attend {Course} ({start}–{end})?" with actions `present`, `absent` and `cancelled` (§6.10). Not sent for days off or classes already marked.
- **Task reminders:** 1 day before and 2 hours before (each can be switched off); cancel them when the task is done.
- **Bus reminders:** §6.11.
- **ID ranges:**

| Group | ID formula |
|---|---|
| Class reminder | `1,000,000 + slotId × 10 + dayOffset` |
| Task | `2,000,000 + taskId × 10 + k` |
| Focus (Could) | `3,000,000` |
| Prayer (Could) | `4,000,000 + dayOffset × 10 + i` |
| After-class prompt | `5,000,000 + slotId × 10 + dayOffset` |
| Bus | `6,000,000 + departureId × 10 + dayOffset` |

  `dayOffset` is 0–6.
- **Boot:** add the plugin's boot receiver and the `RECEIVE_BOOT_COMPLETED` permission. **Permission:** ask for `POST_NOTIFICATIONS` after the explanation (§12).

### 6.7 Dates
- Store dates as ISO 8601 strings (`YYYY-MM-DD`, `HH:mm`, full ISO date-times). Weekday 1 = Monday.
- Classroom times arrive in UTC; convert them to local time before storing.

### 6.8 Timetable import (`services/timetable_import_service.dart` + pure parser `logic/timetable_parser.dart`)

**Built and checked against the real file.** The rules below were tested with a Python reference parser (`tools/reference_parser/ref_parser.py`) on "Time_Table_V_2.1_Fall_2026" (FCIT, Male Campus). The expected results are in `test/fixtures/expected_iiui_fcit_fall2026.json`: header row 7; 12 time slots from 08:30 to 19:15; 18 batches; 215 class sessions after merging; 1 unreadable cell (`I77` = "1"). BSCS F23 A, B and C have 10, 11 and 10 weekly sessions. **BSCS F23 C** (5 courses, classes Monday to Wednesday only) is the demo batch. The Dart parser must reproduce these results.

- **Reading:** `file_picker` (`.xlsx`, `.xls`, `.csv`) → `excel_community` (`.xlsx` and legacy `.xls`), or a CSV split. Turn every sheet into a grid of trimmed cell strings (collapse spaces and newlines). **A merged range gives its top-left value to every cell in the range.** That's how "Monday" in `A9:A26` reaches every row, and how a vertically merged "Lunch / Prayer Break" or "Faculty Meeting" reaches every batch.
- **Layout detection.** Score each sheet against both layouts and pick the best; the student can override it.
  1. **Grid layout** (the university timetable sheet):
     - The **header row** is the first row with 3 or more time-range cells, e.g. `8:30 am - 09:25 am`.
     - The columns to the left of the first time column are label columns: the **day column** (header contains "Day") and the **batch column** (header contains "Class", "Batch" or "Section").
     - Each later row is one batch on one day. The day is the last day name seen above in the day column (carried down). The batch is the batch column's value. Rows without a batch are skipped.
     - Each non-empty time cell is parsed with the **cell parser** below.
  2. **List layout** (e.g. the "Graduate" sheet, or a CSV): one row per class, with the header found by keywords:
     - code: "code"
     - course: course / subject / name
     - teacher: teacher / instructor / faculty
     - batch: class / batch / section / program
     - venue: venue / room
     - timetable: timetable / time / day

     A combined cell like `Wednesday – 3:00pm ~ 6:00pm` gives both the day and the time. Rows that only continue the row above (e.g. a second venue line) are joined to it. The student confirms the column mapping.
- **Cell parser** (`parseClassCell(text)`):
  - **Course code:** the first match of `(?<![A-Za-z])([A-Za-z]{1,4})\s*-?\s*(\d{3})(?!\d)` whose letters aren't `R`, `LAB` or `E` (those are rooms). Normalise it to upper case without a space: `IT 332` → `IT332`, `CS-322` → `CS322`, `(SE346)` → `SE346`, `Phy 251` → `PHY251`, `M102` → `M102`, `GEC 114-L` → `GEC114`.
  - **No code → not a class.** It becomes an **other item**, or is dropped if it's ≤ 2 characters (listed as a problem). Lunch, prayer and break items are routine and never shown. A time written inside the text wins over the column's time: "GRC Meeting (1:15 pm - 2:40 pm)" → 13:15–14:40.
  - **Session type:**
    - an explicit `(T)` or `-T` → lecture
    - `(L)`, `(P)`, `-L`, a code followed by ` L`, or the word "Lab" **not** followed by a digit (e.g. "ADBMS Lab", "ITI Lab(") → lab
    - otherwise lecture
    - "Lab 3", "Lab5" and "LAB6/134" are **rooms**, not labs.
  - **Room:** the **last** match of `R\s?-?\d{2,3}` or `Lab\s*-?\d{1,2}(/R?\d{3})?(+E\d+)?`. Normalise it: `R21`, `R 027` and `R26` → `R021`, `R027`, `R026`; `LAB6/134` and `Lab6/R134` → `Lab 6 (R134)`; `Lab-4` and `Lab02` → `Lab 4` and `Lab 2`. The last match is used because cells like "…R021 Mr. Awais Sarwar R027" were corrected at the end.
  - **Teacher:** a title (`Dr|Mr|Ms|Mrs|Miss|Prof|Engr|Eng|Hafiz`, any case) followed by name words, up to `(`, `)`, a room or "Lab". So "(dr. Adeel)" → "Dr. Adeel", and "Dr. JibranLab 4" → "Dr. Jibran".
  - **Course name:** the text after the code (or before it, if the code is in the middle, as in "E-Comerece (SE346) …"), cut at the teacher or room, with `(T)`/`(L)`/`(P)`/`(QR1)` removed.
- **Merging double slots:** in one row, neighbouring time columns with the **same code and the same session type** become one class from the first start to the last end. Examples: `I21`+`J21` PDC → Mon 13:45–15:35; `K59`+`L59` Compiler Construction → Wed 15:35–17:25. A horizontally merged range counts the same way. A different type next to it (OOP (T) then OOP (L)) stays a separate slot. The lunch column (13:05–13:45) breaks a run.
- **Grouping into courses:**
  - Group by code. The **name** is the longest variant seen, in the timetable or in an imported date sheet (e.g. "PDC" → "Parallel and Distributed Computing" from the date sheet).
  - **Short name:** the shortest all-caps variant of up to 6 letters (PDC, TBW), otherwise the initials of the name's main words (Mobile Application Development → MAD; Compiler Construction → CC; Introduction to Management → IM).
  - **Suggested credit hours** = number of weekly 55-minute lecture slots + (lab slots ÷ 3), rounded to 0.5. So 3 lecture slots → 3, and 3 lecture + 3 lab slots → 4. Always editable.
  - Teacher and room: the ones used in the most time-slot cells (e.g. MAD: "Dr. Adeel", 2 cells, beats "Dr. Muhammaad Adeel", 1 cell). Each slot also keeps its own room.
- **Choose your batch:** the list of batch values found (sorted, deduplicated). The choice is saved in `settings.my_batch` and reused for the next import and for exam sheets. **Add from another row** shows a searchable list of every class session, filtered by course code or name.
- **Review and import:**
  - Match each course to an existing one by code, otherwise create it (`source = 'import'`, a colour from the palette).
  - Insert slots with `source = 'import'`.
  - A ticked other item becomes a slot of `kind = 'event'` under a course named "Meetings & events" (`credit_hours = 0`, hidden from Grades). Events get reminders but no attendance.
- **Re-import:** for imported courses, delete their `source = 'import'` slots and insert the new ones. Attendance keeps its course link; `slot_id` becomes NULL through `ON DELETE SET NULL`.
- **Other universities:** the same rules work for any grid with day and batch labels and time headers, or any list with recognisable headers. Formats that don't fit show the column-mapping table.

### 6.9 Google Classroom sync (`services/classroom_service.dart` + pure mapper `logic/classroom_mapper.dart`)
- **Packages:**
  - `google_sign_in` (v7 API: `initialize`, `authenticate`, then `authorizationClient.authorizeScopes`)
  - `extension_google_sign_in_as_googleapis_auth` (v3: `authorization.authClient(scopes: …)`)
  - `googleapis` (`ClassroomApi`)
- **Scopes (read-only, minimal):**
  - `classroom.courses.readonly`
  - `classroom.coursework.me.readonly`
  - `classroom.student-submissions.me.readonly`, only if the submissions call needs it
  - `classroom.courseworkmaterials.readonly` (lecture materials, schema v2)
  - `classroom.announcements.readonly` (stream posts, schema v2)

  Ask for scopes from the Connect button (a user action), not at app start.
- **Accounts (schema v2):** the student can connect more than one Google account (e.g. the university account and a personal Gmail). Each `classroom_links` row remembers its `account_email`; the list of accounts is the `classroom_accounts` setting. Sync runs for each account; a silent sign-in that fails marks only that account for reconnecting.
- **Choosing courses (schema v2):** after an account connects, the student ticks "Which of these are your courses this semester?". Ticked classes have `ignored = 0`; the rest `ignored = 1`. New classes found later start unticked. A ticked class is linked to the app course with the same name or code (from the timetable); if there is none it stays **Classroom only** (`course_id` NULL): Classroom has no class times, so it doesn't become a course, but its work still goes to Tasks, labelled with the class name.
- **Sync steps:**
  1. `courses.list(studentId: 'me', courseStates: ['ACTIVE'])` → save or refresh `classroom_links`. New classes trigger the Link-courses step.
  2. For each ticked class: `courseWork.list(courseId)`. Every item, with or without a due date, is saved in `classroom_items` (kind `work`, with its submission state, late flag and grade). Then, → for each item **with a due date**, upsert a task by `external_id = courseWork.id`. Fields:
     - title
     - `due_at` = `dueDate` + `dueTime` in UTC, converted to local; if `dueTime` is missing, use 23:59 local
     - `kind` = `quiz` if the work type is a question, or the title contains "quiz" or "test"; otherwise `assignment`
     - `link` = `alternateLink`
     - `source = 'classroom'`
  3. `studentSubmissions.list(courseId, '-', userId: 'me')`: state `TURNED_IN` or `RETURNED` → `done = 1`, and cancel its reminders; `RECLAIMED_BY_STUDENT` → `done = 0`.
  4. Classroom tasks that are no longer returned and aren't done are deleted. Done ones are kept.
  5. Save `classroom_last_sync`, then reschedule task reminders.
- **When:** on app open/resume if the last sync was more than 30 minutes ago; pull-to-refresh on Tasks; **Sync now**. A daily background sync with `workmanager` is Could.
- **Errors:**
  - Offline → keep existing tasks and show "Last synced 2 h ago".
  - Authorisation expired → show a "Reconnect Classroom" banner.
  - The university has blocked access → show the message in §12 and continue without Classroom.
- **Disconnect:** per account: delete that account's `classroom_links` (and their `classroom_items`), and ask "Keep imported tasks?" (Yes = they become manual tasks; No = delete them). Disconnecting the last account also signs out of Google.
- **Google rules:** data from Google is used only to show tasks and reminders on this phone, and is never sent anywhere else (Google API Services User Data Policy, Limited Use). The scopes are read-only.

### 6.10 Attendance automation (`services/attendance_automation.dart`)
- **Notification actions:** use `AndroidNotificationAction` with IDs `present`, `absent` and `cancelled`, and `showsUserInterface: false`. The payload is `{courseId, slotId, date}`.
- **Background handler:** a top-level `@pragma('vm:entry-point')` function registered as `onDidReceiveBackgroundNotificationResponse`. It opens the database in that isolate, upserts `attendance (course_id, slot_id, date, status, source = 'notification')`, and cancels the notification.
- **Fallback:** if writing from the background fails on a test phone, set `showsUserInterface: true`, so the tap briefly opens the app and records it there. Test this in the attendance phase (§17).
- **Auto-present:** on app start or resume, and before computing meters, run `materializeAutoPresent(now)`. For every slot occurrence that:
  - falls between `auto_present_since` and now, within the semester
  - isn't a day off
  - has already ended
  - has no attendance record

  insert `status = 'present', source = 'auto'`. The occurrences come from the pure function `logic/schedule.dart`. Changing a record later sets `source = 'manual'`.
- **Mode switch:** turning auto-present on sets `auto_present_since` to today. Turning it off keeps the existing auto records.

### 6.11 Bus (Should, `logic/bus.dart`)
- `nextDeparture(departures, myStop, direction, now)` returns the first departure today at or after now, at my stop, in that direction, on a valid weekday.
- `busToCampus(departures, myStop, travelMinutes, firstClassStart, weekday)` returns the **latest** `to_campus` departure at my stop, on that weekday, with `time + travelMinutes + 10 ≤ firstClassStart`. If none fits, return the earliest one and show "You may be late".
  - Example: departures 07:10, 10:15, 12:30, 14:30; travel 45 min; first class 13:45 → **12:30** (12:30 + 45 + 10 = 13:25 ≤ 13:45); first class 11:15 → **10:15**; first class 15:35 → **14:30**.
- `firstBusAfter(lastClassEnd, …)` returns the first `from_campus` departure at or after the end of the last class plus a 5-minute walk.
  - Example: last class ends 19:15 → 19:20 → **19:30**; ends 18:20 → **18:40**.
- "First class" and "last class" ignore cancelled classes, days off and `event` slots.
- **Reminders** (rolling 7 days, `minutesBefore = route.reminder_minutes`, default 15), only on days that have classes:
  - `busToCampus` for that day
  - `firstBusAfter` for that day
- **Import:** reuse the list-layout importer with columns Route · Direction · Stop · Time · Days.

### 6.12 Exam date sheet import (`services/timetable_import_service.dart` + pure parser `logic/exam_sheet_parser.dart`)

**Built and checked against the real file** "Midterm_Exam_Date_Sheet_Fall_26_MaleVersion_1.5": 59 exam rows; 5 match BSCS F23; 6 rows have no course code (expected results in the same fixture file).

- **Header row:** the first row containing both "Course" and "Batch". The columns are found by keywords: date (date), course (course), instructor (instructor / teacher), batch (batch), room (room / venue). The room column may be empty (it is in v1.5), which is fine.
- **Kind:** "final" if the title rows above the header contain "final" or "terminal"; otherwise "mid".
- **Rows**, read top to bottom, remembering the current date and time slot:
  - A first-column cell with a date `dd/mm/yyyy` (e.g. "26/10/2026 - Monday") sets the **current date**.
  - A first-column cell with a time range (e.g. "8:45-10:15", "2:30 -4:00") sets the **current time slot**. Merged ranges carry it down to the rows below.
  - **No am/pm written → hours 1–7 are pm** (exams run 08:00–19:59). So "2:30 -4:00" → 14:30–16:00, and "4:00 -5:30" → 16:00–17:30.
  - A row with a course becomes one exam: date, start and end, course text, instructors, batch text and room.
- **Batch matching** (`batchMatches(sheetText, myBatch)`):
  - Split the sheet text on `/`. Each part gives a program (BSCS, BSIT, BSSE, MSCS, MSDS, PhD CS), an optional intake (F23) and an optional section ("(A)" or " A"). "Miss." means the BS MISC electives.
  - An exam matches "BSCS F23 C" if a part has the same program and intake, and its section is missing or equal. So "BSCS F23", "BSCS F23/BSIT F23" and "BSCS F23 (C)" all match, but "BSCS F23 (A)" and "BSCS F26 (C)" don't.
  - Electives taken from BS MISC also match "Miss." rows.
- **Course matching:**
  - by code (same normalisation as §6.8)
  - if there's no code (e.g. "E-Comerce", "Data structure & Algorithms"), by name similarity: Dice coefficient on letter pairs of the lower-case name ≥ 0.75, which catches typos like "E-Comerce" vs "E-Comerece"
  - otherwise the student picks the course in Review
  - A lab exam ("CS 411 L Compiler Construction") links to the same course and is titled "… (Lab)".
- **Import:**
  - Each exam becomes a task: `kind = mid|final`, title "Mid: {course name}" (or "Final: …"), `due_at` = start, `end_at` = end, `location` = room, `source = 'import'`, `external_id = "exam:{kind}:{code}:{date}:{start}"`.
  - Re-import updates rows with the same `external_id`, so there are no duplicates.
- **"Add your marks" prompt:** the day after an exam task (and for 7 days), if the course has a component whose name matches `mid|midterm` (or `final|terminal`) **and** that component has no marks yet, Today shows a card that opens Add marks with that component chosen.

## 7. Data model (SQLite via `sqflite`)

Turn on `PRAGMA foreign_keys = ON`. The schema is in 3NF. **DB version 1.**

```sql
CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL);
-- keys: semester_name, semester_start, semester_end, attendance_rule (0.75),
--       attendance_mode ('ask'|'auto'), attendance_strict (1 = more than t, IIUI), rules_preset ('iiui_ug_2023'|'hec_uss'|'custom'),
--       auto_present_since, reminder_minutes (10), my_batch ('BSCS F23 C'),
--       precise_reminders (0/1), classroom_connected (0/1), classroom_email, classroom_last_sync,
--       monthly_budget, prayer_enabled, prayer_city, prayer_madhab, setup_done

CREATE TABLE grade_scale (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  letter TEXT NOT NULL UNIQUE, min_percent REAL NOT NULL, points REAL NOT NULL);

CREATE TABLE courses (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL, short_name TEXT, code TEXT, section TEXT, credit_hours REAL NOT NULL,
  instructor TEXT, room TEXT, color INTEGER NOT NULL,
  attendance_rule REAL,          -- NULL = semester rule
  reminder_minutes INTEGER,      -- NULL = global setting
  actual_grade TEXT,             -- NULL = projection; 'W' or 'I' = left out of GPA/CGPA
  repeat_old_grade TEXT,         -- Could: old grade (D or D+) when repeating the course
  source TEXT NOT NULL DEFAULT 'manual',   -- manual | import
  archived INTEGER NOT NULL DEFAULT 0);

CREATE TABLE class_slots (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  course_id INTEGER NOT NULL REFERENCES courses(id) ON DELETE CASCADE,
  weekday INTEGER NOT NULL CHECK (weekday BETWEEN 1 AND 7),
  start_time TEXT NOT NULL, end_time TEXT NOT NULL,
  room TEXT, teacher TEXT, kind TEXT NOT NULL DEFAULT 'lecture',      -- lecture | lab | event (event = no attendance)
  source TEXT NOT NULL DEFAULT 'manual');               -- manual | import

CREATE TABLE attendance (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  course_id INTEGER NOT NULL REFERENCES courses(id) ON DELETE CASCADE,
  slot_id INTEGER REFERENCES class_slots(id) ON DELETE SET NULL,   -- NULL = extra class
  date TEXT NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('present','absent','cancelled')),
  source TEXT NOT NULL DEFAULT 'manual',   -- manual | notification | auto
  UNIQUE (course_id, slot_id, date));

CREATE TABLE days_off (date TEXT PRIMARY KEY, reason TEXT);

CREATE TABLE components (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  course_id INTEGER NOT NULL REFERENCES courses(id) ON DELETE CASCADE,
  name TEXT NOT NULL, weight REAL NOT NULL, planned_total REAL, sort INTEGER NOT NULL DEFAULT 0);

CREATE TABLE marks (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  component_id INTEGER NOT NULL REFERENCES components(id) ON DELETE CASCADE,
  title TEXT NOT NULL, obtained REAL NOT NULL, total REAL NOT NULL CHECK (total > 0), date TEXT);

CREATE TABLE tasks (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  course_id INTEGER REFERENCES courses(id) ON DELETE CASCADE,
  kind TEXT NOT NULL,   -- assignment | quiz | presentation | project | mid | final | other
  title TEXT NOT NULL, due_at TEXT NOT NULL, end_at TEXT, location TEXT, notes TEXT,
  done INTEGER NOT NULL DEFAULT 0, done_at TEXT, hidden INTEGER NOT NULL DEFAULT 0,
  remind_day_before INTEGER NOT NULL DEFAULT 1, remind_two_hours INTEGER NOT NULL DEFAULT 1,
  source TEXT NOT NULL DEFAULT 'manual',   -- manual | classroom | import (exam date sheet)
  external_id TEXT UNIQUE,                 -- Classroom courseWork id, or exam:{kind}:{code}:{date}:{start}
  link TEXT);                              -- Classroom alternateLink

CREATE TABLE classroom_links (
  classroom_course_id TEXT PRIMARY KEY,
  classroom_name TEXT NOT NULL, classroom_section TEXT,
  course_id INTEGER REFERENCES courses(id) ON DELETE SET NULL,   -- NULL = Classroom only
  ignored INTEGER NOT NULL DEFAULT 0,      -- 1 = not one of my courses this semester
  account_email TEXT);                     -- v2: the Google account it came from

-- v2: everything posted in a ticked Classroom class, read-only copies.
CREATE TABLE classroom_items (
  id TEXT PRIMARY KEY,                     -- Classroom courseWork / material / announcement id
  classroom_course_id TEXT NOT NULL REFERENCES classroom_links(classroom_course_id) ON DELETE CASCADE,
  kind TEXT NOT NULL CHECK (kind IN ('work','material','announcement')),
  title TEXT NOT NULL,
  description TEXT,
  work_type TEXT,                          -- ASSIGNMENT | SHORT_ANSWER_QUESTION | MULTIPLE_CHOICE_QUESTION
  posted_at TEXT,                          -- ISO 8601 local
  due_at TEXT,                             -- ISO 8601 local; NULL = no due date
  state TEXT,                              -- submission state, e.g. TURNED_IN, RETURNED
  late INTEGER NOT NULL DEFAULT 0,
  grade REAL, max_points REAL,
  link TEXT,                               -- alternateLink (Open in Classroom)
  attachments TEXT);                       -- one "title|url" per line

CREATE TABLE prev_semesters (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL, gpa REAL NOT NULL, credit_hours REAL NOT NULL);

CREATE TABLE bus_routes (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL, my_stop TEXT, reminder_minutes INTEGER NOT NULL DEFAULT 15,
  travel_minutes INTEGER NOT NULL DEFAULT 45,      -- my stop → campus
  enabled INTEGER NOT NULL DEFAULT 1);

CREATE TABLE bus_departures (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  route_id INTEGER NOT NULL REFERENCES bus_routes(id) ON DELETE CASCADE,
  direction TEXT NOT NULL CHECK (direction IN ('to_campus','from_campus')),
  stop TEXT NOT NULL, time TEXT NOT NULL,
  weekdays TEXT NOT NULL DEFAULT '1,2,3,4,5');

-- Could
CREATE TABLE expenses (id INTEGER PRIMARY KEY AUTOINCREMENT, amount INTEGER NOT NULL CHECK (amount > 0),
  category TEXT NOT NULL, note TEXT, date TEXT NOT NULL);
CREATE TABLE focus_sessions (id INTEGER PRIMARY KEY AUTOINCREMENT,
  course_id INTEGER REFERENCES courses(id) ON DELETE SET NULL, started_at TEXT NOT NULL,
  planned_minutes INTEGER NOT NULL, actual_minutes INTEGER NOT NULL, completed INTEGER NOT NULL);
```

**Validation:**
- Component weights must total 100 (±0.01).
- A slot's end must be after its start.
- `0 ≤ obtained ≤ total`.
- Reminder minutes must be 0–120.
- Bus time must be `HH:mm`.

**Create every table in Phase 0**, including the Could ones, so the three parallel tracks share one schema.

---

## 8. Architecture

Data flows **Screen → Provider → Repository → SQLite**. External sources (Excel files, Google Classroom) go through **services**, which call **pure logic** (parsers and mappers) and then repositories.

```
lib/
  main.dart                     // DB, timezone, notifications init (+ background handler), providers, setup check
  db/            app_database.dart
  models/        course, class_slot, attendance_record, component, mark, task, classroom_link,
                 bus_route, bus_departure, prev_semester, grade_row, (expense, focus_session)
  repositories/  course_repo, timetable_repo, attendance_repo, marks_repo, task_repo,
                 classroom_repo, bus_repo, settings_repo, (money_repo, focus_repo)
  logic/         attendance, grades, gpa, semester, schedule (occurrences in a date range),
                 timetable_parser, exam_sheet_parser, classroom_mapper, bus, (budget)
  services/      notification_service, attendance_automation, timetable_import_service,
                 classroom_service, (prayer_service, backup_service)
  providers/     settings, courses, today, tasks, classroom, bus, (money, focus)
  screens/       see §4
  widgets/       course_chip, attendance_meter, task_tile, stat_card, empty_state,
                 letter_need_table, source_badge (auto / classroom / import)
  utils/         theme, constants (palette, presets, keyword lists, city list), formatters
test/            attendance, grades, gpa, semester, schedule, timetable_parser, exam_sheet_parser, classroom_mapper, bus
test/fixtures/   iiui_fcit_timetable_fall2026_v2.1.xlsx, iiui_fcit_midterm_datesheet_fall2026_v1.5.xlsx,
                 expected_iiui_fcit_fall2026.json (expected results), sample_list.csv, classroom_coursework.json
tools/reference_parser/  ref_parser.py + README (Python reference for §6.8 and §6.12; not part of the app)
```

---

## 9. Tech stack

| Item | Choice |
|---|---|
| Framework | Flutter stable, Dart null safety, Android minSdk 24 |
| Storage | `sqflite` + `path`. No backend of our own |
| State | `provider` |
| Must packages | `sqflite`, `path`, `provider`, `intl`, `flutter_local_notifications`, `timezone`, `flutter_timezone`, `file_picker`, `excel_community`, `google_sign_in`, `google_sign_in_platform_interface` (silent sign-in for a chosen account, schema v2), `extension_google_sign_in_as_googleapis_auth`, `googleapis`, `url_launcher` (open in Classroom) |
| Could packages | `workmanager` (background sync), `adhan_dart` (prayer), `share_plus` (backup), `home_widget` |
| Internet | `INTERNET` permission in the main `AndroidManifest.xml`, used only by Classroom sync |
| Testing | `flutter_test` unit tests for all of `lib/logic/`; manual checklist (§14) on a real phone |

Check each package's current version and README when adding it. `google_sign_in` 7 changed its API.

---

## 10. Google Cloud setup (done by hand, once, by the Classroom owner)

1. In Google Cloud Console, create a project, e.g. "UniYaar".
2. **APIs & Services → Library →** enable **Google Classroom API**.
3. **OAuth consent screen / Google Auth Platform:**
   - user type **External**; app name; support email
   - add the read-only Classroom scopes (§6.9)
   - publishing status **Testing**
   - add the Google accounts of all 3 members (and the teacher, for the demo) as **test users**
4. **Credentials:**
   - create an **Android** OAuth client (package name + SHA-1 of the debug keystore, and later of the release keystore)
   - create a **Web** OAuth client too; its client ID is used as `serverClientId`
   - follow the `google_sign_in_android` README for the exact steps
   - this app reads the Web client ID from `GOOGLE_SERVER_CLIENT_ID`; pass it with `--dart-define=GOOGLE_SERVER_CLIENT_ID=YOUR_WEB_OAUTH_CLIENT_ID` when running or building. Do not commit OAuth client secrets.
5. **Known limits of Testing mode:**
   - at most 100 test users
   - each sign-in authorisation expires after 7 days, so the app shows "Reconnect Classroom" and the student taps once more
   - fine for the semester project; a public release would need Google's verification
6. **University accounts:** a university's Google admin can turn off Classroom API access for students or block unconfigured third-party apps. **Test with a university account on day 1.** If it's blocked, demo with personal Gmail accounts: one member creates a test class in Classroom as the teacher, and the others join as students.

---

## 11. UI guidelines

- **Material 3.** Seed `#4F46E5` (indigo). Success `#16A34A`, warning `#D97706`, danger `#DC2626`. Background `#F8FAFC`. 12 px corners.
- **Course colours:** an 8-colour palette, used everywhere.
- **Source badges:** small grey tags "auto" (attendance), "Classroom" (task, with the Classroom icon) and "imported" (slot or course), so the student always knows what the app filled in.
- **Import screen:** first choose **Class timetable** or **Exam date sheet**, then a stepper (File → Layout → Batch → Your classes / Your exams → Review). The batch step is a searchable list with the saved batch on top. Class rows show day, time, room, teacher, an "imported" badge and a checkbox. Other items are in a separate unticked section. Problem rows are shown in amber with the cell address.
- **Classroom screen:** a connection card (account, last sync, Sync now), a Link courses list (Classroom class → app course dropdown / Create / Ignore), and Disconnect.
- **Bus screen:** a "This week" card (each class day → bus to campus and bus home, e.g. "Mon 12:30 → · 19:30 ←"), then one route card per route (name, my stop, travel time, the next 3 departures in each direction), and a reminder-minutes setting.
- **Accessibility:** touch targets at least 48 dp; contrast at least 4.5:1; status always in words; large fonts supported; `Semantics` labels on icon buttons.

---

## 12. Notices (exact wording)

- **Notification permission:** "UniYaar reminds you before classes, buses and deadlines, and asks after each class whether you attended. Allow notifications so this works."
- **Attendance mode:** "Ask me: after each class you'll get a notification with Present / Absent / Cancelled buttons. Auto-present: every class counts as attended unless you mark it otherwise. Only use this if you rarely miss classes."
- **Precise reminders:** "Android may deliver reminders a few minutes late to save battery. Turn this on to allow exact timing. You'll be asked to allow 'Alarms & reminders'."
- **Before connecting Classroom:** "UniYaar will read your Google Classroom classes, coursework, materials, announcements, and whether you've turned work in and your returned grades. It can't post, submit or change anything. This data stays on your phone and is only used for your tasks, reminders and course pages." (schema v2: updated for the materials and announcements scopes)
- **Choose Classroom courses:** "Which of these are your courses this semester?" with "Classroom has no class times, so a class that doesn't match a timetable course stays Classroom only: its work still goes to Tasks."
- **Classroom blocked:** "Your university hasn't allowed this app to read Google Classroom. You can still add tasks by hand, or ask your IT department to allow it."
- **Import problems:** "We couldn't read {n} cells. They're listed below. You can add those classes by hand."
- **Past exams in a date sheet:** "These exams have already happened. Import them anyway as a record?"
- **Add your marks card:** "How did your {course} {mid|final} go? Add your marks so What do I need? stays accurate."
- **What do I need? footer:** "Uses IIUI's grading table and absolute grading (UG regulations, Fall 2023). Assumes you keep your current average on partly marked components. Your teacher's course outline and the latest IIUI rules are final."
- **Strict attendance (Settings):** "IIUI needs more than 75% attendance to sit the final exam, so exactly 75% is shown as short. Switch this off if your university accepts 75%."
- **Probation notice (Grades):** "Projected CGPA {x} is below 2.00. Under IIUI rules this is the probation range, and the degree needs a CGPA of 2.00. Talk to your advisor." Below 1.00: "Projected CGPA {x} is below 1.00. Under IIUI rules, admission can be cancelled at this level. Talk to your advisor now."
- **Erase all data:** "This deletes all courses, attendance, marks, tasks and bus routes from this phone, and disconnects Google Classroom. It can't be undone. Type ERASE to confirm."

---

## 13. Non-functional requirements (ISO/IEC 25010)

| Quality | Requirement |
|---|---|
| Functional suitability | All acceptance criteria in §3 pass the checklist in §14 |
| Performance efficiency | Today opens in under 1 s; importing the university timetable (215 classes, 18 batches) takes under 5 s; a Classroom sync of 5–6 courses takes under 10 s on 4G |
| Compatibility | Android 7.0+; tested on at least one Android 13+ phone |
| Interaction capability | Import plus Classroom connection in under 5 minutes; attendance in 0–1 taps; §11 accessibility |
| Reliability | Every feature except Classroom sync works offline; sync failures never delete local data; no crash on a malformed Excel file, an expired login, denied notifications or empty data; DB `version` + `onUpgrade` |
| Security and privacy | No backend of our own; read-only Google scopes; data stays on the device; parameterised SQL |
| Maintainability | Layered architecture; parsers, mappers and formulas are pure and unit-tested; `flutter analyze` clean |
| Flexibility | Grading scale, attendance rule, reminder minutes and import column mapping are all configurable |

---

## 14. Testing

**Unit tests:**
- **attendance** (every row of the §6.1 table, strict and non-strict; exactly 75% is short only when strict; `held = 0`; rule 0.8)
- **grades** (the PDC example with the IIUI scale: 65.5% C+, B = 75/100, A = 95/100, pass = 35/100; no marks; fully marked; Secured; Not possible; marks rounding)
- **gpa** (IIUI boundaries: 79.99 → B+, 80 → A, 54.99 → D, 49.99 → F; W and I left out; GPA 3.60 and CGPA 3.41 from the mock data; CGPA from a transcript line gives the same result; probation notice below 2.00)
- **schedule** (7-day occurrences skip days off, the semester bounds, cancelled classes)
- **auto-present** (only after `auto_present_since`; never overwrites existing records)
- **timetable_parser** (real fixture + small cases):
  - **The real file gives exactly the sessions in `expected_iiui_fcit_fall2026.json`** for BSCS F23 A, B and C (day, start, end, code, type, room), plus 215 sessions in total, 18 batches and the `I77` problem
  - times: `8:30 am - 09:25 am`, `01:05 pm - 01:45 pm`, `3:00pm ~ 6:00pm`, `8.30–9.50`, an Excel fraction
  - the day carried down through merged day cells; a vertically merged "Faculty Meeting" reaching every batch row
  - codes: `IT 332`, `CS-322`, `(SE346)`, `GEC 114-L`, `Phy 251`, `M102`; and `R021`/`Lab 5` **not** taken as codes
  - session type: `(T)`, `(P)`, `-L`, "ADBMS Lab" (lab), "Lab3" (room only)
  - rooms: `R21`→`R021`, `LAB6/134`→`Lab 6 (R134)`, last room wins
  - teachers: "(dr. Adeel)" → "Dr. Adeel"; "Dr. JibranLab 4" → "Dr. Jibran"
  - merging: `I21`+`J21` → 13:45–15:35; OOP (T) then OOP (L) stay separate; the lunch column breaks a run
  - other items: the GRC Meeting time taken from the text (13:15–14:40)
  - short names (PDC, MAD, CC, IM) and credit suggestions (3, and 4 for 3 lecture + 3 lab slots)
  - list layout: the "Graduate" sheet row "CS 711 … Wednesday – 3:00pm ~ 6:00pm"
- **exam_sheet_parser:**
  - the real file gives 59 rows, and exactly the 5 BSCS F23 exams in the fixture (TBW 26 Oct 16:00–17:30, PDC 27 Oct 16:00–17:30, Compiler Construction (Lab) 28 Oct 16:00–17:30, Introduction to Management 29 Oct 08:45–10:15, MAD 2 Nov 16:00–17:30)
  - am/pm inference ("2:30 -4:00" → 14:30–16:00)
  - `batchMatches`: "BSCS F23/BSIT F23" ✓, "BSCS F26 (A)" ✗, "Miss." for MISC electives
  - name matching for rows without a code ("E-Comerce" ≈ "E-Comerece")
  - kind "final" detected from the title
  - re-import creates no duplicates
- **classroom_mapper:**
  - UTC due date to local
  - a missing due time → 23:59
  - kind detection
  - the submission states TURNED_IN, RETURNED and RECLAIMED
  - removed coursework is deleted unless done
- **bus:** `nextDeparture`; `busToCampus` (the §6.11 examples: 12:30, 10:15, 14:30; none fits → earliest + warning); `firstBusAfter` with a 5-minute walk (19:30, 18:40); weekdays filter; no bus on days without classes

**Manual checklist (real phone):**
1. Fresh install → setup → import the real timetable → choose "BSCS F23 C" (or your own batch) → 5 courses and 10 weekly slots (Mon–Wed) appear, matching the university file.
2. Re-import the same file → no duplicate slots. Import the midterm date sheet → 5 exams, unticked because they're past; tick and import → they appear as exam tasks.
2b. Add a test exam task for yesterday on a course whose Mid has no marks → Today shows "Add your marks".
3. Set reminders to 7 minutes; create a slot starting 9 minutes from now → the reminder arrives.
4. Ask-me mode: at the slot end, the attendance notification appears → tap **Absent** with the app closed → open the app: the meter shows the absence.
5. Auto-present mode: a finished class shows "Present (auto)"; change it to Absent → the meter updates.
6. Connect Classroom (university account; if blocked, the personal test class) → link courses → tasks appear with due times matching Classroom.
7. Turn in an assignment on Classroom → Sync now → the task is ticked and its reminders are cancelled.
8. Turn off Wi-Fi and data → the app works; the Classroom card says "Last synced …".
9. Add a bus route with my stop and travel time → the Bus screen shows a different bus for Mon, Tue and Wed, and none for Thu/Fri; on a class day the reminder arrives 15 min before that day's bus; after the last class, Today shows the next bus home.
10. Enter the PDC marks from the mock data → 65.5% (C+), "75/100 for B", "35/100 to pass"; GPA and CGPA match the tests. Check the attendance meter at exactly 75% (e.g. 3/4) shows short.
11. Restart the phone → reminders still arrive.
12. Erase all data → the app returns to setup, and Classroom is disconnected.

---

## 15. Standards followed (for the report)

| Area | Standard / rule | How we apply it |
|---|---|---|
| Requirements | ISO/IEC/IEEE 29148; user stories with acceptance criteria; MoSCoW | This document |
| Quality | ISO/IEC 25010 | §13 |
| University rules | IIUI Academic Regulations for Undergraduate Studies (Fall 2023), in the IIUI Policy Compendium 2020–2023; repeated in the Spring 2024 UG regulations | §6.0: attendance > 75%, absolute grading, grade table, pass 50%, marks split 25/25/50, GPA/CGPA formulas, W/I, probation, credit hours, exam week |
| Grading (other universities) | HEC Uniform Semester System grade table | Alternative preset (§6.0), editable |
| Authorisation | OAuth 2.0 with least-privilege, read-only scopes, requested only when the user asks | §6.9 |
| Google data | Google API Services User Data Policy (Limited Use) | Classroom data used only for on-device tasks and reminders, never shared (§6.9, Privacy Policy) |
| Privacy | Privacy by design; GDPR data-minimisation principle | No backend, no tracking, data stays on the phone |
| Mobile security | OWASP MASVS (STORAGE, AUTH, NETWORK, PRIVACY, PLATFORM) | App-private SQLite; Google sign-in through the platform; HTTPS only; minimal permissions |
| Android platform | Android 13 notification permission; Android 12+ exact-alarm rules; notification actions | §6.6, §6.10 |
| Data | ISO 8601; SQL 3NF; Excel (OOXML `.xlsx`) and CSV (RFC 4180) import | §6.7, §6.8, §7 |
| Accessibility and UI | WCAG 2.2 AA (adapted for mobile); Material Design 3 | §11 |
| Code | Effective Dart, `flutter_lints`, Semantic Versioning (1.0.0), Git branches per track | `CLAUDE.md` |

---

## 16. Risks

| Risk | Impact | Plan |
|---|---|---|
| The university blocks Classroom API access | No synced deadlines for university accounts | Day-1 test (§10.6); demo with a personal test class; manual tasks always work |
| The university changes the file format (new version, other campus) | Import misses classes | Rules already checked on the real v2.1 timetable and v1.5 date sheet (fixtures); header and keyword based, not fixed cells; rows that fail are listed; manual slots always work |
| IIUI changes its regulations, or a teacher uses a different marks split | Wrong grade predictions | The preset shows its source and date (§6.0); the scale, attendance rule and course components are all editable |
| Notification actions can't write the DB in the background on some phones | The tap doesn't record | Fallback `showsUserInterface: true` (§6.10); Today buttons always work |
| Testing-mode authorisation expires after 7 days | The student must reconnect weekly | A "Reconnect" banner, explained in the report as a limit of Testing mode |
| Too little time (9 days) | Unfinished features | Strict MoSCoW; three parallel tracks; cut Could, then bus |

---

## 17. Build plan: three parallel tracks (12–21 Dec)

Phase 0 is done first by A, so everyone shares the same database. After that, each member works on their own Git branch and merges into `main` every evening.

| Date | Track A: core and attendance | Track B: timetable and bus | Track C: Classroom and grades |
|---|---|---|---|
| 12 Dec | **Phase 0:** Flutter setup, Git, DB with **all** tables (§7), models, settings repository, theme | ✅ Real files received; reference parser and expected fixture ready. Copy `test/fixtures/` into the project; write the failing parser tests | Google Cloud setup (§10); **spike:** sign in + `courses.list` with a university account |
| 13 Dec | Setup wizard; `logic/schedule.dart`, `logic/semester.dart` | Courses + timetable (manual), days off | Tasks (list, form, reminders, exam countdown) |
| 14 Dec | Today screen; notification service (class reminders with custom minutes, permission, boot) | `logic/timetable_parser.dart` until the real-fixture test passes; `logic/exam_sheet_parser.dart` + tests | Classroom connect + Link courses; `logic/classroom_mapper.dart` + tests |
| 15 Dec | Attendance meter; after-class notification actions + background handler (test on a phone) | Import screen (both modes: timetable → batch → classes → review; date sheet → exams → review); re-import; "Add your marks" card | Classroom sync of coursework → tasks; auto-done from submissions; error states |
| 16 Dec | Auto-present mode + tests; Today attendance buttons | Bus: tables, screen, route form, `logic/bus.dart` + tests | Marks: components, add marks, `logic/grades.dart` + tests |
| 17 Dec | Settings (all sections), erase all data | Bus reminders + next-bus cards; bus import | What do I need?, Grades, previous semesters, scale editor; `logic/gpa.dart` + tests |
| 18 Dec | **All:** merge, run the §14 checklist on 2 phones, fix bugs, release APK. Could items only if everything passes: announcements → prayer → money → focus | | |
| 19–20 Dec | **All:** report (this spec, `report-notes.md`, screenshots of every screen), viva practice | | |
| 21 Dec | **Submit** | | |

**If you're behind on 16 Dec:** drop all Could items. If you're still behind on 17 Dec, drop bus import (keep manual bus routes).

After every working step: test → commit → "explain this phase" (Claude Code appends to `docs/report-notes.md`).
