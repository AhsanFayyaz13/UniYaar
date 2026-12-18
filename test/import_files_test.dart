// Runs the real IIUI files through the import service (SPEC §6.8, §6.12):
// as .xlsx, and saved as CSV, so every line is read in both formats.

import 'dart:convert';
import 'dart:io';

import 'package:excel_community/excel_community.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/exam_sheet_parser.dart';
import 'package:uniyaar/logic/timetable_parser.dart';
import 'package:uniyaar/services/timetable_import_service.dart';

const String timetableFile = 'iiui_fcit_timetable_fall2026_v2.1.xlsx';
const String dateSheetFile = 'iiui_fcit_midterm_datesheet_fall2026_v1.5.xlsx';
const TimetableImportService service = TimetableImportService();

List<int> fixtureBytes(String name) =>
    File('test/fixtures/$name').readAsBytesSync();

/// Writes rows as CSV text the way Excel does (quotes only when needed).
String toCsv(List<List<String?>> rows) {
  final List<String> lines = [];
  for (final List<String?> row in rows) {
    final List<String> cells = [];
    for (final String? cell in row) {
      final String value = cell ?? '';
      if (value.contains(',') ||
          value.contains('"') ||
          value.contains('\n') ||
          value.contains('\r')) {
        cells.add('"${value.replaceAll('"', '""')}"');
      } else {
        cells.add(value);
      }
    }
    lines.add(cells.join(','));
  }
  return '${lines.join('\r\n')}\r\n';
}

/// The first sheet as Excel's own "Save as CSV" writes it: a merged cell's
/// text stays only in its top-left cell.
List<List<String?>> excelCsvExport(String name) {
  final Excel workbook = Excel.decodeBytes(fixtureBytes(name));
  final Sheet sheet = workbook.tables.values.first;
  return [
    for (final List<Data?> row in sheet.rows)
      [
        for (final Data? cell in row)
          cell?.value?.write(cell.cellStyle?.numberFormat).trim(),
      ],
  ];
}

String sessionKey(TimetableSession session) =>
    '${session.batch}|${session.day}|${session.start}|${session.end}|'
    '${session.code}|${session.room}';

String examKey(ParsedExam exam) =>
    '${exam.date}|${exam.start}|${exam.end}|${exam.code}|${exam.name}|'
    '${exam.batches}';

void main() {
  late ParsedTimetableSheet xlsxTimetable;
  late ParsedExamSheet xlsxExams;

  setUpAll(() {
    xlsxTimetable = service
        .parseTimetableFile(
          fileName: timetableFile,
          bytes: fixtureBytes(timetableFile),
        )
        .first;
    xlsxExams = service
        .parseExamFile(
          fileName: dateSheetFile,
          bytes: fixtureBytes(dateSheetFile),
        )
        .first;
  });

  test('The .xlsx timetable reads all 215 classes', () {
    expect(xlsxTimetable.result.sessions, hasLength(215));
    // The only unreadable cell is a stray "1", and it knows its batch row,
    // so only that batch's students see it.
    expect(xlsxTimetable.result.problems, hasLength(1));
    expect(xlsxTimetable.result.problems.single.cell, 'I77');
    expect(xlsxTimetable.result.problems.single.batch, isNotNull);
  });

  test('The .xlsx date sheet reads all 59 exams with no problems', () {
    expect(xlsxExams.result.exams, hasLength(59));
    expect(xlsxExams.result.problems, isEmpty);
  });

  test('The timetable saved as CSV gives exactly the same classes', () {
    final List<int> csv = utf8.encode(toCsv(xlsxTimetable.rows));
    final ParsedTimetableSheet sheet = service
        .parseTimetableFile(fileName: 'timetable.csv', bytes: csv)
        .first;

    expect(
      sheet.result.sessions.map(sessionKey).toList(),
      xlsxTimetable.result.sessions.map(sessionKey).toList(),
    );
    // Same cell address as in Excel, because blank lines are kept.
    expect(sheet.result.problems.map((TimetableParseProblem p) => p.cell), [
      'I77',
    ]);
  });

  test("Excel's own CSV export only loses what merged cells held", () {
    final List<int> csv = utf8.encode(toCsv(excelCsvExport(timetableFile)));
    final TimetableParseResult csvResult = service
        .parseTimetableFile(fileName: 'timetable.csv', bytes: csv)
        .first
        .result;

    // Match classes by batch, day, start and course code.
    String key(TimetableSession session) =>
        '${session.batch}|${session.day}|${session.start}|${session.code}';
    final Map<String, TimetableSession> fromCsv = {
      for (final TimetableSession session in csvResult.sessions)
        key(session): session,
    };

    int missing = 0;
    int shorter = 0;
    for (final TimetableSession session in xlsxTimetable.result.sessions) {
      final TimetableSession? csvSession = fromCsv[key(session)];
      if (csvSession == null) {
        // M102 is one cell merged down across three section rows. CSV keeps
        // it only in the first row.
        expect(session.code, 'M102');
        missing++;
        continue;
      }
      // Everything read from the cell itself is the same.
      expect(csvSession.room, session.room);
      expect(csvSession.teacher, session.teacher);
      expect(csvSession.type, session.type);
      if (csvSession.end != session.end) {
        // A two-hour class is merged across two time columns; CSV keeps it
        // only in the first column, so it ends one slot early.
        expect(csvSession.end.compareTo(session.end), lessThan(0));
        shorter++;
      }
    }
    expect(missing, 6);
    expect(shorter, 31);
    expect(csvResult.sessions, hasLength(209));
    expect(csvResult.problems.map((TimetableParseProblem p) => p.cell), [
      'I77',
    ]);
  });

  test('The date sheet saved as CSV gives exactly the same exams', () {
    final List<int> csv = utf8.encode(toCsv(excelCsvExport(dateSheetFile)));
    final ParsedExamSheet sheet = service
        .parseExamFile(fileName: 'datesheet.csv', bytes: csv)
        .first;

    expect(
      sheet.result.exams.map(examKey).toList(),
      xlsxExams.result.exams.map(examKey).toList(),
    );
    expect(sheet.result.problems, isEmpty);
  });

  test('A Windows-encoded CSV date sheet is read', () {
    final String text = toCsv(excelCsvExport(dateSheetFile));
    // Excel on Windows saves CSV as Windows-1252, not UTF-8.
    final List<int> bytes = latin1.encode(
      text.replaceAll(RegExp(r'[^\x00-\xFF]'), '-'),
    );
    final ParsedExamSheet sheet = service
        .parseExamFile(fileName: 'datesheet.csv', bytes: bytes)
        .first;
    expect(sheet.result.exams, hasLength(59));
  });

  test('Old .xls files get a clear message', () {
    final List<int> oldExcel = [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1];
    expect(
      () => service.parseTimetableFile(fileName: 'tt.xls', bytes: oldExcel),
      throwsA(
        isA<FormatException>().having(
          (FormatException error) => error.message,
          'message',
          contains('save it as .xlsx'),
        ),
      ),
    );
  });

  test('A damaged .xlsx gets a clear message instead of a crash', () {
    expect(
      () => service.parseExamFile(fileName: 'broken.xlsx', bytes: [1, 2, 3]),
      throwsFormatException,
    );
  });

  test('Picking the date sheet as a timetable explains the mix-up', () {
    expect(
      () => service.parseTimetableFile(
        fileName: dateSheetFile,
        bytes: fixtureBytes(dateSheetFile),
      ),
      throwsA(
        isA<FormatException>().having(
          (FormatException error) => error.message,
          'message',
          contains('Exam date sheet'),
        ),
      ),
    );
  });
}
