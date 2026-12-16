// Tests bus-list grouping and mapping to existing route settings.

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/bus_import_mapper.dart';
import 'package:uniyaar/logic/bus_import_parser.dart';
import 'package:uniyaar/models/bus_route.dart';
import 'package:uniyaar/models/bus_route_schedule.dart';

void main() {
  final List<ParsedBusDeparture> departures = [
    _departure(route: 'Campus Line', time: '07:10', direction: 'to_campus'),
    _departure(route: ' campus line ', time: '19:30', direction: 'from_campus'),
  ];

  test('Groups route labels without case or surrounding-space differences', () {
    final Map<String, List<ParsedBusDeparture>> groups =
        groupBusDeparturesByRoute(departures);

    expect(groups, hasLength(1));
    expect(groups['campus line'], hasLength(2));
  });

  test('Preserves existing route preferences and maps all departures', () {
    final BusRouteSchedule result = mapImportedBusRoute(
      departures: departures,
      myStop: 'Saddar',
      travelMinutes: 45,
      reminderMinutes: 20,
      existing: const BusRoute(
        id: 9,
        name: 'Campus Line',
        myStop: 'Saddar',
        travelMinutes: 40,
        reminderMinutes: 10,
        enabled: false,
      ),
    );

    expect(result.route.id, 9);
    expect(result.route.myStop, 'Saddar');
    expect(result.route.travelMinutes, 45);
    expect(result.route.reminderMinutes, 20);
    expect(result.route.enabled, isFalse);
    expect(result.departures, hasLength(2));
    expect(result.departures.first.direction, 'to_campus');
    expect(result.departures.last.direction, 'from_campus');
    expect(result.departures.first.weekdays, '1,2,3,4,5');
  });
}

ParsedBusDeparture _departure({
  required String route,
  required String time,
  required String direction,
}) {
  return ParsedBusDeparture(
    route: route,
    direction: direction,
    stop: 'Saddar',
    time: time,
    weekdays: const [1, 2, 3, 4, 5],
    row: 2,
  );
}
