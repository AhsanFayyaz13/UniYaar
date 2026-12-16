// Tests workbook and CSV reading before the import UI uses these services.

import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/timetable_parser.dart';
import 'package:uniyaar/services/timetable_import_service.dart';

void main() {
  const TimetableImportService service = TimetableImportService();

  test('Reads every timetable sheet and ranks the university grid first', () {
    final List<ParsedTimetableSheet> sheets = service.parseTimetableFile(
      fileName: 'iiui_fcit_timetable_fall2026_v2.1.xlsx',
      bytes: File('test/fixtures/iiui_fcit_timetable_fall2026_v2.1.xlsx')
          .readAsBytesSync(),
    );

    expect(sheets, isNotEmpty);
    expect(sheets.first.result.layout, TimetableLayout.grid);
    expect(sheets.first.result.sessions, hasLength(215));
    expect(
      sheets.any(
        (ParsedTimetableSheet sheet) => sheet.result.sessions.any(
          (TimetableSession session) => session.code == 'CS711',
        ),
      ),
      isTrue,
    );
  });

  test('Reads the real exam workbook and retains every parsed exam', () {
    final List<ParsedExamSheet> sheets = service.parseExamFile(
      fileName: 'iiui_fcit_midterm_datesheet_fall2026_v1.5.xlsx',
      bytes: File(
        'test/fixtures/iiui_fcit_midterm_datesheet_fall2026_v1.5.xlsx',
      ).readAsBytesSync(),
    );

    expect(sheets, isNotEmpty);
    expect(sheets.first.result.kind, 'mid');
    expect(sheets.first.result.exams, hasLength(59));
  });

  test('Reads quoted CSV cells without splitting embedded commas', () {
    const String csv =
        'Day,Batch,"8:30 am - 9:25 am","9:25 am - 10:20 am","10:20 am - 11:15 am"\n'
        'Monday,BSCS F23 A,"CS363 PDC, (T)","CS411 Compiler (T)","CS451 Networks (T)"';
    final List<ParsedTimetableSheet> sheets = service.parseTimetableFile(
      fileName: 'test.csv',
      bytes: utf8.encode(csv),
    );

    expect(sheets.single.result.layout, TimetableLayout.grid);
    expect(sheets.single.result.sessions, hasLength(3));
    expect(sheets.single.result.sessions.first.name, 'PDC');
  });

  test('Reads bus lists from CSV with the shared file reader', () {
    const String csv =
        'Route,Direction,Stop,Time,Days\n'
        'Campus line,To Campus,Saddar,07:10,Mon-Fri\n'
        'Campus line,From Campus,Saddar,19:30,Mon-Fri';
    final List<ParsedBusSheet> sheets = service.parseBusFile(
      fileName: 'buses.csv',
      bytes: utf8.encode(csv),
    );

    expect(sheets.single.result.departures, hasLength(2));
    expect(sheets.single.result.departures.first.time, '07:10');
  });
}
