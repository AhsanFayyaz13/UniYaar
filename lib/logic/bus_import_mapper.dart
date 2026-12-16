// Groups reviewed bus-list rows into route and departure model values.

import '../models/bus_departure.dart';
import '../models/bus_route.dart';
import '../models/bus_route_schedule.dart';
import 'bus_import_parser.dart';

/// Normalizes route labels for matching, e.g. ` Campus Line ` becomes `campus line`.
String normalizeBusRouteName(String value) => value.trim().toLowerCase();

/// Groups rows by normalized route name, e.g. `Campus Line` has one group.
Map<String, List<ParsedBusDeparture>> groupBusDeparturesByRoute(
  List<ParsedBusDeparture> departures,
) {
  final Map<String, List<ParsedBusDeparture>> grouped = {};
  for (final ParsedBusDeparture departure in departures) {
    final String key = normalizeBusRouteName(departure.route);
    grouped.putIfAbsent(key, () => []).add(departure);
  }
  return grouped;
}

/// Maps one reviewed route group while preserving its existing user settings.
BusRouteSchedule mapImportedBusRoute({
  required List<ParsedBusDeparture> departures,
  required String myStop,
  required int travelMinutes,
  required int reminderMinutes,
  BusRoute? existing,
}) {
  if (departures.isEmpty) {
    throw ArgumentError('An imported route needs at least one departure.');
  }
  final String routeKey = normalizeBusRouteName(departures.first.route);
  if (departures.any(
    (ParsedBusDeparture item) => normalizeBusRouteName(item.route) != routeKey,
  )) {
    throw ArgumentError('All imported departures must belong to one route.');
  }
  final BusRoute route = BusRoute(
    id: existing?.id,
    name: existing?.name ?? departures.first.route,
    myStop: myStop.trim(),
    travelMinutes: travelMinutes,
    reminderMinutes: reminderMinutes,
    enabled: existing?.enabled ?? true,
  );
  final List<BusDeparture> mapped = [
    for (final ParsedBusDeparture departure in departures)
      BusDeparture(
        routeId: existing?.id ?? 0,
        direction: departure.direction,
        stop: departure.stop,
        time: departure.time,
        weekdays: departure.weekdays.join(','),
      ),
  ];
  return BusRouteSchedule(route: route, departures: mapped);
}
