// Matches parsed exams to courses and creates imported task values.

import '../models/course.dart';
import '../models/task.dart';
import '../utils/constants.dart';
import 'exam_sheet_parser.dart';
import 'timetable_parser.dart';

/// Matches by normalized code, or by name Dice similarity when code is absent.
/// For example, `E-Comerce` matches `E-Comerece` at the 0.75 threshold.
Course? matchExamCourse(ParsedExam exam, List<Course> courses) {
  final String? examCode = exam.code;
  if (examCode != null) {
    for (final Course course in courses) {
      if (course.code != null &&
          normalizeCourseCode(course.code!) == normalizeCourseCode(examCode)) {
        return course;
      }
    }
    return null;
  }

  Course? bestCourse;
  double bestScore = 0;
  for (final Course course in courses) {
    final double score = diceCoefficient(exam.name, course.name);
    if (score > bestScore) {
      bestScore = score;
      bestCourse = course;
    }
  }
  return bestScore >= 0.75 ? bestCourse : null;
}

/// Calculates the Dice coefficient over lower-case letter pairs, from 0 to 1.
/// For example, `E-Comerce` and `E-Comerece` meet the SPEC's 0.75 threshold.
double diceCoefficient(String first, String second) {
  final String firstLetters = first.toLowerCase().replaceAll(
    RegExp(r'[^a-z]'),
    '',
  );
  final String secondLetters = second.toLowerCase().replaceAll(
    RegExp(r'[^a-z]'),
    '',
  );
  if (firstLetters == secondLetters) {
    return 1;
  }
  if (firstLetters.length < 2 || secondLetters.length < 2) {
    return 0;
  }

  final Map<String, int> firstPairs = _letterPairCounts(firstLetters);
  final Map<String, int> secondPairs = _letterPairCounts(secondLetters);
  int overlap = 0;
  for (final MapEntry<String, int> entry in firstPairs.entries) {
    final int otherCount = secondPairs[entry.key] ?? 0;
    overlap += entry.value < otherCount ? entry.value : otherCount;
  }
  final int totalPairs = firstLetters.length - 1 + secondLetters.length - 1;
  return 2 * overlap / totalPairs;
}

/// Creates an exam task with local ISO times and a re-import-safe identifier.
/// For example, a 16:00 PDC mid becomes `exam:mid:CS363:date:16:00`.
Task importedExamTask(ParsedExam exam, {required String kind, Course? course}) {
  if (kind != 'mid' && kind != 'final') {
    throw ArgumentError.value(kind, 'kind', 'Must be mid or final.');
  }
  final String courseName = course?.name ?? exam.name;
  final String labSuffix = exam.lab ? ' (Lab)' : '';
  final String externalCode =
      normalizeCourseCode(exam.code ?? '') ?? _stableNameToken(exam.name);
  return Task(
    courseId: course?.id,
    kind: kind,
    title: '${kind == 'mid' ? 'Mid' : 'Final'}: $courseName$labSuffix',
    dueAt: '${exam.date}T${exam.start}:00',
    endAt: '${exam.date}T${exam.end}:00',
    location: exam.room,
    source: sourceImport,
    externalId: 'exam:$kind:$externalCode:${exam.date}:${exam.start}',
  );
}

/// Counts all adjacent letter pairs, e.g. `pdc` becomes `pd` and `dc`.
Map<String, int> _letterPairCounts(String value) {
  final Map<String, int> counts = {};
  for (int index = 0; index < value.length - 1; index++) {
    final String pair = value.substring(index, index + 2);
    counts.update(pair, (int count) => count + 1, ifAbsent: () => 1);
  }
  return counts;
}

/// Builds a stable readable token for exams with no course code.
String _stableNameToken(String value) {
  return value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
}
