Build a clickable **mobile app prototype** called **UniYaar** (tagline: *"Your uni ka yaar"*; *yaar* means friend/mate in Urdu): a personal app for a university student in Pakistan that **fills itself in**, so the student types as little as possible. It is a design prototype only: **no backend, no real Google sign-in, no real file reading, no real notifications.** Load `3_MOCK_DATA.json`, keep all changes in memory, and follow `2_PROTOTYPE_BRIEF.md` for every screen. The current time is `demoNow` (Monday 14 Dec 2026, 16:20).

**What the app does**
- **Imports the timetable** from the university's shared Excel file. The student picks their batch (e.g. "BSCS F23 C"), unticks anything they don't take, and the week timetable and class reminders are created.
- **Imports exam dates** from the university's exam date sheet (mids now, finals later). The student's exams become exam tasks with reminders and a countdown.
- **Syncs deadlines from Google Classroom** (read-only). Assignments become tasks with reminders, and are ticked off automatically once turned in.
- **Attendance in one tap, or none:** after each class, a notification asks "Did you attend?" with Present / Absent / Cancelled buttons. Or the student chooses Auto-present. A meter for each course shows "You can miss 2 more classes" or "Short: attend the next 3". It follows IIUI's rule: **more than 75%** is needed, so exactly 75% counts as short.
- **Class reminders** any number of minutes before, and **university bus reminders**: the app picks the right bus to campus for each day's first class ("Route 3 leaves Saddar in 15 min"), plus the first bus home after the last class.
- **Marks and "What do I need?"** ("B needs 75/100 in the PDC final · A needs 95/100 · 35/100 to pass"), and projected GPA and CGPA. Grades use **IIUI's official grading table** (A 80+ = 4.00, B+ 75 = 3.50, B 70 = 3.00, C+ 65 = 2.50, C 60 = 2.00, D+ 55 = 1.50, D 50 = 1.00, F below 50) and the IIUI marks split (Sessional 25 · Mid 25 · Final 50).
- Optional extras (smaller, lower priority): Money, Focus timer, Prayer times.

**Navigation:** bottom bar **Today · Courses · Tasks · Grades · More** (More = Timetable, Bus, Google Classroom, Settings, plus the optional screens).

**Screens (18 main + 3 optional):** Setup wizard (6 steps), Today, Courses, Course detail (Attendance / Marks / Tasks), Course form, Timetable, Class slot sheet, **Import (class timetable or exam date sheet)**, Tasks, Task form, **Google Classroom**, Grades, What do I need?, Add marks sheet, **Bus**, **Bus route form**, Settings, Grading scale editor · optional: Money, Focus, Prayer.

**Look and feel:**
- Android Material 3, phone-sized (390–412 px wide), clean and calm.
- Primary indigo `#4F46E5`. Green, amber and red for status, always with words. 12 px rounded cards.
- Each course has its own colour and a short name (PDC, TBW, MAD, CC, IM).
- Small grey **source badges** show what the app filled in by itself: "auto", "notification", "Classroom", "imported".

**Demo moments that must work (numbers are in `expected` in the mock data):**
1. **Import timetable:** More → Timetable → Import timetable → "Time_Table_V_2.1_Fall_2026_20-09-2026.xlsx" → "Found 215 classes for 18 batches" → choose "BSCS F23 C" → "10 weekly classes in 5 courses (Mon–Wed)" + 2 unticked other items + 1 problem cell (I77) → Import → the Timetable fills in with "imported" badges; Thursday and Friday say "No classes".
2. **Import exams:** Import exam date sheet → "Midterm date sheet · 59 exams" → "5 midterms for BSCS F23" (past, unticked) → Tick all → Import → toast "5 exams added".
3. **Classroom:** the Google Classroom screen shows "Connected · Synced 25 min ago", 5 linked courses + 1 ignored. Tasks shows Classroom badges, "New" on PDC Assignment 3, and MAD Quiz 3 in Done ("Turned in on Classroom").
4. **Attendance notification:** Settings → "Preview notifications" → "Did you attend MAD (13:45–14:40)?" with 3 buttons. Tapping **Absent** turns the MAD meter red: "74.1% · Short: attend the next 2 classes". Tapping **Present** instead gives "77.8% · You can't miss any more classes".
5. **Today:** "Mon, 14 Dec · Week 14 of 19", "PDC in 10 min · Lab 5", MAD finished with Present/Absent/Cancelled, TBW happening now, IM later, a bus card "Home: Route 3 at 19:30 from Campus", and "Finals in 21 days".
6. **What do I need?** for PDC: "Current 65.5% (C+)" and "A: 95/100 · B: 75/100 · To pass: 35/100 in Final". Adding a mark updates it straight away.
7. **Grades:** projected GPA **3.60**, CGPA **3.41**, 15 credits. The grading scale screen shows "IIUI: UG regulations (Fall 2023)" with its source.
8. **Bus:** the "This week" card shows a different bus to campus for each class day (Mon 12:30, Tue 10:15, Wed 14:30), none on Thu/Fri, and "Next: Home at 19:30 (after IM)".

Make every button do something visible: navigate, update state, or show a toast. No dead ends.
