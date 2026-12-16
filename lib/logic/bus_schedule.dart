// Pure weekly bus selection and reminder planning (SPEC §6.11).

import '../models/bus_departure.dart';
import '../models/bus_route.dart';
import '../models/class_slot.dart';
import '../models/day_off.dart';
import 'bus.dart';
import 'timetable.dart';

class BusTripPlan {
  final BusRoute route;
  final BusDeparture departure;
  final bool toCampus;
  final bool mayBeLate;

  const BusTripPlan({
    required this.route,
    required this.departure,
    required this.toCampus,
    this.mayBeLate = false,
  });
}

class BusDayPlan {
  final DateTime date;
  final int dayOffset;
  final String firstClassStart;
  final String lastClassEnd;
  final List<BusTripPlan> trips;

  const BusDayPlan({
    required this.date,
    required this.dayOffset,
    required this.firstClassStart,
    required this.lastClassEnd,
    required this.trips,
  });
}

class BusReminderPlan {
  final int notificationId;
  final BusTripPlan trip;
  final int dayOffset;
  final DateTime scheduledAt;

  const BusReminderPlan({
    required this.notificationId,
    required this.trip,
    required this.dayOffset,
    required this.scheduledAt,
  });

  /// Formats the reminder body, e.g. a 15-minute notice says "in 15 min".
  String get body {
    final int minutes = trip.route.reminderMinutes;
    final String timing = minutes == 0 ? 'now' : 'in $minutes min';
    return 'Your bus leaves ${trip.departure.stop} $timing';
  }
}

/// Plans buses for the next seven dates, excluding days off, cancelled classes,
/// and event slots. Example: a 13:45 class with a 45-minute trip selects 12:30.
List<BusDayPlan> buildBusWeekPlan({
  required List<BusRoute> routes,
  required Map<int, List<BusDeparture>> departuresByRoute,
  required List<ClassSlot> classSlots,
  required List<DayOff> daysOff,
  required Map<int, Set<String>> cancelledDatesBySlot,
  required DateTime firstDate,
}) {
  final DateTime firstDay = DateTime(
    firstDate.year,
    firstDate.month,
    firstDate.day,
  );
  final Set<String> daysOffDates = daysOff
      .map((DayOff dayOff) => dayOff.date)
      .toSet();
  final List<BusRoute> activeRoutes = routes
      .where((BusRoute route) => route.enabled && route.myStop != null)
      .toList();
  final List<BusDayPlan> result = [];

  for (int dayOffset = 0; dayOffset < 7; dayOffset++) {
    final DateTime date = firstDay.add(Duration(days: dayOffset));
    final String isoDate = localDateToIso(date);
    if (daysOffDates.contains(isoDate)) {
      continue;
    }

    final List<ClassSlot> daySlots = classSlots.where((ClassSlot slot) {
      if (slot.weekday != date.weekday || slot.kind == 'event') {
        return false;
      }
      final int? slotId = slot.id;
      return slotId == null ||
          !(cancelledDatesBySlot[slotId] ?? const <String>{}).contains(isoDate);
    }).toList();
    if (daySlots.isEmpty) {
      continue;
    }

    daySlots.sort(
      (ClassSlot first, ClassSlot second) =>
          timeToMinutes(first.startTime)
              .compareTo(timeToMinutes(second.startTime)),
    );
    final String firstClassStart = daySlots.first.startTime;
    String lastClassEnd = daySlots.first.endTime;
    int lastClassEndMinutes = timeToMinutes(lastClassEnd);
    for (final ClassSlot slot in daySlots.skip(1)) {
      final int endMinutes = timeToMinutes(slot.endTime);
      if (endMinutes > lastClassEndMinutes) {
        lastClassEnd = slot.endTime;
        lastClassEndMinutes = endMinutes;
      }
    }

    final List<BusTripPlan> trips = [];
    for (final BusRoute route in activeRoutes) {
      final int? routeId = route.id;
      if (routeId == null) {
        throw StateError('A saved bus route is missing its database ID.');
      }
      final List<BusDeparture> departures =
          departuresByRoute[routeId] ?? const <BusDeparture>[];
      final BusSelection? toCampus = busToCampus(
        departures,
        route.myStop!,
        route.travelMinutes,
        firstClassStart,
        date.weekday,
      );
      if (toCampus != null) {
        trips.add(
          BusTripPlan(
            route: route,
            departure: toCampus.departure,
            toCampus: true,
            mayBeLate: toCampus.mayBeLate,
          ),
        );
      }

      final BusDeparture? fromCampus = firstBusAfter(
        lastClassEnd,
        departures,
        route.myStop!,
        date.weekday,
      );
      if (fromCampus != null) {
        trips.add(
          BusTripPlan(route: route, departure: fromCampus, toCampus: false),
        );
      }
    }
    if (trips.isNotEmpty) {
      result.add(
        BusDayPlan(
          date: date,
          dayOffset: dayOffset,
          firstClassStart: firstClassStart,
          lastClassEnd: lastClassEnd,
          trips: trips,
        ),
      );
    }
  }
  return result;
}

/// Builds one reminder per selected bus, e.g. a 12:30 bus with 15 minutes'
/// notice is scheduled for 12:15 using ID 6,000,000 + departure ID × 10 + day.
List<BusReminderPlan> buildBusReminderPlans(
  List<BusDayPlan> week,
  DateTime now,
) {
  final List<BusReminderPlan> reminders = [];
  for (final BusDayPlan day in week) {
    for (final BusTripPlan trip in day.trips) {
      final int? departureId = trip.departure.id;
      if (departureId == null) {
        throw StateError('A saved bus departure is missing its database ID.');
      }
      final int departureMinutes = timeToMinutes(trip.departure.time);
      final DateTime departureAt = DateTime(
        day.date.year,
        day.date.month,
        day.date.day,
        departureMinutes ~/ 60,
        departureMinutes % 60,
      );
      final DateTime scheduledAt = departureAt.subtract(
        Duration(minutes: trip.route.reminderMinutes),
      );
      if (!scheduledAt.isAfter(now)) {
        continue;
      }
      reminders.add(
        BusReminderPlan(
          notificationId: 6000000 + departureId * 10 + day.dayOffset,
          trip: trip,
          dayOffset: day.dayOffset,
          scheduledAt: scheduledAt,
        ),
      );
    }
  }
  return reminders;
}
