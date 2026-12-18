// Maps Google Classroom data into local rows (SPEC §6.9): classes, tasks,
// coursework items with their status, and the list of connected accounts.

import '../models/classroom_course_data.dart';
import '../models/classroom_course_work_data.dart';
import '../models/classroom_item.dart';
import '../models/classroom_link.dart';
import '../models/classroom_submission_data.dart';
import '../models/course.dart';
import '../models/task.dart';
import '../utils/constants.dart';
import 'classroom_items.dart';

/// Maps course summaries to local rows for the account [accountEmail].
/// New classes start unticked (ignored), so only the classes the student
/// picks in "Which of these are your courses this semester?" are synced.
/// A class with no ID or name is skipped, so one bad item can't stop the sync.
/// Example: id `c1`, name `PDC` becomes an unticked link with no app course.
List<ClassroomLink> mapClassroomCourses(
  List<ClassroomCourseData> courses, {
  String? accountEmail,
}) {
  final List<ClassroomLink> links = [];
  for (final ClassroomCourseData course in courses) {
    final String? id = course.id?.trim();
    final String? name = course.name?.trim();
    if (id == null || id.isEmpty || name == null || name.isEmpty) {
      continue;
    }
    final String? section = course.section?.trim();
    links.add(
      ClassroomLink(
        classroomCourseId: id,
        classroomName: name,
        classroomSection: section == null || section.isEmpty ? null : section,
        ignored: true,
        accountEmail: accountEmail,
      ),
    );
  }
  return links;
}

/// Maps due coursework to local tasks and submission states to completion.
/// Work without a due date, ID or title, or with an impossible date, is skipped.
/// [courseId] is null for a "Classroom only" class (no timetable course).
/// Example: a returned assignment is created as a completed Classroom task.
List<Task> mapClassroomTasks({
  required int? courseId,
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
      continue;
    }

    final DateTime? dueDate = _classroomDueDate(item);
    if (dueDate == null) {
      continue;
    }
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

/// Maps all coursework of one class, with or without a due date, to
/// `classroom_items` rows with the student's submission state and grade.
/// Work without an ID or title is skipped.
/// Example: "Lab 3" returned with 18 of 20 gives state RETURNED, grade 18,
/// maxPoints 20; work with no due date gives dueAt null.
List<ClassroomItem> mapClassroomWorkItems({
  required String classroomCourseId,
  required List<ClassroomCourseWorkData> courseWork,
  required List<ClassroomSubmissionData> submissions,
}) {
  final Map<String, ClassroomSubmissionData> submissionsById = {};
  for (final ClassroomSubmissionData submission in submissions) {
    final String? id = submission.courseWorkId?.trim();
    if (id != null && id.isNotEmpty) {
      submissionsById[id] = submission;
    }
  }

  final List<ClassroomItem> items = [];
  for (final ClassroomCourseWorkData work in courseWork) {
    final String? id = work.id?.trim();
    final String? title = work.title?.trim();
    if (id == null || id.isEmpty || title == null || title.isEmpty) {
      continue;
    }
    DateTime? due;
    if (work.dueYear != null && work.dueMonth != null && work.dueDay != null) {
      due = _classroomDueDate(work);
    }
    final ClassroomSubmissionData? submission = submissionsById[id];
    final String? description = work.description?.trim();
    items.add(
      ClassroomItem(
        id: id,
        classroomCourseId: classroomCourseId,
        kind: 'work',
        title: title,
        description: description == null || description.isEmpty
            ? null
            : description,
        workType: work.workType,
        postedAt: classroomTimeToLocal(work.creationTime),
        dueAt: due?.toIso8601String(),
        state: submission?.state,
        late: submission?.late ?? false,
        grade: submission?.assignedGrade,
        maxPoints: work.maxPoints,
        link: work.alternateLink,
        attachments: encodeAttachments(work.attachments),
      ),
    );
  }
  return items;
}

/// Converts a Classroom UTC time such as "2026-12-01T05:00:00Z" to a local
/// ISO 8601 string (Pakistan: "2026-12-01T10:00:00.000"). Returns null for
/// a missing or unreadable time.
String? classroomTimeToLocal(String? utcTime) {
  if (utcTime == null) {
    return null;
  }
  final DateTime? parsed = DateTime.tryParse(utcTime.trim());
  if (parsed == null) {
    return null;
  }
  return parsed.toLocal().toIso8601String();
}

/// Reads the saved list of connected Google accounts.
/// Example: "a@iiu.edu.pk, b@gmail.com" gives ["a@iiu.edu.pk", "b@gmail.com"];
/// null or "" gives [].
List<String> splitAccounts(String? value) {
  final List<String> accounts = [];
  for (final String part in (value ?? '').split(',')) {
    final String email = part.trim();
    if (email.isNotEmpty && !accounts.contains(email)) {
      accounts.add(email);
    }
  }
  return accounts;
}

/// Writes the list of accounts back as one setting value.
/// Example: ["a@iiu.edu.pk", "b@gmail.com"] gives "a@iiu.edu.pk,b@gmail.com".
String joinAccounts(List<String> accounts) => accounts.join(',');

/// Matches a Classroom class to one active app course, or null when none
/// or more than one match.
///
/// Rule: the names are compared without case, spaces or punctuation. A course
/// matches when its name, short name or code equals the Classroom name, or
/// when the Classroom name contains its code or name (teachers often add the
/// semester or section, e.g. "CS324 PDC Fall 2026"), or has it as a whole
/// word (so short names like "PDC" match "PDC Fall 2026").
/// Example: course "PDC" with code "CS324" matches Classroom
/// "CS-324 Parallel Computing (Fall 26)" and "PDC Fall 2026".
int? bestClassroomCourseMatch(ClassroomLink link, List<Course> courses) {
  final String classroomName = _normalizedCourseName(link.classroomName);
  final Set<String> classroomWords = link.classroomName
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((String word) => word.isNotEmpty)
      .toSet();
  final List<Course> matches = courses.where((Course course) {
    if (course.archived || course.id == null) {
      return false;
    }
    for (final String? value in [course.name, course.shortName, course.code]) {
      if (value == null) {
        continue;
      }
      final String name = _normalizedCourseName(value);
      if (name.isEmpty) {
        continue;
      }
      if (name == classroomName || classroomWords.contains(name)) {
        return true;
      }
      // Very short names like "AI" would match too much by accident.
      if (name.length >= 4 && classroomName.contains(name)) {
        return true;
      }
    }
    return false;
  }).toList();
  if (matches.length != 1) {
    return null;
  }
  return matches.single.id;
}

/// Converts Classroom UTC dates to local time and uses 23:59 without a time.
/// Returns null for an impossible date such as 31 February.
/// Example: a date-only due date uses local 23:59 as specified in §6.9.
DateTime? _classroomDueDate(ClassroomCourseWorkData item) {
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
    return null;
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
