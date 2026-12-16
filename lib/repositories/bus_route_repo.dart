// Reads and saves bus routes and departures from the local SQLite database.

import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../logic/timetable.dart';
import '../models/bus_departure.dart';
import '../models/bus_route.dart';
import '../models/bus_route_schedule.dart';

class BusRouteRepo {
  final Future<Database> Function() _openDb;

  BusRouteRepo({Future<Database> Function()? openDb})
    : _openDb = openDb ?? AppDatabase.instance;

  /// Returns routes in name order.
  Future<List<BusRoute>> getRoutes() async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'bus_routes',
      orderBy: 'name COLLATE NOCASE',
    );
    return rows.map(BusRoute.fromMap).toList();
  }

  /// Returns a route's departures in time and direction order.
  Future<List<BusDeparture>> getDepartures(int routeId) async {
    final Database db = await _openDb();
    final List<Map<String, Object?>> rows = await db.query(
      'bus_departures',
      where: 'route_id = ?',
      whereArgs: [routeId],
      orderBy: 'time, direction, stop',
    );
    return rows.map(BusDeparture.fromMap).toList();
  }

  /// Saves a route and replaces its departures atomically.
  Future<int> saveRoute(BusRoute route, List<BusDeparture> departures) async {
    final List<int> ids = await saveSchedules([
      BusRouteSchedule(route: route, departures: departures),
    ]);
    return ids.single;
  }

  /// Saves all reviewed routes in one transaction so a failed import rolls back.
  Future<List<int>> saveSchedules(List<BusRouteSchedule> schedules) async {
    for (final BusRouteSchedule schedule in schedules) {
      _validateRoute(schedule.route);
      for (final BusDeparture departure in schedule.departures) {
        _validateDeparture(departure);
      }
    }

    final Database db = await _openDb();
    return db.transaction<List<int>>((Transaction txn) async {
      final List<int> routeIds = [];
      for (final BusRouteSchedule schedule in schedules) {
        final BusRoute route = schedule.route;
        final Map<String, Object?> routeValues = route.toMap()..remove('id');
        final int? existingId = route.id;
        final int routeId;
        if (existingId == null) {
          routeId = await txn.insert('bus_routes', routeValues);
        } else {
          final int updated = await txn.update(
            'bus_routes',
            routeValues,
            where: 'id = ?',
            whereArgs: [existingId],
          );
          if (updated == 0) {
            throw StateError('The bus route no longer exists.');
          }
          routeId = existingId;
        }

        await txn.delete(
          'bus_departures',
          where: 'route_id = ?',
          whereArgs: [routeId],
        );
        for (final BusDeparture departure in schedule.departures) {
          final List<int> weekdays = departure.weekdayList.toSet().toList()
            ..sort();
          await txn.insert('bus_departures', {
            'route_id': routeId,
            'direction': departure.direction,
            'stop': departure.stop.trim(),
            'time': departure.time,
            'weekdays': weekdays.join(','),
          });
        }
        routeIds.add(routeId);
      }
      return routeIds;
    });
  }

  /// Deletes a route and its departures in one transaction.
  Future<void> deleteRoute(int routeId) async {
    final Database db = await _openDb();
    await db.transaction((Transaction txn) async {
      await txn.delete(
        'bus_departures',
        where: 'route_id = ?',
        whereArgs: [routeId],
      );
      await txn.delete('bus_routes', where: 'id = ?', whereArgs: [routeId]);
    });
  }

  void _validateRoute(BusRoute route) {
    if (route.name.trim().isEmpty) {
      throw ArgumentError('A bus route needs a name.');
    }
    if (route.myStop == null || route.myStop!.trim().isEmpty) {
      throw ArgumentError('Choose your stop for this bus route.');
    }
    if (route.travelMinutes < 0 || route.travelMinutes > 240) {
      throw ArgumentError.value(
        route.travelMinutes,
        'travelMinutes',
        'Must be from 0 to 240.',
      );
    }
    if (route.reminderMinutes < 0 || route.reminderMinutes > 120) {
      throw ArgumentError.value(
        route.reminderMinutes,
        'reminderMinutes',
        'Must be from 0 to 120.',
      );
    }
  }

  void _validateDeparture(BusDeparture departure) {
    if (departure.direction != 'to_campus' &&
        departure.direction != 'from_campus') {
      throw ArgumentError.value(
        departure.direction,
        'direction',
        'Must be to_campus or from_campus.',
      );
    }
    if (departure.stop.trim().isEmpty) {
      throw ArgumentError('A departure needs a stop name.');
    }
    timeToMinutes(departure.time);

    final List<String> dayParts = departure.weekdays.split(',');
    final List<int> days = departure.weekdayList;
    if (dayParts.isEmpty ||
        days.isEmpty ||
        days.length != dayParts.length ||
        days.any((int day) => day < 1 || day > 7) ||
        days.toSet().length != days.length) {
      throw ArgumentError.value(
        departure.weekdays,
        'weekdays',
        'Use unique weekdays from 1 through 7.',
      );
    }
  }
}
