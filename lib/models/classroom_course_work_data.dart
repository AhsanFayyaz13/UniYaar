// Read-only coursework fields used by the Classroom mapper.

import 'classroom_post_data.dart';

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
  final String? description;
  final String? creationTime; // UTC, RFC 3339 (e.g. 2026-12-01T05:00:00Z)
  final double? maxPoints;
  final List<ClassroomAttachmentData> attachments;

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
    this.description,
    this.creationTime,
    this.maxPoints,
    this.attachments = const [],
  });
}
