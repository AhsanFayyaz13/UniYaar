// Tests the CSV reader used by all imports (lib/logic/csv_reader.dart).

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/csv_reader.dart';

void main() {
  test('Reads quoted cells with commas, quotes and line breaks', () {
    // Line breaks inside a cell become one space, like Excel cells.
    final List<List<String?>> rows = parseCsv(
      'Day,Course\r\nMon,"PDC, Lab 6 ""R134"""\r\nTue,"Line one\nline two"',
    );
    expect(rows, [
      ['Day', 'Course'],
      ['Mon', 'PDC, Lab 6 "R134"'],
      ['Tue', 'Line one line two'],
    ]);
  });

  test('Keeps blank lines so row numbers match the spreadsheet', () {
    final List<List<String?>> rows = parseCsv('A,B\n\n,\nC,D\n\n\n');
    expect(rows, [
      ['A', 'B'],
      <String?>[],
      <String?>[],
      ['C', 'D'],
    ]);
  });

  test('Reads the last line without a line break at the end', () {
    expect(parseCsv('A,B\nC,D'), [
      ['A', 'B'],
      ['C', 'D'],
    ]);
  });

  test('Empty cells become null', () {
    expect(parseCsv('A,,C'), [
      ['A', null, 'C'],
    ]);
  });

  test('Detects semicolon and tab separators', () {
    expect(detectCsvSeparator('Day;Time;Course'), ';');
    expect(detectCsvSeparator('Day\tTime\tCourse'), '\t');
    expect(detectCsvSeparator('"a;b",c'), ',');
    expect(parseCsv('Day;Time\nMon;8:30'), [
      ['Day', 'Time'],
      ['Mon', '8:30'],
    ]);
  });

  test('Reads UTF-8 with a byte order mark', () {
    final List<int> bytes = [0xEF, 0xBB, 0xBF, ...utf8.encode('Café,–')];
    expect(decodeCsvBytes(bytes), 'Café,–');
  });

  test('Reads Windows-1252 files saved by Excel', () {
    // "Café – R021" in Windows-1252: é = 0xE9, en dash = 0x96.
    final List<int> bytes = [
      ...latin1.encode('Caf'),
      0xE9,
      0x20,
      0x96,
      ...latin1.encode(' R021'),
    ];
    expect(decodeCsvBytes(bytes), 'Café – R021');
  });

  test('Explains an unclosed quote', () {
    expect(() => parseCsv('A,"B\nC'), throwsFormatException);
  });
}
