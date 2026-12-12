// Could: one focus timer session (table `focus_sessions`, US-21).

class FocusSession {
  final int? id;
  final int? courseId;
  final String startedAt; // ISO 8601 local date-time
  final int plannedMinutes;
  final int actualMinutes;
  final bool completed;

  const FocusSession({
    this.id,
    this.courseId,
    required this.startedAt,
    required this.plannedMinutes,
    required this.actualMinutes,
    required this.completed,
  });

  factory FocusSession.fromMap(Map<String, Object?> map) {
    return FocusSession(
      id: map['id'] as int?,
      courseId: map['course_id'] as int?,
      startedAt: map['started_at'] as String,
      plannedMinutes: map['planned_minutes'] as int,
      actualMinutes: map['actual_minutes'] as int,
      completed: map['completed'] == 1,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'course_id': courseId,
      'started_at': startedAt,
      'planned_minutes': plannedMinutes,
      'actual_minutes': actualMinutes,
      'completed': completed ? 1 : 0,
    };
  }
}
