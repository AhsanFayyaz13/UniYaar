// Links a Google Classroom class to an app course (table `classroom_links`, SPEC §7, §6.9).
// ignored = true means "not one of my courses this semester". courseId null
// with ignored = false means a "Classroom only" class (no timetable course).

class ClassroomLink {
  final String classroomCourseId;
  final String classroomName;
  final String? classroomSection;
  final int? courseId; // null = not linked to an app course
  final bool ignored;
  final String? accountEmail; // the Google account it came from (v2)

  const ClassroomLink({
    required this.classroomCourseId,
    required this.classroomName,
    this.classroomSection,
    this.courseId,
    this.ignored = false,
    this.accountEmail,
  });

  factory ClassroomLink.fromMap(Map<String, Object?> map) {
    return ClassroomLink(
      classroomCourseId: map['classroom_course_id'] as String,
      classroomName: map['classroom_name'] as String,
      classroomSection: map['classroom_section'] as String?,
      courseId: map['course_id'] as int?,
      ignored: map['ignored'] == 1,
      accountEmail: map['account_email'] as String?,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'classroom_course_id': classroomCourseId,
      'classroom_name': classroomName,
      'classroom_section': classroomSection,
      'course_id': courseId,
      'ignored': ignored ? 1 : 0,
      'account_email': accountEmail,
    };
  }
}
