// Tests timetable parsing against the real university workbook and SPEC cases.

import 'dart:convert';
import 'dart:io';

import 'package:excel_community/excel_community.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/timetable_parser.dart';

void main() {
  late Excel workbook;
  late Map<String, dynamic> expected;

  setUpAll(() {
    workbook = Excel.decodeBytes(
      File('test/fixtures/iiui_fcit_timetable_fall2026_v2.1.xlsx')
          .readAsBytesSync(),
    );
    expected = jsonDecode(
      File('test/fixtures/expected_iiui_fcit_fall2026.json').readAsStringSync(),
    ) as Map<String, dynamic>;
  });

  test('Parses the real grid workbook and matches the expected batches', () {
    final Sheet sheet = workbook.tables.values.first;
    final TimetableParseResult result = parseTimetableSheet(
      _sheetToGrid(workbook, sheet),
    );

    expect(result.layout, TimetableLayout.grid);
    expect(result.headerRow, expected['header_row']);
    expect(
      result.timeSlots
          .map((TimetableTimeSlot slot) => [slot.start, slot.end])
          .toList(),
      expected['time_slots'],
    );
    expect(result.batches.length, expected['batch_count']);
    expect(result.batches, expected['batches']);
    expect(result.sessions.length, expected['total_class_sessions']);
    expect(
      result.problems
          .map((TimetableParseProblem item) => item.toMap())
          .toList(),
      expected['problems'],
    );

    final Map<String, dynamic> expectedBatches =
        expected['batches_expected'] as Map<String, dynamic>;
    for (final String batch in ['BSCS F23 A', 'BSCS F23 B', 'BSCS F23 C']) {
      final Map<String, dynamic> expectedBatch =
          expectedBatches[batch] as Map<String, dynamic>;
      expect(
        result.sessions
            .where((TimetableSession session) => session.batch == batch)
            .map(_sessionForExpected)
            .toList(),
        expectedBatch['sessions'],
        reason: 'Sessions for $batch should match the reference output.',
      );
      expect(
        result.otherItems
            .where((TimetableOtherItem item) => item.batch == batch)
            .map((TimetableOtherItem item) => item.toMap())
            .toList(),
        expectedBatch['other_items'],
        reason: 'Other items for $batch should match the reference output.',
      );
    }
  });

  test('Parses the Graduate sheet list row for CS 711', () {
    final MapEntry<String, Sheet> graduateSheet = workbook.tables.entries
        .firstWhere(
          (MapEntry<String, Sheet> entry) =>
              entry.key.toLowerCase().contains('graduate'),
        );
    final List<List<String?>> rows = _sheetToGrid(
      workbook,
      graduateSheet.value,
    );
    final TimetableParseResult result = parseTimetableSheet(rows);
    final TimetableParseResult overridden = parseTimetableSheet(
      rows,
      layoutOverride: TimetableLayout.list,
    );
    final TimetableSession session = result.sessions.firstWhere(
      (TimetableSession item) => item.code == 'CS711',
    );

    expect(result.layout, TimetableLayout.list);
    expect(overridden.layout, TimetableLayout.list);
    expect(session.day, DateTime.wednesday);
    expect(session.start, '15:00');
    expect(session.end, '18:00');
  });

  test('Joins a venue continuation row without duplicating its class', () {
    final TimetableParseResult result = parseTimetableSheet([
      ['Course Code', 'Subject', 'Faculty', 'Batch', 'Room', 'Timetable'],
      [
        'CS 711',
        'Advanced Systems',
        'Dr. Ada',
        'PhD CS F23',
        '',
        'Wednesday – 3:00pm ~ 6:00pm',
      ],
      ['', '', '', '', 'Lab 6', ''],
    ]);

    expect(result.layout, TimetableLayout.list);
    expect(result.sessions, hasLength(1));
    expect(result.sessions.single.code, 'CS711');
    expect(result.sessions.single.name, 'Advanced Systems');
    expect(result.sessions.single.room, 'Lab 6');
  });

  test('Does not duplicate a class repeated by vertical merged cells', () {
    final TimetableParseResult result = parseTimetableSheet([
      ['Course Code', 'Subject', 'Faculty', 'Batch', 'Room', 'Timetable'],
      [
        'CS 711',
        'Advanced Systems',
        'Dr. Ada',
        'PhD CS F23',
        'R021',
        'Wednesday – 3:00pm ~ 6:00pm',
      ],
      [
        'CS 711',
        'Advanced Systems',
        'Dr. Ada',
        'PhD CS F23',
        'Lab 6',
        'Wednesday – 3:00pm ~ 6:00pm',
      ],
    ]);

    expect(result.sessions, hasLength(1));
    expect(result.sessions.single.room, 'Lab 6');
  });

  test('Parses university time formats and handles missing meridiem', () {
    expect(parseTimeRange('8:30 am - 09:25 am')?.toMap(), {
      'start': '08:30',
      'end': '09:25',
    });
    expect(parseTimeRange('01:05 pm - 01:45 pm')?.toMap(), {
      'start': '13:05',
      'end': '13:45',
    });
    expect(parseTimeRange('3:00pm ~ 6:00pm')?.toMap(), {
      'start': '15:00',
      'end': '18:00',
    });
    expect(parseTimeRange('8.30–9.50')?.toMap(), {
      'start': '08:30',
      'end': '09:50',
    });
    expect(excelFractionToTime(0.3541666667), '08:30');
    expect(() => excelFractionToTime(1), throwsArgumentError);
  });

  test(
    'Normalizes course codes, rooms, type and teacher from a class cell',
    () {
      final ParsedTimetableCell parsed = parseClassCell(
        'E-Comerece (SE346) (T) Dr. Adeel R21',
      );

      expect(parsed.kind, TimetableCellKind.classSession);
      expect(parsed.code, 'SE346');
      expect(parsed.name, 'E-Comerece');
      expect(parsed.type, 'lecture');
      expect(parsed.room, 'R021');
      expect(parsed.teacher, 'Dr. Adeel');

      expect(parseClassCell('GEC 114-L (P) Lab6/134').code, 'GEC114');
      expect(parseClassCell('GEC 114-L (P) Lab6/134').type, 'lab');
      expect(parseClassCell('GEC 114-L (P) Lab6/134').room, 'Lab 6 (R134)');

      expect(parseClassCell('CS-322 PDC (T)').code, 'CS322');
      expect(parseClassCell('Phy 251 Physics (T)').code, 'PHY251');
      expect(parseClassCell('M102 Mathematics (T)').code, 'M102');
      expect(parseClassCell('CS322 ADBMS Lab').type, 'lab');
      expect(parseClassCell('CS363 PDC (T) Lab3').room, 'Lab 3');
      expect(parseClassCell('CS363 PDC (T) Lab3').type, 'lecture');
      expect(parseClassCell('CS363 PDC Dr. JibranLab 4').teacher, 'Dr. Jibran');
      expect(parseClassCell('CS363 PDC R021 Dr. Awais R027').room, 'R027');
      expect(
        parseClassCell('Faculty Meeting').kind,
        TimetableCellKind.otherItem,
      );
      expect(parseClassCell('1').kind, TimetableCellKind.problem);
    },
  );

  test('Matches shared and section-specific batch labels', () {
    expect(batchMatches('BSCS F23/BSIT F23', 'BSCS F23 A'), isTrue);
    expect(batchMatches('BSCS F26 (A)', 'BSCS F23 A'), isFalse);
    expect(batchMatches('Miss.', 'BSCS F23 A'), isFalse);
    expect(batchMatches('Miss.', 'MISC'), isTrue);
  });
}

