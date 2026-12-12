// A university bus route with the student's stop (table `bus_routes`, SPEC §6.11).

class BusRoute {
  final int? id;
  final String name;
  final String? myStop;
  final int reminderMinutes;
  final int travelMinutes; // my stop -> campus
  final bool enabled;

  const BusRoute({
    this.id,
    required this.name,
    this.myStop,
    this.reminderMinutes = 15,
    this.travelMinutes = 45,
    this.enabled = true,
  });

  factory BusRoute.fromMap(Map<String, Object?> map) {
    return BusRoute(
      id: map['id'] as int?,
      name: map['name'] as String,
      myStop: map['my_stop'] as String?,
      reminderMinutes: map['reminder_minutes'] as int,
      travelMinutes: map['travel_minutes'] as int,
      enabled: map['enabled'] == 1,
    );
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'name': name,
      'my_stop': myStop,
      'reminder_minutes': reminderMinutes,
      'travel_minutes': travelMinutes,
      'enabled': enabled ? 1 : 0,
    };
  }
}
