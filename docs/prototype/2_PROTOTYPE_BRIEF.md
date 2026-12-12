# UniYaar: Prototype Brief (v3)

A clickable design prototype of a mobile app. **Everything is faked**: no backend, no Google sign-in, no file reading, no real notifications. Load `3_MOCK_DATA.json` at start-up, keep all changes in memory, and update the screen right away after every action. Treat `demoNow` (Monday 14 Dec 2026, 16:20) as the current time.

The timetable and exams in the mock data are **real**: they come from the university's Fall 2026 timetable (BSCS F23 C: classes Monday to Wednesday only) and midterm date sheet. Marks, attendance, tasks, money and bus times are made up.

---

## 1. Concept

A personal companion for a university student in Pakistan that **fills itself in**:
- the timetable comes from the university's Excel file (pick your batch)
- exam dates come from the university's exam date sheet
- deadlines come from Google Classroom
- attendance is one tap on a notification, or automatic
- reminders cover classes, deadlines and the university bus

The student still sees and controls everything. Anything the app filled in shows a small **source badge**.

---

## 2. Design system

| Item | Value |
|---|---|
| Style | Android Material 3, phone frame 390–412 px wide |
| Primary | Indigo `#4F46E5` |
| Status colours | Success `#16A34A`, Warning `#D97706`, Danger `#DC2626` (always with text) |
| Background | `#F8FAFC`; white cards with a soft shadow; 12 px corners |
| Course colours | From the mock data |
| Source badges | Small grey pills: **auto** (attendance), **Classroom** (task, with a small Classroom-style icon), **imported** (course or slot), **New** (blue, for new Classroom tasks) |
| Font / icons | Roboto or system sans-serif · Material icons |

**Reusable components:**
- **Course chip:** a coloured pill with the course short name (PDC, TBW, MAD, CC, IM).
- **Attendance ring:** a circular ring with the %, coloured green / amber / red, with the one-line message underneath.
- **Task tile:** a course-colour bar, title, course code, source badge, due label ("Tomorrow 8:30", "in 5 days", red "Overdue"), and a checkbox.
- **Letter table:** Letter · Needed · As marks. Green rows say "Secured"; red rows say "Not possible". The D row is labelled "To pass".
- **Fake notification banner:** slides down from the top, with an app icon, text, and up to 3 action buttons.
- **Empty state** and **toast**.

---

## 3. Navigation

- Bottom bar: **Today · Courses · Tasks · Grades · More**
- **More:** Timetable · Bus · Google Classroom · Settings · Privacy · *Optional:* Money · Focus timer · Prayer times
- A floating **+** button on Today: Add task · Add marks · Add class

---

## 4. Main screens

### 1. Setup wizard
*Reached via Settings → "Replay setup (demo)".*
- 6 steps with a progress bar:
  1. Semester name and dates
  2. Attendance rule slider (75%) + mode: **Ask me after each class** / **Auto-present**, each with a one-line explanation
  3. University rules preset **"IIUI: UG regulations (Fall 2023)"** (selected), with "HEC Uniform Semester System" and "Custom" as other options. A small line under it: "Grade table, pass marks 50%, attendance more than 75%, marks split 25/25/50"
  4. Timetable: **Import from Excel** / **Add manually** / **Skip**, then an optional **Import exam date sheet**
  5. Google Classroom: **Connect** / **Skip**
  6. Notification permission card: "UniYaar reminds you before classes, buses and deadlines, and asks after each class whether you attended…" with **Allow** / **Not now**

### 2. Today
- Header: "Good afternoon, Ali" · "Mon, 14 Dec · Week 14 of 19".
- **Next class card:** "PDC · in 10 min · 16:30–17:25 · Lab 5 · Dr. Tariq Sadad".
- **Today's classes:**
  - MAD 13:45–14:40: *Finished*, with **Present / Absent / Cancelled** buttons, which become a chip after a tap ("✓ Present", "✗ Absent")
  - TBW 14:40–16:30: *Now* (a thin progress bar)
  - PDC 16:30–17:25: *Next*
  - IM 17:25–19:15: *Later*
  - Each row shows its room (from the slot) and a small "imported" badge.
- **Bus card:** "🚌 Home: Route 3 at 19:30 from Campus · your last class (IM) ends 19:15".
- **Attendance alerts:**
  - red: "CC · 73.1%: short, attend the next 3 classes"
  - amber: "MAD · 76.9%: you can't miss any more"
  - amber: "IM · 80.8%: you can miss only 1 more"
- **Due soon:** use `expected.dueSoon` (IM presentation tomorrow 17:25; PDC Assignment 3 tomorrow 11:59 pm with Classroom badge and **New**; CC lab task Wed 11:59 pm).
- **Exam chip:** "Finals in 21 days".
- *(Optional, if built)* Classroom suggestion card: "PDC teacher posted: 'Today's PDC class is cancelled, I am on leave…' · **Mark today's PDC as cancelled?**" Tapping Yes marks PDC cancelled, and the Next card becomes "IM · in 1 h 5 min · 17:25–19:15 · Lab 2". The bus home stays 19:30.