Map<String, Object?> _sessionForExpected(TimetableSession session) {
  return {
    'day': session.day,
    'start': session.start,
    'end': session.end,
    'code': session.code,
    'type': session.type,
    'room': session.room,
    'teacher': session.teacher,
    'name': session.name,
    'cells': session.cells,
  };
}

List<List<String?>> _sheetToGrid(Excel workbook, Sheet sheet) {
  final List<List<String?>> grid = [
    for (final List<Data?> row in sheet.rows)
      [for (final Data? cell in row) _cellText(cell)],
  ];

  for (final String mergedRange in workbook.getMergedCells(sheet.sheetName)) {
    final List<String> coordinates = mergedRange.split(':');
    final CellIndex start = CellIndex.indexByString(coordinates.first);
    final CellIndex end = CellIndex.indexByString(coordinates.last);
    final String? topLeftValue = grid[start.rowIndex][start.columnIndex];
    for (int row = start.rowIndex; row <= end.rowIndex; row++) {
      for (
        int column = start.columnIndex;
        column <= end.columnIndex;
        column++
      ) {
        grid[row][column] = topLeftValue;
      }
    }
  }
  return grid;
}

String? _cellText(Data? cell) {
  final CellValue? value = cell?.value;
  if (value == null) {
    return null;
  }
  final String text = value.write(cell?.cellStyle?.numberFormat);
  final String normalized = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return normalized.isEmpty ? null : normalized;
}
