// Links a Google Classroom class to an app course (table `classroom_links`, SPEC §7, §6.9).

class ClassroomLink {
  final String classroomCourseId;
  final String classroomName;
  final String? classroomSection;
  final int? courseId; // null = not linked yet
  final bool ignored;

  const ClassroomLink({
    required this.classroomCourseId,
    required this.classroomName,
    this.classroomSection,
    this.courseId,
    this.ignored = false,
  });

  factory ClassroomLink.fromMap(Map<String, Object?> map) {
    return ClassroomLink(
      classroomCourseId: map['classroom_course_id'] as String,
      classroomName: map['classroom_name'] as String,
      classroomSection: map['classroom_section'] as String?,
      courseId: map['course_id'] as int?,
      ignored: map['ignored'] == 1,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'classroom_course_id': classroomCourseId,
      'classroom_name': classroomName,
      'classroom_section': classroomSection,
      'course_id': courseId,
      'ignored': ignored ? 1 : 0,
    };
  }
}
