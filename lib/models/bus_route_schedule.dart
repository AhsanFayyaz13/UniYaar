// Groups one bus route with the departure rows saved for it.

import 'bus_departure.dart';
import 'bus_route.dart';

class BusRouteSchedule {
  final BusRoute route;
  final List<BusDeparture> departures;

  const BusRouteSchedule({required this.route, required this.departures});
}
