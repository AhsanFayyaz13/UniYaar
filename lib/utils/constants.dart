// App-wide constants: settings keys and defaults, the course colour palette,
// and the university rule presets (SPEC §6.0, §6.3, §7, §11).
// Shared file: tell the group before changing it.
// No Flutter imports here, so lib/logic/ and tests can use it too.

const String appName = 'UniYaar';
const String appTagline = 'Your uni ka yaar';
const String defaultUniversity = 'IIUI';

/// Degrees offered in the About you degree menu. The student can also type
/// their own, so this list doesn't need to be complete.
const List<String> suggestedDegrees = [
  'BSCS',
  'BSSE',
  'BSIT',
  'BSAI',
  'BS Data Science',
  'BS Cyber Security',
  'BS Mathematics',
  'BS Physics',
  'BBA',
  'MSCS',
];

/// Undergraduate programs have 8 semesters, but some (e.g. 5-year degrees or
/// repeat semesters) go up to 10, so the semester picker shows 1 to 10.
const int maxStudentSemester = 10;

// ---------------------------------------------------------------------------
// Settings keys (the `settings` table is key → value text, SPEC §7)
// ---------------------------------------------------------------------------
class SettingsKeys {
  static const String semesterName = 'semester_name';
  static const String semesterStart = 'semester_start';
  static const String semesterEnd = 'semester_end';
  static const String attendanceRule = 'attendance_rule';
  static const String attendanceMode = 'attendance_mode'; // 'ask' | 'auto'
  static const String attendanceStrict = 'attendance_strict'; // 1 = more than t (IIUI)
  static const String rulesPreset = 'rules_preset';
  static const String autoPresentSince = 'auto_present_since';
  static const String reminderMinutes = 'reminder_minutes';
  static const String myBatch = 'my_batch';
  static const String importExtraClasses = 'import_extra_classes'; // "batch|code" lines, see logic/import_extras.dart
  static const String preciseReminders = 'precise_reminders';
  static const String classroomConnected = 'classroom_connected';
  static const String classroomEmail = 'classroom_email'; // v1, kept for upgrades
  static const String classroomAccounts = 'classroom_accounts'; // v2: comma list of emails
  static const String classroomExpiredAccounts = 'classroom_expired_accounts'; // v2: comma list
  static const String classroomLastSync = 'classroom_last_sync';
  static const String classroomNeedsReconnect = 'classroom_needs_reconnect'; // 1 = sign-in expired
  static const String classroomNewTaskIds = 'classroom_new_task_ids'; // comma list, shown as "New"
  // Optional student profile (no account: stored only on this phone)
  static const String studentName = 'student_name';
  static const String studentUniversity = 'student_university';
  static const String studentProgram = 'student_program'; // e.g. BSCS F23 C
  static const String studentRegNo = 'student_reg_no';
  static const String studentDegree = 'student_degree'; // e.g. BSCS
  static const String studentSemester = 'student_semester'; // '1' to '10'
  static const String studentPhoto = 'student_photo'; // file path in app storage
  static const String monthlyBudget = 'monthly_budget';
  static const String prayerEnabled = 'prayer_enabled';
  static const String prayerCity = 'prayer_city';
  static const String prayerMadhab = 'prayer_madhab';
  static const String setupDone = 'setup_done';
  static const String themeMode = 'theme_mode'; // 'system' | 'light' | 'dark'
  static const String notificationSound = 'notification_sound'; // see notificationSounds
}

// Notification sound choices in Settings (one sound for all UniYaar
// notifications). The value is saved in SettingsKeys.notificationSound.
const String soundDefault = 'default';
const String soundRingtone = 'ringtone';
const String soundAlarm = 'alarm';
const String soundSilent = 'silent';
const Map<String, String> notificationSounds = {
  soundDefault: 'Default notification sound',
  soundRingtone: 'Phone ringtone',
  soundAlarm: 'Alarm sound',
  soundSilent: 'Silent',
};

// Attendance modes
const String attendanceModeAsk = 'ask';
const String attendanceModeAuto = 'auto';

// Rule presets (SPEC §6.0)
const String presetIiui = 'iiui_ug_2023';
const String presetHec = 'hec_uss';
const String presetCustom = 'custom';

