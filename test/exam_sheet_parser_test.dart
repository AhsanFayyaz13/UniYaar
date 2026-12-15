// Tests exam date-sheet parsing against the real IIUI fixture and SPEC cases.

import 'dart:convert';
import 'dart:io';

import 'package:excel_community/excel_community.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/exam_sheet_parser.dart';
import 'package:uniyaar/logic/timetable_parser.dart';

import 'helpers/excel_fixture_reader.dart';

void main() {
  late Excel workbook;
  late Map<String, dynamic> expected;

  setUpAll(() {
    workbook = loadExcelFixture(
      'iiui_fcit_midterm_datesheet_fall2026_v1.5.xlsx',
    );
    expected = jsonDecode(
      File('test/fixtures/expected_iiui_fcit_fall2026.json').readAsStringSync(),
    ) as Map<String, dynamic>;
  });

  test('Parses the real date sheet and matches BSCS F23 exams', () {
    final Sheet sheet = workbook.tables.values.first;
    final ExamSheetParseResult result = parseExamSheet(
      excelSheetToGrid(workbook, sheet),
    );

    expect(result.kind, expected['exams_kind']);
    expect(result.exams, hasLength(expected['exam_rows_total']));
    expect(result.problems, isEmpty);
    expect(result.exams.every((ParsedExam exam) => exam.room == null), isTrue);
    expect(
      result.exams
          .where((ParsedExam exam) => batchMatches(exam.batches, 'BSCS F23'))
          .map(_examForExpected)
          .toList(),
      expected['exams_for_BSCS_F23'],
    );
    expect(
      result.exams
          .where((ParsedExam exam) => exam.code == null)
          .map(
            (ParsedExam exam) => {
              'row': exam.row,
              'name': exam.name,
              'batches': exam.batches,
            },
          )
          .toList(),
      expected['exams_without_code'],
    );
  });

  test('Infers a final exam and afternoon times from a compact sheet', () {
    final ExamSheetParseResult result = parseExamSheet([
      ['Final Examination Schedule'],
      ['Date', 'Course', 'Instructor', 'Batch'],
      ['26/10/2026 - Monday', '', '', ''],
      ['2:30 -4:00', 'CS 411 L Compiler Construction', 'Dr. Ada', 'BSCS F23'],
    ]);

    expect(result.kind, 'final');
    expect(result.exams, hasLength(1));
    expect(result.exams.single.date, '2026-10-26');
    expect(result.exams.single.start, '14:30');
    expect(result.exams.single.end, '16:00');
    expect(result.exams.single.code, 'CS411');
    expect(result.exams.single.name, 'Compiler Construction');
    expect(result.exams.single.lab, isTrue);
    expect(result.exams.single.teachers, 'Dr. Ada');
    expect(result.exams.single.room, isNull);
  });
}

Map<String, Object?> _examForExpected(ParsedExam exam) {
  return {
    'date': exam.date,
    'start': exam.start,
    'end': exam.end,
    'code': exam.code,
    'name': exam.name,
    'lab': exam.lab,
    'batches': exam.batches,
    'row': exam.row,
  };
}
