// Tests classes from other sections (Import screen): saving them as a
// setting, matching sessions and exams, and the BS MISC row in the real
// IIUI timetable and date sheet (test/fixtures).

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/exam_sheet_parser.dart';
import 'package:uniyaar/logic/import_extras.dart';
import 'package:uniyaar/logic/timetable_parser.dart';
import 'package:uniyaar/services/timetable_import_service.dart';

void main() {
  group('encode and decode', () {
    test('saves one sorted line per class, without duplicates', () {
      final String saved = encodeExtraClasses(const [
        ExtraClass(batch: 'MISC', code: 'HUM110'),
        ExtraClass(batch: 'BS MISC', code: 'CS324'),
        ExtraClass(batch: 'MISC', code: 'HUM110'),
      ]);
      expect(saved, 'BS MISC|CS324\nMISC|HUM110');
      expect(decodeExtraClasses(saved), const [
        ExtraClass(batch: 'BS MISC', code: 'CS324'),
        ExtraClass(batch: 'MISC', code: 'HUM110'),
      ]);
    });

    test('a missing or damaged setting gives fewer extras, not a crash', () {
      expect(decodeExtraClasses(null), isEmpty);
      expect(decodeExtraClasses(''), isEmpty);
      expect(decodeExtraClasses('nonsense\nMISC|HUM110\n|X'), const [
        ExtraClass(batch: 'MISC', code: 'HUM110'),
      ]);
    });
  });

  group('matching', () {
    const ExtraClass coal = ExtraClass(batch: 'BS MISC', code: 'CS324');

    test('needs the same section and the same code', () {
      expect(matchesExtraClass('BS MISC', 'cs-324', coal), isTrue);
      expect(matchesExtraClass('BS MISC', 'SE346', coal), isFalse);
      expect(matchesExtraClass('BSCS F23 C', 'CS324', coal), isFalse);
      expect(matchesExtraClass('BS MISC', null, coal), isFalse);
    });

    test('the date sheet writes the misc row as "Miss."', () {
      expect(matchesExtraClass('Miss.', 'CS324', coal), isTrue);
    });

    test('a section-less exam batch covers every section', () {
      const ExtraClass sectionA = ExtraClass(
        batch: 'BSIT F24 A',
        code: 'IT201',
      );
      expect(matchesExtraClass('BSIT F24', 'IT201', sectionA), isTrue);
      expect(matchesExtraClass('BSCS F24', 'IT201', sectionA), isFalse);
    });
  });

  group('real IIUI files', () {
    const TimetableImportService service = TimetableImportService();

    test('choosing BS MISC finds its classes', () {
      final List<int> bytes = File(
        'test/fixtures/iiui_fcit_timetable_fall2026_v2.1.xlsx',
      ).readAsBytesSync();
      final TimetableParseResult result = service
          .parseTimetableFile(fileName: 'timetable.xlsx', bytes: bytes)
          .first
          .result;

      expect(result.batches, contains('BS MISC'));
      final List<TimetableSession> misc = result.sessions
          .where((TimetableSession s) => batchMatches(s.batch, 'BS MISC'))
          .toList();
      expect(misc, isNotEmpty);
      expect(
        misc.map((TimetableSession s) => normalizeCourseCode(s.code)).toSet(),
        {'SE346', 'CS324'},
      );
      // The misc row must not leak into a normal section, or the other way.
      expect(
        result.sessions.where(
          (TimetableSession s) =>
              batchMatches(s.batch, 'BS MISC') &&
              batchMatches(s.batch, 'BSCS F23 C'),
        ),
        isEmpty,
      );
    });

    test('an extra misc class finds its exam in the date sheet', () {
      final List<int> bytes = File(
        'test/fixtures/iiui_fcit_midterm_datesheet_fall2026_v1.5.xlsx',
      ).readAsBytesSync();
      final List<ParsedExam> exams = service
          .parseExamFile(fileName: 'datesheet.xlsx', bytes: bytes)
          .first
          .result
          .exams;
      final List<ParsedExam> miscExams = exams
          .where((ParsedExam e) => batchMatches(e.batches, 'BS MISC'))
          .toList();

      expect(miscExams, isNotEmpty);
      for (final ParsedExam exam in miscExams) {
        expect(exam.batches, startsWith('Miss'));
      }
    });
  });
}
