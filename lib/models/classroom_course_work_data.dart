// Read-only coursework fields used by the Classroom mapper.

class ClassroomCourseWorkData {
  final String? id;
  final String? title;
  final String? workType;
  final String? alternateLink;
  final int? dueYear;
  final int? dueMonth;
  final int? dueDay;
  final int? dueHour;
  final int? dueMinute;

  const ClassroomCourseWorkData({
    required this.id,
    required this.title,
    required this.workType,
    required this.alternateLink,
    required this.dueYear,
    required this.dueMonth,
    required this.dueDay,
    required this.dueHour,
    required this.dueMinute,
  });
}
