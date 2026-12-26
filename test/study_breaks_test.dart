// Checks personal gaps and room availability against the full IIUI grid.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:uniyaar/logic/study_breaks.dart';
import 'package:uniyaar/services/timetable_import_service.dart';
import 'package:uniyaar/models/task.dart';

void main() {
  DateTime at(int h, [int m = 0]) => DateTime(2026, 9, 15, h, m);
  test('Overlaps, touching periods and exams leave only real gaps', () {
    final gaps = freePeriods(
      [
        Period(at(9), at(10)),
        Period(at(10), at(11)),
        Period(at(9, 30), at(10, 20)),
        Period(at(15), at(16)),
      ],
      [
        Task(
          kind: 'mid',
          title: 'PDC',
          dueAt: at(12).toIso8601String(),
          endAt: at(13).toIso8601String(),
        ),
      ],
    );
    expect(gaps.map((g) => g.minutes), [60, 120]);
    expect(gaps.first.start, at(11));
    expect(freePeriods([Period(at(9), at(10))], []), isEmpty);
  });
  test('F23 C Tuesday gap is 150 minutes and all batches block bookings', () {
    final file = File('test/fixtures/iiui_fcit_timetable_fall2026_v2.1.xlsx');
    final sheet = TimetableImportService()
        .parseTimetableFile(
          fileName: 'fall.xlsx',
          bytes: file.readAsBytesSync(),
        )
        .first;
    final slots = sheet.result.sessions.where(
      (s) => s.batch == 'BSCS F23 C' && s.day == 2,
    );
    final gaps = freePeriods([
      for (final s in slots)
        Period(clockOn(at(0), s.start), clockOn(at(0), s.end)),
    ], []);
    expect(gaps.single.minutes, 150);
    final rooms = RoomGrid.decode(
      RoomGrid.fromSheet(sheet.result, sheet.name, at(0)).encode(),
    );
    expect(rooms.batches, 18);
    expect(rooms.busy('R026', Period(at(13), at(14))), isTrue);
    expect(
      rooms.busy(
        'Lab 3',
        Period(DateTime(2026, 9, 16, 13, 30), DateTime(2026, 9, 16, 14)),
      ),
      isTrue,
    );
    expect(
      rooms.busy(
        'R134',
        Period(DateTime(2026, 9, 16, 18), DateTime(2026, 9, 16, 19)),
      ),
      isTrue,
    );
  });
}
