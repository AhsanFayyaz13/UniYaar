// Maps Google Classroom course data into local link rows (SPEC §6.9).

import '../models/classroom_course_data.dart';
import '../models/classroom_course_work_data.dart';
import '../models/classroom_link.dart';
import '../models/classroom_submission_data.dart';
import '../models/course.dart';
import '../models/task.dart';
import '../utils/constants.dart';

/// Maps course summaries to unlinked local rows.
/// Example: id `c1`, name `PDC` becomes an unignored link with no app course yet.
List<ClassroomLink> mapClassroomCourses(List<ClassroomCourseData> courses) {
  final List<ClassroomLink> links = [];
  for (final ClassroomCourseData course in courses) {
    final String? id = course.id?.trim();
    final String? name = course.name?.trim();
    if (id == null || id.isEmpty) {
      throw const FormatException('A Classroom course is missing its ID.');
    }
    if (name == null || name.isEmpty) {
      throw const FormatException('A Classroom course is missing its name.');
    }
    final String? section = course.section?.trim();
    links.add(
      ClassroomLink(
        classroomCourseId: id,
        classroomName: name,
        classroomSection: section == null || section.isEmpty ? null : section,
      ),
    );
  }
  return links;
}

/// Maps due coursework to local tasks and submission states to completion.
/// Example: a returned assignment is created as a completed Classroom task.
List<Task> mapClassroomTasks({
  required int courseId,
  required List<ClassroomCourseWorkData> courseWork,
  required List<ClassroomSubmissionData> submissions,
  DateTime? now,
}) {
  final Map<String, String> statesByCourseWorkId = {};
  for (final ClassroomSubmissionData submission in submissions) {
    final String? id = submission.courseWorkId?.trim();
    final String? state = submission.state?.trim();
    if (id != null && id.isNotEmpty && state != null && state.isNotEmpty) {
      statesByCourseWorkId[id] = state;
    }
  }

  final DateTime syncedAt = now ?? DateTime.now();
  final List<Task> tasks = [];
  for (final ClassroomCourseWorkData item in courseWork) {
    if (item.dueYear == null || item.dueMonth == null || item.dueDay == null) {
      continue;
    }
    final String? id = item.id?.trim();
    final String? title = item.title?.trim();
    if (id == null || id.isEmpty || title == null || title.isEmpty) {
      throw const FormatException(
        'Classroom coursework with a due date is missing its ID or title.',
      );
    }

    final DateTime dueDate = _classroomDueDate(item);
    final String state = statesByCourseWorkId[id] ?? '';
    final bool done = state == 'TURNED_IN' || state == 'RETURNED';
    tasks.add(
      Task(
        courseId: courseId,
        kind: _taskKind(item.workType, title),
        title: title,
        dueAt: dueDate.toIso8601String(),
        done: done,
        doneAt: done ? syncedAt.toIso8601String() : null,
        source: sourceClassroom,
        externalId: id,
        link: item.alternateLink,
      ),
    );
  }
  return tasks;
}

/// Matches a Classroom class to one uniquely named active app course.
/// Example: the only local course named "MAD" is selected for Classroom "MAD".
int? bestClassroomCourseMatch(ClassroomLink link, List<Course> courses) {
  final String classroomName = _normalizedCourseName(link.classroomName);
  final List<Course> matches = courses.where((Course course) {
    if (course.archived || course.id == null) {
      return false;
    }
    return [course.name, course.shortName, course.code].whereType<String>().any(
      (String name) => _normalizedCourseName(name) == classroomName,
    );
  }).toList();
  if (matches.length != 1) {
    return null;
  }
  return matches.single.id;
}

/// Converts Classroom UTC dates to local time and uses 23:59 without a time.
/// Example: a date-only due date uses local 23:59 as specified in §6.9.
DateTime _classroomDueDate(ClassroomCourseWorkData item) {
  final int year = item.dueYear!;
  final int month = item.dueMonth!;
  final int day = item.dueDay!;
  final int? hour = item.dueHour;
  final int? minute = item.dueMinute;
  if (hour == null || minute == null) {
    return DateTime(year, month, day, 23, 59);
  }

  final DateTime dueUtc = DateTime.utc(year, month, day, hour, minute);
  if (dueUtc.year != year ||
      dueUtc.month != month ||
      dueUtc.day != day ||
      dueUtc.hour != hour ||
      dueUtc.minute != minute) {
    throw const FormatException('Classroom returned an invalid due date.');
  }
  return dueUtc.toLocal();
}

/// Applies the §6.9 quiz rule for question work and quiz/test titles.
/// Example: a title containing "quiz" is mapped to kind `quiz`.
String _taskKind(String? workType, String title) {
  final String normalizedWorkType = workType?.toUpperCase() ?? '';
  final String normalizedTitle = title.toLowerCase();
  if (normalizedWorkType.contains('QUESTION') ||
      normalizedTitle.contains('quiz') ||
      normalizedTitle.contains('test')) {
    return 'quiz';
  }
  return 'assignment';
}

/// Removes case and punctuation differences for an exact course-name match.
/// Example: "Parallel & Distributed Computing" normalizes consistently.
String _normalizedCourseName(String name) {
  return name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
}