### 3. Courses
- One card per course: colour bar, code and name, credits, instructor, an attendance ring with %, the current grade chip, and an "imported" badge where applicable.

### 4. Course detail
- **Attendance tab:**
  - the big ring and message
  - the history list by date, each row with a status chip (tap to change) and a source badge (auto / notification / manual)
  - a **+ Extra class** button
- **Marks tab:**
  - for PDC: "65.5% (C+) based on 50% of the course"
  - components with weight, average and items
  - buttons: **+ Add marks** and **What do I need?**
- **Tasks tab:** this course's tasks, including Classroom ones.
- *(Optional)* Latest Classroom announcements card.

### 5. Course form
- Fields: name, code, section, credit hours, instructor, room, colour, an optional attendance rule, an optional "Remind me __ min before" override, and assessment weights with a live total ("Total: 100% ✓"). A new course starts with the IIUI split: **Sessional 25 · Mid 25 · Final 50**, with a hint "IIUI default (UG regulations, Ch. 2, Sec. 7). Split Sessional into quizzes, assignments or project as your teacher says."

### 6. Timetable
- A week grid, Mon–Fri, 08:30–19:15, with coloured blocks (short name + room). Double slots are one tall block (e.g. TBW Mon 14:40–16:30). Thursday and Friday are empty, with "No classes".
- A grey lunch band 13:05–13:45.
- Top menu: **Import timetable** · **Import exam date sheet** · **Add class** · **Mark a day off**.

### 7. Class slot sheet
- Course, weekday, start and end, room, Lecture or Lab, Delete. Overlap warning.

### 8. Import (stepper)
First choose: **Class timetable** or **Exam date sheet**. Use `timetableImportSample` and `examImportSample`.

**Class timetable:**
1. **File:** a "Choose file" button; in the prototype, it picks "Time_Table_V_2.1_Fall_2026_20-09-2026.xlsx" straight away.
2. **Layout:** "Detected: Grid (days down the side, time slots across the top, one row per batch)" and "Found 215 classes for 18 batches". A **Change** link shows the alternative "List (one row per class)" with a column-mapping table (Course, Teacher, Batch, Venue, Day/Time dropdowns).
3. **Choose your batch:** a searchable list of the 18 batches. "BSCS F23 C" is at the top with a "Saved" tag and is selected.
4. **Your classes:** "10 weekly classes in 5 courses (Mon–Wed)".
   - Groups by course (PDC, TBW, MAD, CC, IM), each expandable to show rows (day, time, room, teacher) with checkboxes, all ticked.
   - Double slots show a small note: "2 time slots joined" (e.g. TBW Mon 14:40–16:30, cells J23+K23).
   - **+ Add from another row:** a search sheet; typing "E-Com" shows the BS MISC E-Commerce rows from `addFromAnotherRowExample`.
   - **Other items in your row** (unticked): "Faculty Meeting · Tue 13:45–14:40" and "GRC Meeting · Wed 13:15–14:40". Ticking one shows "Will be added as a weekly reminder (no attendance)".
   - The MAD teacher is written two ways in the file ("Dr. Muhammaad Adeel", "Dr. Adeel"); the course uses "Dr. Adeel" (used in more cells).
5. **Review:**
   - a table of courses: code, name, short name, credits (3, editable), "Create"
   - "5 courses will be created · 10 weekly classes · reminders 10 min before"
   - an amber "1 cell couldn't be read: I77 '1' (not a class)"
   - an **Import** button → toast "Timetable imported ✓" → open Timetable

**Exam date sheet:**
1. **File:** picks "Midterm_Exam_Date_Sheet_Fall_26_MaleVersion_1.5.xlsx" → "Midterm date sheet · 59 exams".
2. **Your exams:** "5 midterms for BSCS F23" (using the saved batch). Rows show date, day, time and course. All are unticked with the note "These exams have already happened. Import them anyway as a record?" and a **Tick all** link.
3. **Import** → toast "5 exams added" → they appear in Tasks → Done as exam tasks with an "imported" badge.
4. A small note at the bottom: "When the finals date sheet comes out, import it here the same way."

### 9. Tasks
- Tabs: **Upcoming / Done**. Filter chips: All · Classroom · Mine · per course. Tasks are grouped Today · Tomorrow · This week · Later.
- Pull-to-refresh shows "Syncing Classroom…", then "Synced just now".
- Classroom tasks have an **Open in Classroom** action (toast in the prototype).
- Done shows "MAD Quiz 3 · Turned in on Classroom (auto-ticked)".

### 10. Task form
- Type, title, course, due date and time, notes, and reminders (1 day before, 2 hours before).
- For Classroom tasks, the fields are read-only, with the note "Synced from Classroom. Only notes and reminders can be changed." plus a **Hide** button.

### 11. Google Classroom
- Linked courses come from `classroomLinks` (5 linked, 1 ignored).
- **Not connected state:**
  - the explanation card (read-only access; data stays on the phone)
  - a **Connect Google Classroom** button
  - the prototype shows a fake Google account picker, then "Allow read-only access" (Allow / Cancel)
