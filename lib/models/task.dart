// A task or deadline: manual, from Classroom, or an imported exam (table `tasks`, SPEC §7).
// Used by Tasks, Today (due soon, exam countdown) and task reminders.

class Task {
  final int? id;
  final int? courseId;
  final String kind; // assignment | quiz | presentation | project | mid | final | other
  final String title;
  final String dueAt; // ISO 8601 local date-time
  final String? endAt;
  final String? location;
  final String? notes;
  final bool done;
  final String? doneAt;
  final bool hidden;
  final bool remindDayBefore;
  final bool remindTwoHours;
  final String source; // manual | classroom | import
  final String? externalId; // Classroom courseWork id, or exam:{kind}:{code}:{date}:{start}
  final String? link; // Classroom alternateLink

  const Task({
    this.id,
    this.courseId,
    required this.kind,
    required this.title,
    required this.dueAt,
    this.endAt,
    this.location,
    this.notes,
    this.done = false,
    this.doneAt,
    this.hidden = false,
    this.remindDayBefore = true,
    this.remindTwoHours = true,
    this.source = 'manual',
    this.externalId,
    this.link,
  });

  factory Task.fromMap(Map<String, Object?> map) {
    return Task(
      id: map['id'] as int?,
      courseId: map['course_id'] as int?,
      kind: map['kind'] as String,
      title: map['title'] as String,
      dueAt: map['due_at'] as String,
      endAt: map['end_at'] as String?,
      location: map['location'] as String?,
      notes: map['notes'] as String?,
      done: map['done'] == 1,
      doneAt: map['done_at'] as String?,
      hidden: map['hidden'] == 1,
      remindDayBefore: map['remind_day_before'] == 1,
      remindTwoHours: map['remind_two_hours'] == 1,
      source: map['source'] as String,
      externalId: map['external_id'] as String?,
      link: map['link'] as String?,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'course_id': courseId,
      'kind': kind,
      'title': title,
      'due_at': dueAt,
      'end_at': endAt,
      'location': location,
      'notes': notes,
      'done': done ? 1 : 0,
      'done_at': doneAt,
      'hidden': hidden ? 1 : 0,
      'remind_day_before': remindDayBefore ? 1 : 0,
      'remind_two_hours': remindTwoHours ? 1 : 0,
      'source': source,
      'external_id': externalId,
      'link': link,
    };
  }
}
