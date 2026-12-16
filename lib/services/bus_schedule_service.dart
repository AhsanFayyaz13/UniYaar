// Combines local timetable and route data for the bus screen and reminders.

import '../logic/bus_schedule.dart';
import '../logic/timetable.dart';
import '../models/bus_departure.dart';
import '../repositories/attendance_repo.dart';
import '../repositories/bus_route_repo.dart';
import '../repositories/timetable_editor_repo.dart';

class BusScheduleService {
  final BusRouteRepo busRouteRepo;
  final TimetableEditorRepo timetableRepo;
  final AttendanceRepo attendanceRepo;

  const BusScheduleService({
    required this.busRouteRepo,
    required this.timetableRepo,
    required this.attendanceRepo,
  });

  /// Loads this week's bus choices from local routes, classes and cancellations.
  Future<List<BusDayPlan>> loadWeek(DateTime now) async {
    final DateTime firstDay = DateTime(now.year, now.month, now.day);
    final DateTime lastDay = firstDay.add(const Duration(days: 6));
    final String startDate = localDateToIso(firstDay);
    final String endDate = localDateToIso(lastDay);
    final routes = await busRouteRepo.getRoutes();
    final activeRoutes = routes
        .where((route) => route.enabled && route.myStop != null)
        .toList();
    final Map<int, List<BusDeparture>> departuresByRoute = {};
    for (final route in activeRoutes) {
      final int? routeId = route.id;
      if (routeId == null) {
        throw StateError('A saved bus route is missing its database ID.');
      }
      departuresByRoute[routeId] = await busRouteRepo.getDepartures(routeId);
    }

    final classSlots = await timetableRepo.getClassSlots();
    final daysOff = await timetableRepo.getDaysOff();
    final cancelledDates = await attendanceRepo.getCancelledDatesBySlot(
      startDate: startDate,
      endDate: endDate,
    );
    return buildBusWeekPlan(
      routes: activeRoutes,
      departuresByRoute: departuresByRoute,
      classSlots: classSlots,
      daysOff: daysOff,
      cancelledDatesBySlot: cancelledDates,
      firstDate: firstDay,
    );
  }
}
