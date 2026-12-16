// Parses exam date sheets into pure records for later course matching.

import 'timetable_parser.dart';

final RegExp _examDatePattern = RegExp(
  r'(\d{1,2})\s*/\s*(\d{1,2})\s*/\s*(\d{4})',
);

class ParsedExam {
  final String date;
  final String start;
  final String end;
  final String? code;
  final String name;
  final bool lab;
  final String? teachers;
  final String batches;
  final String? room;
  final int row;

  const ParsedExam({
    required this.date,
    required this.start,
    required this.end,
    required this.code,
    required this.name,
    required this.lab,
    required this.teachers,
    required this.batches,
    required this.room,
    required this.row,
  });
}

class ExamSheetParseProblem {
  final int row;
  final String course;
  final String reason;

  const ExamSheetParseProblem({
    required this.row,
    required this.course,
    required this.reason,
  });
}

class ExamSheetParseResult {
  final String kind;
  final List<ParsedExam> exams;
  final List<ExamSheetParseProblem> problems;

  const ExamSheetParseResult({
    required this.kind,
    required this.exams,
    required this.problems,
  });
}

/// Parses rows with merged ranges expanded, carrying date and time down the sheet.
/// For example, `2:30 -4:00` is inferred as 14:30–16:00.
ExamSheetParseResult parseExamSheet(List<List<String?>> inputRows) {
  final List<List<String?>> rows = _normalizeRows(inputRows);
  final _ExamHeader? header = _findHeader(rows);
  if (header == null) {
    throw const FormatException(
      'No exam-sheet header containing Course and Batch was found.',
    );
  }
  final int? dateColumn = header.columns['date'];
  final int? courseColumn = header.columns['course'];
  final int? batchColumn = header.columns['batch'];
  if (dateColumn == null || courseColumn == null || batchColumn == null) {
    throw const FormatException(
      'The exam sheet needs Date, Course, and Batch columns.',
    );
  }

  final String title = rows
      .take(header.row)
      .expand((List<String?> row) => row)
      .whereType<String>()
      .join(' ')
      .toLowerCase();
  final String kind = RegExp(r'final|terminal').hasMatch(title)
      ? 'final'
      : 'mid';

  final List<ParsedExam> exams = [];
  final List<ExamSheetParseProblem> problems = [];
  String? currentDate;
  TimetableTimeRange? currentTime;

  for (int row = header.row + 1; row < rows.length; row++) {
    final String dateText = _cellAt(rows, row, dateColumn);
    final DateTime? parsedDate = _parseDate(dateText);
    if (parsedDate != null) {
      currentDate = _formatDate(parsedDate);
      continue;
    }

    final TimetableTimeRange? rowTime = parseTimeRange(dateText);
    if (rowTime != null) {
      currentTime = rowTime;
    }

    final String courseText = _cellAt(rows, row, courseColumn);
    if (courseText.isEmpty) {
      continue;
    }
    final String batchText = _cellAt(rows, row, batchColumn);
    if (currentDate == null || currentTime == null || batchText.isEmpty) {
      problems.add(
        ExamSheetParseProblem(
          row: row + 1,
          course: courseText,
          reason: 'Missing exam date, time, or batch.',
        ),
      );
      continue;
    }

    final ParsedTimetableCell parsedCourse = parseClassCell(courseText);
    final bool hasCode =
        parsedCourse.kind == TimetableCellKind.classSession &&
        parsedCourse.code != null;
    final String? teacher = _optionalCellAt(
      rows,
      row,
      header.columns['teacher'],
    );
    final String? room = _optionalCellAt(rows, row, header.columns['room']);
    final Map<String, String> time = currentTime.toMap();
    exams.add(
      ParsedExam(
        date: currentDate,
        start: time['start']!,
        end: time['end']!,
        code: hasCode ? parsedCourse.code : null,
        name: hasCode ? parsedCourse.name ?? courseText : courseText,
        lab: hasCode && parsedCourse.type == 'lab',
        teachers: teacher,
        batches: batchText,
        room: room,
        row: row + 1,
      ),
    );
  }

  return ExamSheetParseResult(kind: kind, exams: exams, problems: problems);
}

/// Finds the first row containing both Course and Batch labels.
/// For example, a title in row 1 and headers in row 2 returns index 1.
_ExamHeader? _findHeader(List<List<String?>> rows) {
  final int limit = rows.length < 20 ? rows.length : 20;
  for (int row = 0; row < limit; row++) {
    final Map<String, int> columns = {};
    for (int column = 0; column < rows[row].length; column++) {
      final String heading = _cellAt(rows, row, column).toLowerCase();
      if (heading.contains('date')) {
        columns['date'] = column;
      }
      if (heading.contains('course')) {
        columns['course'] = column;
      }
      if (RegExp(r'instructor|teacher').hasMatch(heading)) {
        columns['teacher'] = column;
      }
      if (heading.contains('batch')) {
        columns['batch'] = column;
      }
      if (RegExp(r'room|venue').hasMatch(heading)) {
        columns['room'] = column;
      }
    }
    if (columns.containsKey('course') && columns.containsKey('batch')) {
      return _ExamHeader(row: row, columns: columns);
    }
  }
  return null;
}

/// Parses a `dd/mm/yyyy` date and rejects impossible calendar values.
/// For example, `26/10/2026 - Monday` becomes 26 October 2026.
DateTime? _parseDate(String value) {
  final RegExpMatch? match = _examDatePattern.firstMatch(value);
  if (match == null) {
    return null;
  }
  final int day = int.parse(match.group(1)!);
  final int month = int.parse(match.group(2)!);
  final int year = int.parse(match.group(3)!);
  final DateTime date = DateTime(year, month, day);
  if (date.year != year || date.month != month || date.day != day) {
    return null;
  }
  return date;
}

/// Formats a parsed date for storage, e.g. 26 October 2026 becomes 2026-10-26.
String _formatDate(DateTime value) {
  final String month = value.month.toString().padLeft(2, '0');
  final String day = value.day.toString().padLeft(2, '0');
  return '${value.year}-$month-$day';
}

/// Returns a trimmed cell value, or an empty string when the column is missing.
String _cellAt(List<List<String?>> rows, int row, int column) {
  if (column < 0 || column >= rows[row].length) {
    return '';
  }
  return (rows[row][column] ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Reads an optional column, returning null when the row has no non-empty value.
String? _optionalCellAt(List<List<String?>> rows, int row, int? column) {
  if (column == null) {
    return null;
  }
  final String value = _cellAt(rows, row, column);
  return value.isEmpty ? null : value;
}

/// Collapses spaces and line breaks in every cell, e.g. `CS\n411` to `CS 411`.
List<List<String?>> _normalizeRows(List<List<String?>> rows) {
  return [
    for (final List<String?> row in rows)
      [
        for (final String? value in row)
          value?.replaceAll(RegExp(r'\s+'), ' ').trim(),
      ],
  ];
}

class _ExamHeader {
  final int row;
  final Map<String, int> columns;

  const _ExamHeader({required this.row, required this.columns});
}
