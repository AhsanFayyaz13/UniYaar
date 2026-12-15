// Tests bus departure selection against the rules and examples in SPEC §6.11.

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/bus.dart';
import 'package:uniyaar/models/bus_departure.dart';

void main() {
  final List<BusDeparture> toCampus = [
    _departure('07:10', 'to_campus'),
    _departure('10:15', 'to_campus'),
    _departure('12:30', 'to_campus'),
    _departure('14:30', 'to_campus'),
  ];

  test('Chooses the latest bus arriving at least ten minutes before class', () {
    final BusSelection? monday = busToCampus(
      toCampus,
      'Saddar',
      45,
      '13:45',
      DateTime.monday,
    );
    final BusSelection? tuesday = busToCampus(
      toCampus,
      'Saddar',
      45,
      '11:15',
      DateTime.tuesday,
    );
    final BusSelection? wednesday = busToCampus(
      toCampus,
      'Saddar',
      45,
      '15:35',
      DateTime.wednesday,
    );

    expect(monday?.departure.time, '12:30');
    expect(monday?.mayBeLate, isFalse);
    expect(tuesday?.departure.time, '10:15');
    expect(wednesday?.departure.time, '14:30');
  });

  test('Falls back to the earliest bus and marks it as potentially late', () {
    final BusSelection? result = busToCampus(
      toCampus,
      'Saddar',
      45,
      '08:00',
      DateTime.monday,
    );

    expect(result?.departure.time, '07:10');
    expect(result?.mayBeLate, isTrue);
  });

  test('Finds the next departure for the stop, direction, and weekday', () {
    final List<BusDeparture> departures = [
      _departure('10:15', 'to_campus'),
      _departure('12:30', 'to_campus'),
      _departure('12:20', 'to_campus', stop: 'Other stop'),
      _departure('19:30', 'from_campus'),
      _departure('12:45', 'to_campus', weekdays: '2,3,4,5'),
    ];

    final BusDeparture? result = nextDeparture(
      departures,
      'Saddar',
      'to_campus',
      DateTime(2026, 10, 26, 10, 20),
    );

    expect(result?.time, '12:30');
    expect(
      nextDeparture(
        departures,
        'Saddar',
        'to_campus',
        DateTime(2026, 10, 26, 13),
      ),
      isNull,
    );
  });

  test('Finds the first bus home after the five-minute walk', () {
    final List<BusDeparture> departures = [
      _departure('19:30', 'from_campus'),
      _departure('18:40', 'from_campus', weekdays: '2,3,4,5'),
    ];

    expect(
      firstBusAfter('19:15', departures, 'Saddar', DateTime.monday)?.time,
      '19:30',
    );
    expect(
      firstBusAfter('18:20', departures, 'Saddar', DateTime.tuesday)?.time,
      '18:40',
    );
  });
}

BusDeparture _departure(
  String time,
  String direction, {
  String stop = 'Saddar',
  String weekdays = '1,2,3,4,5',
}) {
  return BusDeparture(
    routeId: 1,
    direction: direction,
    stop: stop,
    time: time,
    weekdays: weekdays,
  );
}
