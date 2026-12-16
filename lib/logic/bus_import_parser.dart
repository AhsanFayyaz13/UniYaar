// Parses bus departure lists into route rows without Flutter or database access.

import 'timetable.dart';

class ParsedBusDeparture {
  final String route;
  final String direction;
  final String stop;
  final String time;
  final List<int> weekdays;
  final int row;

  const ParsedBusDeparture({
    required this.route,
    required this.direction,
    required this.stop,
    required this.time,
    required this.weekdays,
    required this.row,
  });
}

class BusImportProblem {
  final int row;
  final String reason;

  const BusImportProblem({required this.row, required this.reason});
}

class BusImportResult {
  final List<ParsedBusDeparture> departures;
  final List<BusImportProblem> problems;

  const BusImportResult({required this.departures, required this.problems});
}

/// Parses the Route · Direction · Stop · Time · Days list, e.g. Mon–Fri → 1–5.
BusImportResult parseBusSheet(List<List<String?>> rows) {
  final _BusHeader? header = _findHeader(rows);
  if (header == null) {
    throw const FormatException(
      'No bus list header containing Route, Direction, Stop, Time, and Days was found.',
    );
  }

  final List<ParsedBusDeparture> departures = [];
  final List<BusImportProblem> problems = [];
  for (int row = header.row + 1; row < rows.length; row++) {
    if (rows[row].every((String? value) => (value ?? '').trim().isEmpty)) {
      continue;
    }

    try {
      final String route = _cellAt(rows, row, header.route);
      final String direction = _parseDirection(
        _cellAt(rows, row, header.direction),
      );
      final String stop = _cellAt(rows, row, header.stop);
      final String time = _cellAt(rows, row, header.time);
      final String days = _cellAt(rows, row, header.days);
      if (route.isEmpty || stop.isEmpty) {
        throw const FormatException('Route and stop are required.');
      }
      timeToMinutes(time);
      departures.add(
        ParsedBusDeparture(
          route: route,
          direction: direction,
          stop: stop,
          time: time,
          weekdays: _parseWeekdays(days),
          row: row + 1,
        ),
      );
    } on FormatException catch (error) {
      problems.add(BusImportProblem(row: row + 1, reason: error.message));
    }
  }
  return BusImportResult(departures: departures, problems: problems);
}

/// Finds a header row with all five columns, e.g. `Route, Direction, Stop, Time, Days`.
_BusHeader? _findHeader(List<List<String?>> rows) {
  final int limit = rows.length < 20 ? rows.length : 20;
  for (int row = 0; row < limit; row++) {
    final Map<String, int> columns = {};
    for (int column = 0; column < rows[row].length; column++) {
      final String heading = _cellAt(rows, row, column).toLowerCase();
      if (heading.contains('route')) {
        columns['route'] = column;
      } else if (heading.contains('direction')) {
        columns['direction'] = column;
      } else if (heading.contains('stop')) {
        columns['stop'] = column;
      } else if (heading == 'time' || heading.contains('departure time')) {
        columns['time'] = column;
      } else if (heading == 'day' || heading.contains('days')) {
        columns['days'] = column;
      }
    }
    if (columns.length == 5) {
      return _BusHeader(
        row: row,
        route: columns['route']!,
        direction: columns['direction']!,
        stop: columns['stop']!,
        time: columns['time']!,
        days: columns['days']!,
      );
    }
  }
  return null;
}

/// Converts `To Campus` or `from_campus` to the stored direction value.
String _parseDirection(String value) {
  final String normalized = value.trim().toLowerCase().replaceAll(
    RegExp(r'[\s-]+'),
    '_',
  );
  if (normalized == 'to_campus' || normalized == 'from_campus') {
    return normalized;
  }
  throw FormatException('Direction must be To Campus or From Campus: $value');
}

/// Expands weekday names and ranges, e.g. `Mon-Fri` becomes [1, 2, 3, 4, 5].
List<int> _parseWeekdays(String value) {
  String normalized = value.toLowerCase().trim();
  if (normalized == 'weekdays' || normalized == 'weekday') {
    return [
      DateTime.monday,
      DateTime.tuesday,
      DateTime.wednesday,
      DateTime.thursday,
      DateTime.friday,
    ];
  }
  if (normalized == 'daily' || normalized == 'every day') {
    return [
      DateTime.monday,
      DateTime.tuesday,
      DateTime.wednesday,
      DateTime.thursday,
      DateTime.friday,
      DateTime.saturday,
      DateTime.sunday,
    ];
  }

  normalized = normalized
      .replaceAll('monday', 'mon')
      .replaceAll('tuesday', 'tue')
      .replaceAll('tues', 'tue')
      .replaceAll('wednesday', 'wed')
      .replaceAll('thursday', 'thu')
      .replaceAll('thur', 'thu')
      .replaceAll('thurs', 'thu')
      .replaceAll('friday', 'fri')
      .replaceAll('saturday', 'sat')
      .replaceAll('sunday', 'sun');
  final Set<int> days = {};
  final List<String> parts = normalized
      .split(RegExp(r'\s*(?:,|;|/|\band\b)\s*'))
      .where((String part) => part.isNotEmpty)
      .toList();
  if (parts.isEmpty) {
    throw const FormatException('At least one service day is required.');
  }
  for (final String part in parts) {
    final List<String> range = part.split(RegExp(r'\s*-\s*'));
    if (range.length == 2) {
      final int start = _weekdayNumber(range[0]);
      final int end = _weekdayNumber(range[1]);
      if (start > end) {
        throw FormatException('Invalid weekday range: $part');
      }
      for (int day = start; day <= end; day++) {
        days.add(day);
      }
    } else if (range.length == 1) {
      days.add(_weekdayNumber(part));
    } else {
      throw FormatException('Invalid service days: $value');
    }
  }
  final List<int> result = days.toList()..sort();
  return result;
}

/// Reads a named weekday or a number from 1 through 7.
int _weekdayNumber(String value) {
  const Map<String, int> dayNumbers = {
    'mon': DateTime.monday,
    'tue': DateTime.tuesday,
    'wed': DateTime.wednesday,
    'thu': DateTime.thursday,
    'fri': DateTime.friday,
    'sat': DateTime.saturday,
    'sun': DateTime.sunday,
  };
  final int? number = int.tryParse(value);
  if (number != null &&
      number >= DateTime.monday &&
      number <= DateTime.sunday) {
    return number;
  }
  final int? named = dayNumbers[value];
  if (named != null) {
    return named;
  }
  throw FormatException('Unrecognized service day: $value');
}

/// Returns a trimmed cell value, or an empty string when the column is missing.
String _cellAt(List<List<String?>> rows, int row, int column) {
  if (column < 0 || column >= rows[row].length) {
    return '';
  }
  return (rows[row][column] ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
}

class _BusHeader {
  final int row;
  final int route;
  final int direction;
  final int stop;
  final int time;
  final int days;

  const _BusHeader({
    required this.row,
    required this.route,
    required this.direction,
    required this.stop,
    required this.time,
    required this.days,
  });
}