/// Values written to `settings` when the database is first created.
const Map<String, String> defaultSettings = {
  SettingsKeys.attendanceRule: '0.75',
  SettingsKeys.attendanceMode: attendanceModeAsk,
  SettingsKeys.attendanceStrict: '1',
  SettingsKeys.rulesPreset: presetIiui,
  SettingsKeys.reminderMinutes: '10',
  SettingsKeys.preciseReminders: '0',
  SettingsKeys.classroomConnected: '0',
  SettingsKeys.prayerEnabled: '0',
  SettingsKeys.setupDone: '0',
};

// Limits from SPEC §3 (US-2) and §7 validation
const int minReminderMinutes = 0;
const int maxReminderMinutes = 120;
const List<int> reminderQuickChips = [5, 10, 15, 30];
const double minAttendanceRule = 0.50;
const double maxAttendanceRule = 0.95;

// ---------------------------------------------------------------------------
// Course colour palette (SPEC §11): 8 colours as ARGB ints
// ---------------------------------------------------------------------------
const List<int> coursePalette = [
  0xFF4F46E5, // indigo
  0xFF0891B2, // cyan
  0xFF16A34A, // green
  0xFFD97706, // amber
  0xFFDC2626, // red
  0xFFDB2777, // pink
  0xFF7C3AED, // violet
  0xFF475569, // slate
];

// ---------------------------------------------------------------------------
// Grade scale presets (SPEC §6.0, §6.3)
// ---------------------------------------------------------------------------
class GradePresetRow {
  final String letter;
  final double minPercent;
  final double points;

  const GradePresetRow(this.letter, this.minPercent, this.points);
}

/// IIUI: UG regulations (Fall 2023), Ch. 2, Sec. 9, cl. 2. There is no A- or B-.
const List<GradePresetRow> iiuiGradeScale = [
  GradePresetRow('A', 80, 4.00),
  GradePresetRow('B+', 75, 3.50),
  GradePresetRow('B', 70, 3.00),
  GradePresetRow('C+', 65, 2.50),
  GradePresetRow('C', 60, 2.00),
  GradePresetRow('D+', 55, 1.50),
  GradePresetRow('D', 50, 1.00),
  GradePresetRow('F', 0, 0.00),
];

/// HEC Uniform Semester System (alternative preset, SPEC §6.0).
const List<GradePresetRow> hecGradeScale = [
  GradePresetRow('A', 85, 4.00),
  GradePresetRow('A-', 80, 3.66),
  GradePresetRow('B+', 75, 3.33),
  GradePresetRow('B', 71, 3.00),
  GradePresetRow('B-', 68, 2.66),
  GradePresetRow('C+', 64, 2.33),
  GradePresetRow('C', 61, 2.00),
  GradePresetRow('C-', 58, 1.66),
  GradePresetRow('D+', 54, 1.33),
  GradePresetRow('D', 50, 1.00),
  GradePresetRow('F', 0, 0.00),
];

const String iiuiPresetName = 'IIUI: UG regulations (Fall 2023)';
const String hecPresetName = 'HEC Uniform Semester System';
const String presetDisclaimer =
    "Check the latest IIUI regulations and your teacher's course outline.";

// Default assessment components for a new course (IIUI split, SPEC §6.2)
class DefaultComponent {
  final String name;
  final double weight;
  final double? plannedTotal;

  const DefaultComponent(this.name, this.weight, this.plannedTotal);
}

const List<DefaultComponent> iiuiDefaultComponents = [
  DefaultComponent('Sessional', 25, null),
  DefaultComponent('Mid', 25, 50),
  DefaultComponent('Final', 50, 100),
];

// ---------------------------------------------------------------------------
// Values stored in `source` / `kind` columns (SPEC §7)
// ---------------------------------------------------------------------------
const String sourceManual = 'manual';
const String sourceImport = 'import';
const String sourceClassroom = 'classroom';
const String sourceNotification = 'notification';
const String sourceAuto = 'auto';

const String slotKindLecture = 'lecture';
const String slotKindLab = 'lab';
const String slotKindEvent = 'event';

const List<String> taskKinds = [
  'assignment',
  'quiz',
  'presentation',
  'project',
  'mid',
  'final',
  'other',
];
