// A holiday: all classes that day count as cancelled (table `days_off`, SPEC §7, US-5).

class DayOff {
  final String date; // YYYY-MM-DD
  final String? reason;

  const DayOff({required this.date, this.reason});

  factory DayOff.fromMap(Map<String, Object?> map) {
    return DayOff(
      date: map['date'] as String,
      reason: map['reason'] as String?,
    );
  }

  Map<String, Object?> toMap() {
    return {'date': date, 'reason': reason};
  }
}
