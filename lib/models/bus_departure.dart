// One bus departure time at one stop (table `bus_departures`, SPEC §6.11).

class BusDeparture {
  final int? id;
  final int routeId;
  final String direction; // to_campus | from_campus
  final String stop;
  final String time; // HH:mm
  final String weekdays; // comma list, e.g. '1,2,3,4,5'

  const BusDeparture({
    this.id,
    required this.routeId,
    required this.direction,
    required this.stop,
    required this.time,
    this.weekdays = '1,2,3,4,5',
  });

  factory BusDeparture.fromMap(Map<String, Object?> map) {
    return BusDeparture(
      id: map['id'] as int?,
      routeId: map['route_id'] as int,
      direction: map['direction'] as String,
      stop: map['stop'] as String,
      time: map['time'] as String,
      weekdays: map['weekdays'] as String,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'route_id': routeId,
      'direction': direction,
      'stop': stop,
      'time': time,
      'weekdays': weekdays,
    };
  }

  /// The weekdays as numbers, e.g. '1,2,3' -> [1, 2, 3].
  List<int> get weekdayList {
    final List<int> result = [];
    for (final String part in weekdays.split(',')) {
      final int? day = int.tryParse(part.trim());
      if (day != null) {
        result.add(day);
      }
    }
    return result;
  }
}
