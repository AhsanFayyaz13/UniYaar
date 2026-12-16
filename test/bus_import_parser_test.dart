// Tests bus list parsing for the Route · Direction · Stop · Time · Days format.

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/bus_import_parser.dart';

void main() {
  test('Parses route rows and expands weekday ranges', () {
    final BusImportResult result = parseBusSheet([
      ['Route', 'Direction', 'Stop', 'Time', 'Days'],
      ['Campus line', 'To Campus', 'Saddar', '07:10', 'Mon-Fri'],
      ['Campus line', 'From Campus', 'Saddar', '19:30', '1,2,3,4,5'],
    ]);

    expect(result.departures, hasLength(2));
    expect(result.departures.first.direction, 'to_campus');
    expect(result.departures.first.weekdays, [1, 2, 3, 4, 5]);
    expect(result.departures.last.direction, 'from_campus');
    expect(result.problems, isEmpty);
  });

  test('Reports invalid rows without discarding valid departures', () {
    final BusImportResult result = parseBusSheet([
      ['Route', 'Direction', 'Stop', 'Time', 'Days'],
      ['Campus line', 'To Campus', 'Saddar', '07:10', 'Weekdays'],
      ['Campus line', 'Campus', 'Saddar', '7:10', 'Mon-Fri'],
    ]);

    expect(result.departures, hasLength(1));
    expect(result.problems, hasLength(1));
    expect(result.problems.single.row, 3);
  });

  test('Requires all five list-layout columns', () {
    expect(
      () => parseBusSheet([
        ['Route', 'Stop', 'Time'],
        ['Campus line', 'Saddar', '07:10'],
      ]),
      throwsFormatException,
    );
  });
}
