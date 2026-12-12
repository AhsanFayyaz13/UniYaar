// One weekly class time of a course (table `class_slots`, SPEC §7).
// Used by Timetable, Today, reminders and attendance.

class ClassSlot {
  final int? id;
  final int courseId;
  final int weekday; // 1 = Monday ... 7 = Sunday
  final String startTime; // HH:mm
  final String endTime; // HH:mm
  final String? room;
  final String? teacher;
  final String kind; // lecture | lab | event (event = no attendance)
  final String source; // manual | import

  const ClassSlot({
    this.id,
    required this.courseId,
    required this.weekday,
    required this.startTime,
    required this.endTime,
    this.room,
    this.teacher,
    this.kind = 'lecture',
    this.source = 'manual',
  });

  factory ClassSlot.fromMap(Map<String, Object?> map) {
    return ClassSlot(
      id: map['id'] as int?,
      courseId: map['course_id'] as int,
      weekday: map['weekday'] as int,
      startTime: map['start_time'] as String,
      endTime: map['end_time'] as String,
      room: map['room'] as String?,
      teacher: map['teacher'] as String?,
      kind: map['kind'] as String,
      source: map['source'] as String,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'course_id': courseId,
      'weekday': weekday,
      'start_time': startTime,
      'end_time': endTime,
      'room': room,
      'teacher': teacher,
      'kind': kind,
      'source': source,
    };
  }
}
