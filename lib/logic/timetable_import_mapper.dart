// Suggests course details from parsed weekly sessions before the user reviews them.

import '../models/course.dart';
import '../utils/constants.dart';
import 'timetable_parser.dart';

class CourseImportSuggestion {
  final String code;
  final String name;
  final String shortName;
  final double creditHours;
  final String? instructor;
  final String? room;
  final int color;
  final List<TimetableSession> sessions;

  const CourseImportSuggestion({
    required this.code,
    required this.name,
    required this.shortName,
    required this.creditHours,
    required this.instructor,
    required this.room,
    required this.color,
    required this.sessions,
  });

  /// Builds an editable course suggestion, e.g. a PDC import with 4 credits.
  Course toCourse({int? id}) {
    return Course(
      id: id,
      name: name,
      shortName: shortName,
      code: code,
      creditHours: creditHours,
      instructor: instructor,
      room: room,
      color: color,
      source: sourceImport,
    );
  }
}

/// Groups sessions by code and suggests names, abbreviations, credits and defaults.
/// For example, 3 lecture cells and 3 lab cells suggest 4 credit hours.
List<CourseImportSuggestion> suggestImportedCourses(
  List<TimetableSession> sessions,
) {
  final Map<String, List<TimetableSession>> byCode = {};
  for (final TimetableSession session in sessions) {
    byCode.putIfAbsent(session.code, () => []).add(session);
  }

  final List<CourseImportSuggestion> suggestions = [];
  int colorIndex = 0;
  for (final MapEntry<String, List<TimetableSession>> entry in byCode.entries) {
    final List<TimetableSession> courseSessions = entry.value;
    final String name = _longestCourseName(courseSessions) ?? entry.key;
    final String shortName = _shortCourseName(courseSessions, name);
    final int lectureCells = _cellCount(courseSessions, 'lecture');
    final int labCells = _cellCount(courseSessions, 'lab');
    final double creditHours = ((lectureCells + labCells / 3) * 2).round() / 2;
    suggestions.add(
      CourseImportSuggestion(
        code: entry.key,
        name: name,
        shortName: shortName,
        creditHours: creditHours,
        instructor: _mostCommon(
          courseSessions,
          (TimetableSession item) => item.teacher,
        ),
        room: _mostCommon(courseSessions, (TimetableSession item) => item.room),
        color: coursePalette[colorIndex % coursePalette.length],
        sessions: List<TimetableSession>.unmodifiable(courseSessions),
      ),
    );
    colorIndex++;
  }
  return suggestions;
}

/// Chooses the longest non-empty name variant, e.g. the full PDC title.
String? _longestCourseName(List<TimetableSession> sessions) {
  final List<String> names = sessions
      .map((TimetableSession item) => item.name?.trim() ?? '')
      .where((String name) => name.isNotEmpty)
      .toList();
  if (names.isEmpty) {
    return null;
  }
  return names.reduce(
    (String longest, String candidate) =>
        candidate.length > longest.length ? candidate : longest,
  );
}

/// Picks the shortest all-caps label up to six letters, else uses initials.
/// For example, `PDC` wins over the full name; Mobile Application Development becomes MAD.
String _shortCourseName(List<TimetableSession> sessions, String fullName) {
  final List<String> acronyms = sessions
      .map((TimetableSession item) => item.name?.trim() ?? '')
      .where(
        (String name) =>
            name.length <= 6 && RegExp(r'^[A-Z]{1,6}$').hasMatch(name),
      )
      .toList();
  if (acronyms.isNotEmpty) {
    acronyms.sort((String first, String second) {
      final int byLength = first.length.compareTo(second.length);
      return byLength == 0 ? first.compareTo(second) : byLength;
    });
    return acronyms.first;
  }

  const Set<String> ignoredWords = {
    'a',
    'an',
    'and',
    'for',
    'in',
    'of',
    'the',
    'to',
  };
  final List<String> words = fullName
      .toLowerCase()
      .split(RegExp(r'[^a-z]+'))
      .where((String word) => word.isNotEmpty && !ignoredWords.contains(word))
      .toList();
  if (words.isEmpty) {
    return fullName.trim();
  }
  return words.map((String word) => word[0].toUpperCase()).join();
}

/// Counts each original time-slot cell, e.g. two merged lecture cells count twice.
int _cellCount(List<TimetableSession> sessions, String kind) {
  int count = 0;
  for (final TimetableSession session in sessions) {
    if (session.type == kind) {
      count += session.cells.length;
    }
  }
  return count;
}

/// Selects the most frequent teacher or room weighted by occupied slot cells.
String? _mostCommon(
  List<TimetableSession> sessions,
  String? Function(TimetableSession) valueOf,
) {
  final Map<String, int> counts = {};
  for (final TimetableSession session in sessions) {
    final String? value = valueOf(session)?.trim();
    if (value == null || value.isEmpty) {
      continue;
    }
    counts.update(
      value,
      (int count) => count + session.cells.length,
      ifAbsent: () => session.cells.length,
    );
  }
  String? mostCommon;
  int highestCount = 0;
  for (final MapEntry<String, int> entry in counts.entries) {
    if (entry.value > highestCount) {
      mostCommon = entry.key;
      highestCount = entry.value;
    }
  }
  return mostCommon;
}
