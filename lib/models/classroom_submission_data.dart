// Read-only student submission fields used by the Classroom mapper.

class ClassroomSubmissionData {
  final String? courseWorkId;
  final String? state;
  final bool late;
  final double? assignedGrade; // set only after the teacher returns the work

  const ClassroomSubmissionData({
    required this.courseWorkId,
    required this.state,
    this.late = false,
    this.assignedGrade,
  });
}
