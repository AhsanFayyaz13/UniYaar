// Pure bus departure selection rules from SPEC §6.11.

import '../models/bus_departure.dart';
import 'timetable.dart';

class BusSelection {
  final BusDeparture departure;
  final bool mayBeLate;

  const BusSelection({required this.departure, required this.mayBeLate});
}

/// Finds the next matching departure today, e.g. 10:20 selects 12:30.
BusDeparture? nextDeparture(
  List<BusDeparture> departures,
  String myStop,
  String direction,
  DateTime now,
) {
  final List<BusDeparture> matching = _matchingDepartures(
    departures,
    myStop,
    direction,
    now.weekday,
  );
  final int nowMinutes = now.hour * 60 + now.minute;
  for (final BusDeparture departure in matching) {
    if (timeToMinutes(departure.time) >= nowMinutes) {
      return departure;
    }
  }
  return null;
}

/// Selects the latest bus arriving ten minutes before class when possible.
/// For example, 12:30 + 45 min + 10 min reaches a 13:45 first class in time.
BusSelection? busToCampus(
  List<BusDeparture> departures,
  String myStop,
  int travelMinutes,
  String firstClassStart,
  int weekday,
) {
  _validateWeekday(weekday);
  if (travelMinutes < 0) {
    throw ArgumentError.value(
      travelMinutes,
      'travelMinutes',
      'Must not be negative.',
    );
  }
  final int classStart = timeToMinutes(firstClassStart);
  final List<BusDeparture> matching = _matchingDepartures(
    departures,
    myStop,
    'to_campus',
    weekday,
  );
  if (matching.isEmpty) {
    return null;
  }

  BusDeparture? latestOnTime;
  for (final BusDeparture departure in matching) {
    if (timeToMinutes(departure.time) + travelMinutes + 10 <= classStart) {
      latestOnTime = departure;
    }
  }
  if (latestOnTime != null) {
    return BusSelection(departure: latestOnTime, mayBeLate: false);
  }
  return BusSelection(departure: matching.first, mayBeLate: true);
}

/// Finds the first homebound bus at least five minutes after class ends.
/// For example, a 19:15 class end can select a 19:30 departure.
BusDeparture? firstBusAfter(
  String lastClassEnd,
  List<BusDeparture> departures,
  String myStop,
  int weekday,
) {
  _validateWeekday(weekday);
  final int earliestDeparture = timeToMinutes(lastClassEnd) + 5;
  if (earliestDeparture >= 24 * 60) {
    return null;
  }
  final List<BusDeparture> matching = _matchingDepartures(
    departures,
    myStop,
    'from_campus',
    weekday,
  );
  for (final BusDeparture departure in matching) {
    if (timeToMinutes(departure.time) >= earliestDeparture) {
      return departure;
    }
  }
  return null;
}

/// Filters by direction, stop and service day, then sorts earliest first.
List<BusDeparture> _matchingDepartures(
  List<BusDeparture> departures,
  String myStop,
  String direction,
  int weekday,
) {
  _validateWeekday(weekday);
  final String normalizedStop = myStop.trim().toLowerCase();
  final List<BusDeparture> matching = departures
      .where(
        (BusDeparture departure) =>
            departure.direction == direction &&
            departure.stop.trim().toLowerCase() == normalizedStop &&
            departure.weekdayList.contains(weekday),
      )
      .toList();
  matching.sort(
    (BusDeparture first, BusDeparture second) =>
        timeToMinutes(first.time).compareTo(timeToMinutes(second.time)),
  );
  return matching;
}

/// Rejects invalid calendar weekday values, e.g. weekday 8.
void _validateWeekday(int weekday) {
  if (weekday < DateTime.monday || weekday > DateTime.sunday) {
    throw ArgumentError.value(weekday, 'weekday', 'Must be from 1 to 7.');
  }
}