- **Connected state:**
  - account card: "ali.student@university.demo · Synced 25 min ago", with **Sync now**
  - **Linked courses** list: each Classroom class name → the app course (dropdown) or "Ignored"
  - "CS Society Announcements → Ignored"
  - **Disconnect**, which asks "Keep imported tasks?" (Keep / Delete)
- Also show a sample **blocked** state message in a collapsed "What if my university blocks it?" section.

### 12. Grades
- Stat cards: **Projected GPA 3.60** · **CGPA 3.41** · **Credits 15**.
- A small line under the cards: "IIUI: degree needs CGPA 2.00 · probation below 2.00". (The red probation notice appears only if the projected CGPA drops below 2.00.)
- Course rows: current %, letter, points, credits (MAD 78.3% B+ 3.50 · PDC 65.5% C+ 2.50 · CC 81.0% A · IM 89.8% A · TBW 80.8% A). A "Final grade received" override, which also offers W and I (left out of GPA).
- Previous semesters list with **+ Add**.

### 13. What do I need?
- Course picker (opens on PDC). Summary: "Current 65.5% (C+) · 50% remaining (Final out of 100)".
- The letter table from `expected.whatDoINeed` (PDC: A 95/100 · B+ 85 · B 75 · C+ 65 · C 55 · D+ 45 · To pass 35), and the footer from SPEC §12 ("Uses IIUI's grading table and absolute grading…").

### 14. Add marks sheet
- Course, component, title, obtained, total → updates instantly.

### 15. Bus
- **This week card** (from `expected.busThisWeek`): Mon to campus 12:30 · home 19:30; Tue 10:15 · 18:40; Wed 14:30 · 19:30; Thu and Fri "No classes". Caption: "Picked for you: the latest bus that gets you there 10 min before your first class".
- **Route cards:**
  - "Route 3 – Saddar" · my stop **Saddar** · travel **45 min** · reminder **15 min before**
  - To campus: 07:10 · 10:15 · 12:30 · 14:30
  - From campus: 13:15 · 15:15 · 17:30 · 18:40 · 19:30
  - Route 7 has no "my stop" yet, with a "Set my stop" button.
- Top card: "Next: Home at 19:30 (after IM)".
- Changing the travel time to 60 min updates the week card (Mon stays 12:30, Tue becomes 07:10, Wed becomes 12:30) and shows a toast "Bus reminders updated".

### 16. Bus route form
- Route name, my stop, travel time to campus (minutes), reminder minutes, days, and a departures table (direction, stop, time).
- **Import from Excel/CSV** button (toast in the prototype).

### 17. Settings
- **Semester:** name, dates, attendance rule, **attendance mode** (Ask me / Auto-present).
- **Reminders:** class reminder minutes (chips 5 / 10 / 15 / 30 + **Custom** number field, 0–120); Precise reminders with its explanation.
- **Timetable:** Import from Excel, Days off.
- **Google Classroom** (opens screen 11). **Bus** (opens screen 15).
- **Grades:** grading scale, previous semesters.
- **Data:** Erase all data (dialog, type ERASE), Replay setup (demo).
- **About:** Privacy.
- **"Preview notifications"** button. It shows the 4 fake banners from `notificationPreviews` one after another. The after-class banner ("Did you attend MAD (13:45–14:40)?") has **Present / Absent / Cancelled** buttons, and they really update the MAD meter (see `expected.afterMarkingTodaysMAD`).

### 18. Grading scale editor
- An editable table (Letter · Min % · Points), filled with the IIUI preset: A 80 4.00 · B+ 75 3.50 · B 70 3.00 · C+ 65 2.50 · C 60 2.00 · D+ 55 1.50 · D 50 1.00 · F 0.
- Source line: "IIUI Academic Regulations for Undergraduate Studies (Fall 2023), Ch. 2, Sec. 9. Check the latest IIUI rules."
- A preset dropdown (IIUI / HEC Uniform Semester System / Custom) and **Reset to preset**.
- An **Attendance** row: "More than 75% (IIUI)" switch, on.

---

## 5. Optional screens (lower priority, smaller)
- **Money:** "Rs 8,050 left · Rs 447/day for 18 days", category bars, and the expense list.
- **Focus timer:** a countdown with "Skip to end (demo)", and this week's minutes per course.
- **Prayer times:** Islamabad times for today, each tagged "Free ✓" or "During {course}" (Zuhr free; Asr during TBW, Maghrib during PDC, Isha during IM; see `expected.prayerVsClasses`).

---

## 6. Things to fake

| Real feature | In the prototype |
|---|---|
| Excel file reading | Use `timetableImportSample` and `examImportSample` |
| Google sign-in and Classroom sync | A fake account picker, then the mock `classroomLinks` and the Classroom tasks |
| Notifications and action buttons | Banners from "Preview notifications"; the action buttons update the state |
| Reminders and bus alarms | Text only ("Reminder set for 12:15") |
| Background sync | A "Syncing…" spinner for 1 s |

## 7. Do not build
A backend, real Google APIs, real file access, real alarms, GPS, live bus tracking, or campus complaints/activities.
