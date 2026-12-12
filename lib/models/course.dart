// A course the student takes (table `courses`, SPEC §7).
// Used by Courses, Timetable, Attendance, Grades and Tasks.

class Course {
  final int? id;
  final String name;
  final String? shortName; // e.g. PDC, MAD
  final String? code; // e.g. CS363
  final String? section;
  final double creditHours;
  final String? instructor;
  final String? room;
  final int color; // ARGB int from the course palette
  final double? attendanceRule; // null = semester rule
  final int? reminderMinutes; // null = global setting
  final String? actualGrade; // null = projection; 'W' or 'I' = left out of GPA
  final String? repeatOldGrade; // Could: old grade when repeating
  final String source; // manual | import
  final bool archived;

  const Course({
    this.id,
    required this.name,
    this.shortName,
    this.code,
    this.section,
    required this.creditHours,
    this.instructor,
    this.room,
    required this.color,
    this.attendanceRule,
    this.reminderMinutes,
    this.actualGrade,
    this.repeatOldGrade,
    this.source = 'manual',
    this.archived = false,
  });

  factory Course.fromMap(Map<String, Object?> map) {
    return Course(
      id: map['id'] as int?,
      name: map['name'] as String,
      shortName: map['short_name'] as String?,
      code: map['code'] as String?,
      section: map['section'] as String?,
      creditHours: (map['credit_hours'] as num).toDouble(),
      instructor: map['instructor'] as String?,
      room: map['room'] as String?,
      color: map['color'] as int,
      attendanceRule: (map['attendance_rule'] as num?)?.toDouble(),
      reminderMinutes: map['reminder_minutes'] as int?,
      actualGrade: map['actual_grade'] as String?,
      repeatOldGrade: map['repeat_old_grade'] as String?,
      source: map['source'] as String,
      archived: map['archived'] == 1,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'name': name,
      'short_name': shortName,
      'code': code,
      'section': section,
      'credit_hours': creditHours,
      'instructor': instructor,
      'room': room,
      'color': color,
      'attendance_rule': attendanceRule,
      'reminder_minutes': reminderMinutes,
      'actual_grade': actualGrade,
      'repeat_old_grade': repeatOldGrade,
      'source': source,
      'archived': archived ? 1 : 0,
    };
  }

  /// The short name if there is one, otherwise the full name.
  String get displayName => shortName ?? name;
}
