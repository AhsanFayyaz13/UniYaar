// Tests suggested course data derived from parsed weekly sessions.

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/timetable_import_mapper.dart';
import 'package:uniyaar/logic/timetable_parser.dart';
import 'package:uniyaar/utils/constants.dart';

void main() {
  test('Groups slots and applies IIUI importer course suggestions', () {
    final List<CourseImportSuggestion> suggestions = suggestImportedCourses([
      _session(
        code: 'CS363',
        name: 'PDC',
        type: 'lecture',
        cells: ['I21', 'J21'],
        teacher: 'Dr. Adeel',
        room: 'Lab 5',
      ),
      _session(
        code: 'CS363',
        name: 'Parallel and Distributed Computing',
        type: 'lecture',
        cells: ['F42'],
        teacher: 'Dr. Tariq',
        room: 'R026',
      ),
      _session(
        code: 'CS363',
        name: 'PDC',
        type: 'lab',
        cells: ['K42', 'L42', 'M42'],
        teacher: 'Dr. Adeel',
        room: 'Lab 5',
      ),
      _session(
        code: 'IT332',
        name: 'Mobile Application Development',
        type: 'lecture',
        cells: ['I23', 'J23', 'K23'],
      ),
    ]);

    expect(suggestions, hasLength(2));
    final CourseImportSuggestion pdc = suggestions.first;
    expect(pdc.code, 'CS363');
    expect(pdc.name, 'Parallel and Distributed Computing');
    expect(pdc.shortName, 'PDC');
    expect(pdc.creditHours, 4);
    expect(pdc.instructor, 'Dr. Adeel');
    expect(pdc.room, 'Lab 5');
    expect(pdc.color, coursePalette.first);

    final CourseImportSuggestion mobile = suggestions.last;
    expect(mobile.shortName, 'MAD');
    expect(mobile.creditHours, 3);
    expect(mobile.color, coursePalette[1]);
  });
}

TimetableSession _session({
  required String code,
  required String name,
  required String type,
  required List<String> cells,
  String? teacher,
  String? room,
}) {
  return TimetableSession(
    batch: 'BSCS F23 C',
    day: DateTime.monday,
    start: '09:00',
    end: '10:00',
    code: code,
    name: name,
    type: type,
    room: room,
    teacher: teacher,
    cells: cells,
    text: name,
  );
}
