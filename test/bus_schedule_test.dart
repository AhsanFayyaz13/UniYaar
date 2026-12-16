// Tests weekly bus selection and reminder timing against SPEC §6.11.

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/bus_schedule.dart';
import 'package:uniyaar/models/bus_departure.dart';
import 'package:uniyaar/models/bus_route.dart';
import 'package:uniyaar/models/class_slot.dart';
import 'package:uniyaar/models/day_off.dart';

void main() {
  final DateTime monday = DateTime(2026, 10, 26);
  final BusRoute route = BusRoute(
    id: 1,
    name: 'Campus bus',
    myStop: 'Saddar',
    travelMinutes: 45,
    reminderMinutes: 15,
  );
  final List<BusDeparture> departures = [
    _departure(11, '07:10', 'to_campus'),
    _departure(12, '10:15', 'to_campus'),
    _departure(13, '12:30', 'to_campus'),
    _departure(14, '14:30', 'to_campus'),
    _departure(21, '15:00', 'from_campus'),
    _departure(22, '19:30', 'from_campus'),
  ];

  test('Plans buses using non-cancelled classes and skips days off', () {
    final List<BusDayPlan> week = buildBusWeekPlan(
      routes: [route],
      departuresByRoute: {1: departures},
      classSlots: [
        _slot(1, DateTime.monday, '13:45', '14:30'),
        _slot(2, DateTime.monday, '18:15', '19:15'),
        _slot(3, DateTime.monday, '08:00', '08:30', kind: 'event'),
        _slot(4, DateTime.tuesday, '09:00', '10:00'),
        _slot(5, DateTime.wednesday, '09:00', '10:00'),
        _slot(6, DateTime.wednesday, '08:00', '08:30', kind: 'event'),
      ],
      daysOff: [const DayOff(date: '2026-10-27')],
      cancelledDatesBySlot: {
        2: {'2026-10-26'},
        5: {'2026-10-28'},
      },
      firstDate: monday,
    );

    expect(week, hasLength(1));
    expect(week.single.date, monday);
    expect(week.single.dayOffset, 0);
    expect(week.single.trips, hasLength(2));
    expect(week.single.trips.first.departure.time, '12:30');
    expect(week.single.trips.first.mayBeLate, isFalse);
    expect(week.single.trips.last.departure.time, '15:00');
    expect(week.single.trips.last.toCampus, isFalse);
  });

  test('Schedules reminder IDs and omits reminders already due', () {
    final List<BusDayPlan> week = buildBusWeekPlan(
      routes: [route],
      departuresByRoute: {1: departures},
      classSlots: [_slot(1, DateTime.monday, '13:45', '14:30')],
      daysOff: const [],
      cancelledDatesBySlot: const {},
      firstDate: monday,
    );
    final List<BusReminderPlan> reminders = buildBusReminderPlans(
      week,
      DateTime(2026, 10, 26, 12, 20),
    );

    expect(reminders, hasLength(1));
    expect(reminders.single.notificationId, 6000210);
    expect(reminders.single.scheduledAt, DateTime(2026, 10, 26, 14, 45));
    expect(reminders.single.body, 'Your bus leaves Saddar in 15 min');
  });
}

ClassSlot _slot(
  int id,
  int weekday,
  String start,
  String end, {
  String kind = 'lecture',
}) {
  return ClassSlot(
    id: id,
    courseId: 1,
    weekday: weekday,
    startTime: start,
    endTime: end,
    kind: kind,
  );
}

BusDeparture _departure(int id, String time, String direction) {
  return BusDeparture(
    id: id,
    routeId: 1,
    direction: direction,
    stop: 'Saddar',
    time: time,
    weekdays: '1,2,3,4,5',
  );
}
