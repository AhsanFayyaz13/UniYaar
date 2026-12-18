// One thing posted in a ticked Google Classroom class: coursework (with the
// student's submission state and grade), a material, or an announcement.
// Table `classroom_items` (SPEC §7, schema v2). Read-only copies, used by the
// Classroom screen and the course Classroom tab.

class ClassroomItem {
  final String id;
  final String classroomCourseId;
  final String kind; // 'work' | 'material' | 'announcement'
  final String title;
  final String? description;
  final String? workType;
  final String? postedAt; // ISO 8601 local
  final String? dueAt; // ISO 8601 local, null = no due date
  final String? state; // e.g. TURNED_IN, RETURNED, CREATED
  final bool late;
  final double? grade;
  final double? maxPoints;
  final String? link;
  final String? attachments; // one "title|url" per line

  const ClassroomItem({
    required this.id,
    required this.classroomCourseId,
    required this.kind,
    required this.title,
    this.description,
    this.workType,
    this.postedAt,
    this.dueAt,
    this.state,
    this.late = false,
    this.grade,
    this.maxPoints,
    this.link,
    this.attachments,
  });

  factory ClassroomItem.fromMap(Map<String, Object?> map) {
    return ClassroomItem(
      id: map['id'] as String,
      classroomCourseId: map['classroom_course_id'] as String,
      kind: map['kind'] as String,
      title: map['title'] as String,
      description: map['description'] as String?,
      workType: map['work_type'] as String?,
      postedAt: map['posted_at'] as String?,
      dueAt: map['due_at'] as String?,
      state: map['state'] as String?,
      late: map['late'] == 1,
      grade: (map['grade'] as num?)?.toDouble(),
      maxPoints: (map['max_points'] as num?)?.toDouble(),
      link: map['link'] as String?,
      attachments: map['attachments'] as String?,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'classroom_course_id': classroomCourseId,
      'kind': kind,
      'title': title,
      'description': description,
      'work_type': workType,
      'posted_at': postedAt,
      'due_at': dueAt,
      'state': state,
      'late': late ? 1 : 0,
      'grade': grade,
      'max_points': maxPoints,
      'link': link,
      'attachments': attachments,
    };
  }
}
