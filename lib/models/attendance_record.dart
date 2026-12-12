// One attendance mark for one class on one date (table `attendance`, SPEC §7).
// Used by the attendance meter, Today buttons and notification actions.

class AttendanceRecord {
  final int? id;
  final int courseId;
  final int? slotId; // null = extra class (or the slot was deleted)
  final String date; // YYYY-MM-DD
  final String status; // present | absent | cancelled
  final String source; // manual | notification | auto

  const AttendanceRecord({
    this.id,
    required this.courseId,
    this.slotId,
    required this.date,
    required this.status,
    this.source = 'manual',
  });

  factory AttendanceRecord.fromMap(Map<String, Object?> map) {
    return AttendanceRecord(
      id: map['id'] as int?,
      courseId: map['course_id'] as int,
      slotId: map['slot_id'] as int?,
      date: map['date'] as String,
      status: map['status'] as String,
      source: map['source'] as String,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'course_id': courseId,
      'slot_id': slotId,
      'date': date,
      'status': status,
      'source': source,
    };
  }
}
