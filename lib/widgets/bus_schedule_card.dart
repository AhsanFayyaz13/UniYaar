// Shows class-day bus choices on the Bus and Today screens (SPEC §11).

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/bus_schedule.dart';
import '../logic/timetable.dart';
import '../models/bus_route.dart';

class BusScheduleCard extends StatelessWidget {
  final List<BusDayPlan> week;
  final bool todayOnly;

  /// Space around the card. The Bus screen uses the default; Today passes
  /// its own so the card lines up with the other cards there.
  final EdgeInsetsGeometry margin;

  const BusScheduleCard({
    super.key,
    required this.week,
    this.todayOnly = false,
    this.margin = const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
  });

  @override
  Widget build(BuildContext context) {
    final DateTime today = DateTime.now();
    final List<BusDayPlan> days = todayOnly
        ? week
              .where(
                (BusDayPlan day) =>
                    day.date.year == today.year &&
                    day.date.month == today.month &&
                    day.date.day == today.day,
              )
              .toList()
        : week;

    return Card(
      margin: margin,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              todayOnly ? 'Bus for today' : 'This week',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (days.isEmpty)
              Text(
                todayOnly
                    ? 'No bus trips scheduled for today.'
                    : 'No bus trips scheduled for class days.',
              )
            else
              for (final BusDayPlan day in days) ...[
                for (final BusRoute route in _routesFor(day))
                  todayOnly
                      ? _buildTodayRouteRow(day, route, today)
                      : _buildRouteRow(day, route),
              ],
          ],
        ),
      ),
    );
  }

  Widget _buildRouteRow(BusDayPlan day, BusRoute route) {
    final List<BusTripPlan> routeTrips = day.trips
        .where((BusTripPlan trip) => trip.route.id == route.id)
        .toList();
    BusTripPlan? toCampus;
    BusTripPlan? fromCampus;
    for (final BusTripPlan trip in routeTrips) {
      if (trip.toCampus) {
        toCampus = trip;
      } else {
        fromCampus = trip;
      }
    }
    final String toTime = toCampus?.departure.time ?? 'No bus';
    final String fromTime = fromCampus?.departure.time ?? 'No bus';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${DateFormat('EEE').format(day.date)} · ${route.name}: '
            'to campus $toTime · home $fromTime',
          ),
          if (toCampus?.mayBeLate == true) const Text('You may be late'),
        ],
      ),
    );
  }

  Widget _buildTodayRouteRow(BusDayPlan day, BusRoute route, DateTime now) {
    final List<BusTripPlan> routeTrips = day.trips
        .where((BusTripPlan trip) => trip.route.id == route.id)
        .toList();
    BusTripPlan? toCampus;
    BusTripPlan? fromCampus;
    for (final BusTripPlan trip in routeTrips) {
      if (trip.toCampus) {
        toCampus = trip;
      } else {
        fromCampus = trip;
      }
    }

    final int nowMinutes = now.hour * 60 + now.minute;
    final int firstClassMinutes = timeToMinutes(day.firstClassStart);
    final int lastClassMinutes = timeToMinutes(day.lastClassEnd);
    String message;
    if (nowMinutes < firstClassMinutes) {
      message = toCampus == null
          ? 'No bus to campus is listed for today.'
          : 'Bus to campus: ${toCampus.departure.time} '
                'from ${toCampus.departure.stop}';
    } else if (nowMinutes >= lastClassMinutes) {
      message = fromCampus == null
          ? 'No bus home is listed after the last class.'
          : 'Last class ends ${day.lastClassEnd}, next bus from campus '
                '${fromCampus.departure.time}';
    } else {
      message = fromCampus == null
          ? 'No bus home is listed after the last class.'
          : 'Bus home after last class: ${fromCampus.departure.time}';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${route.name} · $message'),
          if (nowMinutes < firstClassMinutes && toCampus?.mayBeLate == true)
            const Text('You may be late'),
        ],
      ),
    );
  }

  List<BusRoute> _routesFor(BusDayPlan day) {
    final List<BusRoute> routes = [];
    final Set<int?> seenIds = {};
    for (final BusTripPlan trip in day.trips) {
      if (seenIds.add(trip.route.id)) {
        routes.add(trip.route);
      }
    }
    return routes;
  }
}
