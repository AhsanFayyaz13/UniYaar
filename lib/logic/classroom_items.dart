// Pure rules for the Classroom tab (course page and Classroom-only classes):
// the status of each piece of coursework, attached files, and turning
// materials and announcements into saved items (SPEC §6.9 v2).

import '../models/classroom_item.dart';
import '../models/component.dart';
import '../models/classroom_post_data.dart';
import 'classroom_mapper.dart';

/// Where a piece of coursework stands for the student.
enum ClassroomWorkStatus { returned, turnedIn, turnedInLate, missing, assigned }

/// Works out the status from the submission state and the due date.
///
/// Rules: RETURNED → returned; TURNED_IN → turned in (late if Classroom
/// says so); anything else (not started, or taken back) is missing when the
/// due date has passed, otherwise assigned. Work with no due date is never
/// missing.
/// Example: state CREATED, due 10 Dec, today 18 Dec → missing.
ClassroomWorkStatus classroomWorkStatus(ClassroomItem item, DateTime now) {
  if (item.state == 'RETURNED') {
    return ClassroomWorkStatus.returned;
  }
  if (item.state == 'TURNED_IN') {
    return item.late
        ? ClassroomWorkStatus.turnedInLate
        : ClassroomWorkStatus.turnedIn;
  }
  final DateTime? due = item.dueAt == null
      ? null
      : DateTime.tryParse(item.dueAt!);
  if (due != null && due.isBefore(now)) {
    return ClassroomWorkStatus.missing;
  }
  return ClassroomWorkStatus.assigned;
}

/// The words shown for the status.
/// Example: returned with grade 18 of 20 → "Returned 18/20";
/// returned with no grade → "Returned"; turned in late → "Turned in late".
String classroomWorkStatusLabel(ClassroomItem item, DateTime now) {
  switch (classroomWorkStatus(item, now)) {
    case ClassroomWorkStatus.returned:
      final double? grade = item.grade;
      if (grade == null) {
        return 'Returned';
      }
      final double? maxPoints = item.maxPoints;
      if (maxPoints == null) {
        return 'Returned ${formatPoints(grade)}';
      }
      return 'Returned ${formatPoints(grade)}/${formatPoints(maxPoints)}';
    case ClassroomWorkStatus.turnedIn:
      return 'Turned in';
    case ClassroomWorkStatus.turnedInLate:
      return 'Turned in late';
    case ClassroomWorkStatus.missing:
      return 'Missing';
    case ClassroomWorkStatus.assigned:
      return 'Assigned';
  }
}

/// Shows points without a needless ".0".
/// Example: 18.0 → "18", 17.5 → "17.5".
String formatPoints(double points) {
  if (points == points.roundToDouble()) {
    return points.round().toString();
  }
  return points.toString();
}

/// One attached file or link, read back from a saved item.
class ClassroomAttachment {
  final String title;
  final String url;

  const ClassroomAttachment({required this.title, required this.url});
}

/// Saves attachments as one "title|url" line each. A missing title uses the
/// link itself; ones without a link are skipped. "|" and line breaks in a
/// title become spaces so the text can be read back.
/// Example: [("Slides week 3", "https://drive…")] → "Slides week 3|https://drive…".
String? encodeAttachments(List<ClassroomAttachmentData> attachments) {
  final List<String> lines = [];
  for (final ClassroomAttachmentData attachment in attachments) {
    final String url = (attachment.url ?? '').trim();
    if (url.isEmpty) {
      continue;
    }
    // "|" and line breaks would break the saved format; extra spaces go too.
    String title = (attachment.title ?? '').replaceAll(RegExp(r'[|\s]+'), ' ');
    title = title.trim();
    if (title.isEmpty) {
      title = url;
    }
    lines.add('$title|$url');
  }
  if (lines.isEmpty) {
    return null;
  }
  return lines.join('\n');
}

/// Reads attachments saved by [encodeAttachments].
/// Example: "Slides|https://a" → one attachment titled "Slides".
List<ClassroomAttachment> decodeAttachments(String? value) {
  final List<ClassroomAttachment> attachments = [];
  for (final String line in (value ?? '').split('\n')) {
    final int bar = line.indexOf('|');
    if (bar <= 0 || bar == line.length - 1) {
      continue;
    }
    attachments.add(
      ClassroomAttachment(
        title: line.substring(0, bar),
        url: line.substring(bar + 1),
      ),
    );
  }
  return attachments;
}

/// Maps materials or announcements of one class to saved items.
/// [kind] is 'material' or 'announcement'. An announcement has no title, so
/// its first line is used (cut to 80 characters).
/// Posts without an ID, or with no title and no text, are skipped.
/// Example: announcement "Quiz on Monday.\nBring calculators." gets the
/// title "Quiz on Monday." and keeps the full text as its description.
List<ClassroomItem> mapClassroomPosts({
  required String classroomCourseId,
  required String kind,
  required List<ClassroomPostData> posts,
}) {
  final List<ClassroomItem> items = [];
  for (final ClassroomPostData post in posts) {
    final String? id = post.id?.trim();
    if (id == null || id.isEmpty) {
      continue;
    }
    final String text = (post.text ?? '').trim();
    String title = (post.title ?? '').trim();
    if (title.isEmpty) {
      title = _firstLine(text);
    }
    if (title.isEmpty) {
      continue;
    }
    items.add(
      ClassroomItem(
        id: id,
        classroomCourseId: classroomCourseId,
        kind: kind,
        title: title,
        description: text.isEmpty ? null : text,
        postedAt: classroomTimeToLocal(post.creationTime),
        link: post.alternateLink,
        attachments: encodeAttachments(post.attachments),
      ),
    );
  }
  return items;
}

String _firstLine(String text) {
  final String line = text.split('\n').first.trim();
  if (line.length <= 80) {
    return line;
  }
  return '${line.substring(0, 79).trimRight()}…';
}

/// US-17: true when an announcement sounds like a class is cancelled.
///
/// Rule: it mentions cancel(led), postpone(d), "no class" / "no lecture",
/// or says the class or lecture is off (e.g. "class is off", "off today").
/// Example: "Today's lecture is cancelled due to rain" → true;
/// "Office hours on Friday" → false (the word "off" alone isn't enough).
bool mentionsCancellation(String text) {
  final String lower = text.toLowerCase();
  final List<RegExp> patterns = [
    RegExp(r'\bcancel'),
    RegExp(r'\bpostpone'),
    RegExp(r'\bno (class|classes|lecture|lectures)\b'),
    RegExp(r'\b(class|classes|lecture|lectures)( is| are| will be)? off\b'),
    RegExp(r'\boff today\b'),
  ];
  return patterns.any((RegExp pattern) => pattern.hasMatch(lower));
}

/// US-18: the Marks component a returned Classroom grade most likely belongs
/// to, or null when none fits.
///
/// Rule: quiz-type work (a question, or "quiz"/"test" in the title) goes to
/// a component named like "Quiz"; other work to one named like "Assignment".
/// Example: "Quiz 2" with components [Quizzes, Assignments, Mid, Final]
/// → Quizzes.
int? suggestedComponentId(ClassroomItem item, List<Component> components) {
  final String title = item.title.toLowerCase();
  final String workType = (item.workType ?? '').toUpperCase();
  final bool quiz =
      workType.contains('QUESTION') ||
      title.contains('quiz') ||
      title.contains('test');
  final String wanted = quiz ? 'quiz' : 'assign';
  for (final Component component in components) {
    if (component.name.toLowerCase().contains(wanted)) {
      return component.id;
    }
  }
  return null;
}
