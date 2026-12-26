// Parses university timetable grids and class-list sheets into pure data.

final RegExp _timeRangePattern = RegExp(
  r'(\d{1,2})[:.](\d{2})\s*(am|pm)?\s*[-–~]\s*'
  r'(\d{1,2})[:.](\d{2})\s*(am|pm)?',
  caseSensitive: false,
);
final RegExp _courseCodePattern = RegExp(
  r'(?<![A-Za-z])([A-Za-z]{1,4})\s*-?\s*(\d{3})(?!\d)',
);
final RegExp _roomPattern = RegExp(
  r'(?<![A-Za-z])(?:R\s?-?\s?(\d{2,3})(?!\d)|'
  r'LAB\s*-?\s*0?(\d{1,2})(?:\s*/\s*R?(\d{3}))?'
  r'(?:\s*\+\s*(E\d+))?)',
  caseSensitive: false,
);
final RegExp _batchPattern = RegExp(
  r'\b(BSCS|BSIT|BSSE|BSAI|BSDS|MSCS|MSDS|PhD\s*CS)\b'
  r'\s*(F\d{2}|S\d{2})?\s*\(?\s*([A-D])?\s*\)?',
  caseSensitive: false,
);

enum TimetableLayout { grid, list }

enum TimetableCellKind { classSession, otherItem, problem }

class TimetableTimeRange {
  final int startMinutes;
  final int endMinutes;

  const TimetableTimeRange(this.startMinutes, this.endMinutes);

  /// Formats the range as `HH:mm` values, for example 13:15–14:40.
  Map<String, String> toMap() {
    return {
      'start': _formatMinutes(startMinutes),
      'end': _formatMinutes(endMinutes),
    };
  }
}

class TimetableTimeSlot {
  final String start;
  final String end;

  const TimetableTimeSlot({required this.start, required this.end});
}

class ParsedTimetableCell {
  final TimetableCellKind kind;
  final String text;
  final String? code;
  final String? name;
  final String? type;
  final String? room;
  final String? teacher;

  const ParsedTimetableCell({
    required this.kind,
    required this.text,
    this.code,
    this.name,
    this.type,
    this.room,
    this.teacher,
  });
}

class TimetableSession {
  final String batch;
  final int day;
  final String start;
  final String end;
  final String code;
  final String? name;
  final String type;
  final String? room;
  final String? teacher;
  final List<String> cells;
  final String text;

  const TimetableSession({
    required this.batch,
    required this.day,
    required this.start,
    required this.end,
    required this.code,
    required this.name,
    required this.type,
    required this.room,
    required this.teacher,
    required this.cells,
    required this.text,
  });
}

class TimetableOtherItem {
  final String batch;
  final int day;
  final String start;
  final String end;
  final String text;
  final String cell;
  final bool routine;

  const TimetableOtherItem({
    required this.batch,
    required this.day,
    required this.start,
    required this.end,
    required this.text,
    required this.cell,
    required this.routine,
  });

  /// Returns the reference-parser shape, for example a Monday 09:00 item at A2.
  Map<String, Object?> toMap() {
    return {
      'day': day,
      'start': start,
      'end': end,
      'text': text,
      'cell': cell,
      'routine': routine,
    };
  }
}

class TimetableParseProblem {
  final String cell;
  final String text;
  final String reason;

  /// The batch row the cell is in, e.g. "BSCS F23 C", or null if unknown.
  /// The import screen only shows a student the problems in their batch.
  final String? batch;

  const TimetableParseProblem({
    required this.cell,
    required this.text,
    required this.reason,
    this.batch,
  });

  /// Returns the problem shape used by the expected fixture, for example I77.
  Map<String, String> toMap() {
    return {'cell': cell, 'text': text, 'reason': reason};
  }
}

class TimetableParseResult {
  final TimetableLayout layout;
  final int headerRow;
  final List<TimetableTimeSlot> timeSlots;
  final List<TimetableSession> sessions;
  final List<TimetableOtherItem> otherItems;
  final List<TimetableParseProblem> problems;
  final List<String> batches;

  const TimetableParseResult({
    required this.layout,
    required this.headerRow,
    required this.timeSlots,
    required this.sessions,
    required this.otherItems,
    required this.problems,
    required this.batches,
  });
}

/// Detects grid or list layout and parses rows after merged cells are expanded.
/// For example, a header with 12 time ranges is parsed as a grid layout.
TimetableParseResult parseTimetableSheet(
  List<List<String?>> inputRows, {
  TimetableLayout? layoutOverride,
}) {
  final List<List<String?>> rows = _normalizeRows(inputRows);
  if (layoutOverride == TimetableLayout.grid) {
    final int? header = _findGridHeader(rows);
    if (header == null) {
      throw const FormatException('The selected grid layout was not found.');
    }
    return _parseGrid(rows, header);
  }
  if (layoutOverride == TimetableLayout.list) {
    final _ListHeader? header = _findListHeader(rows);
    if (header == null) {
      throw const FormatException('The selected list layout was not found.');
    }
    return _parseList(rows, header);
  }

  final int? gridHeader = _findGridHeader(rows);
  if (gridHeader != null) {
    return _parseGrid(rows, gridHeader);
  }

  final _ListHeader? listHeader = _findListHeader(rows);
  if (listHeader != null) {
    return _parseList(rows, listHeader);
  }
  throw const FormatException(
    'No timetable grid or recognizable class-list header was found.',
  );
}

/// Parses the first time range in a cell, such as `3:00pm ~ 6:00pm`.
/// Missing meridiem uses university-hour inference: 3:00–6:00 becomes 15:00–18:00.
TimetableTimeRange? parseTimeRange(String text) {
  final RegExpMatch? match = _timeRangePattern.firstMatch(text);
  if (match == null) {
    return null;
  }
  final int start = _toMinutes(
    match.group(1)!,
    match.group(2)!,
    match.group(3),
  );
  int end = _toMinutes(match.group(4)!, match.group(5)!, match.group(6));
  if (end <= start && end + 12 * 60 > start) {
    end += 12 * 60;
  }
  if (end <= start) {
    return null;
  }
  return TimetableTimeRange(start, end);
}

/// Converts an Excel fraction of a day to `HH:mm`, e.g. 0.3541667 becomes 08:30.
String excelFractionToTime(double fraction) {
  if (!fraction.isFinite || fraction < 0 || fraction >= 1) {
    throw ArgumentError.value(
      fraction,
      'fraction',
      'Must be from 0 to less than 1.',
    );
  }
  final int minutes = (fraction * 24 * 60).round() % (24 * 60);
  return _formatMinutes(minutes);
}

/// Parses one timetable cell, for example `GEC 114-L (P) Lab6/134`.
/// That example becomes course `GEC114`, type `lab`, and room `Lab 6 (R134)`.
ParsedTimetableCell parseClassCell(String rawText) {
  final String text = _normalizeText(rawText);
  final RegExpMatch? codeMatch = _findCourseCode(text);
  if (codeMatch == null) {
    return ParsedTimetableCell(
      kind: text.length <= 2
          ? TimetableCellKind.problem
          : TimetableCellKind.otherItem,
      text: text,
    );
  }

  final String code =
      '${codeMatch.group(1)!.toUpperCase()}${codeMatch.group(2)}';
  return ParsedTimetableCell(
    kind: TimetableCellKind.classSession,
    text: text,
    code: code,
    name: _courseName(text, codeMatch),
    type: _sessionType(text),
    room: findTimetableRoom(text),
    teacher: _findTeacher(text),
  );
}

/// Matches a sheet batch against the selected batch, e.g. `BSCS F23` matches `BSCS F23 A`.
/// A batch without a section applies to all its sections; `BSCS F26 (A)` does not match F23.
/// The miscellaneous row is written "BS MISC" in the timetable and "Miss." in
/// the date sheet, so any misc spelling matches any other.
bool batchMatches(String sheetBatchText, String selectedBatch) {
  if (_isMiscBatch(selectedBatch)) {
    return sheetBatchText.split('/').any(_isMiscBatch);
  }
  final RegExpMatch? selected = _batchPattern.firstMatch(selectedBatch);
  if (selected == null) {
    return false;
  }
  final String selectedProgram = _normalizeProgram(selected.group(1)!);
  final String selectedIntake = (selected.group(2) ?? '').toUpperCase();
  final String selectedSection = (selected.group(3) ?? '').toUpperCase();

  for (final String part in sheetBatchText.split('/')) {
    if (_isMiscBatch(part)) {
      continue;
    }
    final RegExpMatch? item = _batchPattern.firstMatch(part);
    if (item == null) {
      continue;
    }
    final String program = _normalizeProgram(item.group(1)!);
    final String intake = (item.group(2) ?? '').toUpperCase();
    final String section = (item.group(3) ?? '').toUpperCase();
    if (program == selectedProgram &&
        (intake.isEmpty || intake == selectedIntake) &&
        (section.isEmpty || section == selectedSection)) {
      return true;
    }
  }
  return false;
}

/// True for the miscellaneous row: "BS MISC", "MISC" or "Miss.".
bool _isMiscBatch(String text) {
  return RegExp(r'\bmis(?:c|s)', caseSensitive: false).hasMatch(text);
}

/// Finds the first grid header with at least three time ranges, e.g. SPEC row 7.
/// Returns a zero-based row index so the displayed header row is index plus one.
int? _findGridHeader(List<List<String?>> rows) {
  final int limit = rows.length < 30 ? rows.length : 30;
  for (int row = 0; row < limit; row++) {
    final int ranges = rows[row]
        .whereType<String>()
        .where((String value) => parseTimeRange(value) != null)
        .length;
    if (ranges >= 3) {
      return row;
    }
  }
  return null;
}

/// Parses a day/batch grid and merges neighbouring same-code, same-type cells.
/// For example, I21+J21 becomes one PDC session from 13:45 to 15:35.
TimetableParseResult _parseGrid(List<List<String?>> rows, int headerIndex) {
  final List<String?> header = rows[headerIndex];
  final Map<int, TimetableTimeRange> ranges = {};
  for (int column = 0; column < header.length; column++) {
    final String? value = header[column];
    if (value == null) {
      continue;
    }
    final TimetableTimeRange? range = parseTimeRange(value);
    if (range != null) {
      ranges[column] = range;
    }
  }
  if (ranges.isEmpty) {
    throw const FormatException('The timetable has no time columns.');
  }

  final int firstTimeColumn = ranges.keys.reduce(
    (int first, int next) => first < next ? first : next,
  );
  final List<int> labelColumns = [
    for (int column = 0; column < firstTimeColumn; column++) column,
  ];
  if (labelColumns.isEmpty) {
    throw const FormatException(
      'The timetable is missing day and batch labels.',
    );
  }
  final int dayColumn = labelColumns.firstWhere(
    (int column) =>
        _cellAt(rows, headerIndex, column).toLowerCase().contains('day'),
    orElse: () => labelColumns.first,
  );
  final int batchColumn = labelColumns.firstWhere(
    (int column) => RegExp(
      r'class|batch|section',
      caseSensitive: false,
    ).hasMatch(_cellAt(rows, headerIndex, column)),
    orElse: () => labelColumns.last,
  );

  final List<TimetableSession> sessions = [];
  final List<TimetableOtherItem> otherItems = [];
  final List<TimetableParseProblem> problems = [];
  int? currentDay;

  for (int row = headerIndex + 1; row < rows.length; row++) {
    final String dayText = _cellAt(rows, row, dayColumn);
    final int? rowDay = _weekdayNumber(dayText);
    if (rowDay != null) {
      currentDay = rowDay;
    }
    final String batch = _cellAt(rows, row, batchColumn);
    if (batch.isEmpty || currentDay == null) {
      continue;
    }

    final List<_PendingGridSession> mergedSessions = [];
    for (final int column in ranges.keys) {
      final String cellText = _cellAt(rows, row, column);
      if (cellText.isEmpty) {
        continue;
      }
      final ParsedTimetableCell parsed = parseClassCell(cellText);
      final String address = _cellAddress(column, row);
      if (parsed.kind == TimetableCellKind.problem) {
        problems.add(
          TimetableParseProblem(
            cell: address,
            text: parsed.text,
            reason: 'Not a class (too short)',
            batch: batch,
          ),
        );
        continue;
      }
      if (parsed.kind == TimetableCellKind.otherItem) {
        final TimetableTimeRange range =
            parseTimeRange(parsed.text) ?? ranges[column]!;
        final bool routine = RegExp(
          r'lunch|prayer|break',
          caseSensitive: false,
        ).hasMatch(parsed.text);
        if (!routine) {
          otherItems.add(
            TimetableOtherItem(
              batch: batch,
              day: currentDay,
              start: _formatMinutes(range.startMinutes),
              end: _formatMinutes(range.endMinutes),
              text: parsed.text,
              cell: address,
              routine: false,
            ),
          );
        }
        continue;
      }

      final _PendingGridSession? previous = mergedSessions.isEmpty
          ? null
          : mergedSessions.last;
      if (previous != null &&
          previous.lastColumn == column - 1 &&
          previous.code == parsed.code &&
          previous.type == parsed.type) {
        previous.endMinutes = ranges[column]!.endMinutes;
        previous.lastColumn = column;
        previous.cells.add(address);
        previous.room ??= parsed.room;
      } else {
        mergedSessions.add(
          _PendingGridSession(
            batch: batch,
            day: currentDay,
            startMinutes: ranges[column]!.startMinutes,
            endMinutes: ranges[column]!.endMinutes,
            code: parsed.code!,
            name: parsed.name,
            type: parsed.type!,
            room: parsed.room,
            teacher: parsed.teacher,
            cells: [address],
            text: parsed.text,
            lastColumn: column,
          ),
        );
      }
    }
    sessions.addAll(
      mergedSessions.map((_PendingGridSession session) => session.toSession()),
    );
  }

  final List<String> batches =
      sessions.map((TimetableSession session) => session.batch).toSet().toList()
        ..sort();
  return TimetableParseResult(
    layout: TimetableLayout.grid,
    headerRow: headerIndex + 1,
    timeSlots: ranges.values
        .map(
          (TimetableTimeRange range) => TimetableTimeSlot(
            start: _formatMinutes(range.startMinutes),
            end: _formatMinutes(range.endMinutes),
          ),
        )
        .toList(),
    sessions: sessions,
    otherItems: otherItems,
    problems: problems,
    batches: batches,
  );
}

/// Finds a list-layout header, for example `Course`, `Batch`, and `Timetable`.
/// It scans the first 20 rows to allow a title above the column headings.
_ListHeader? _findListHeader(List<List<String?>> rows) {
  final int limit = rows.length < 20 ? rows.length : 20;
  for (int row = 0; row < limit; row++) {
    final Map<String, int> columns = {};
    for (int column = 0; column < rows[row].length; column++) {
      final String heading = _cellAt(rows, row, column).toLowerCase();
      if (heading.contains('code')) {
        columns['code'] = column;
      } else if (RegExp(r'course|subject|name').hasMatch(heading)) {
        columns['course'] = column;
      }
      if (RegExp(r'teacher|instructor|faculty').hasMatch(heading)) {
        columns['teacher'] = column;
      }
      if (RegExp(r'class|batch|section|program').hasMatch(heading)) {
        columns['batch'] = column;
      }
      if (RegExp(r'venue|room').hasMatch(heading)) {
        columns['room'] = column;
      }
      if (RegExp(r'timetable|time|day').hasMatch(heading)) {
        columns['timetable'] = column;
      }
    }
    if (columns.containsKey('course') &&
        columns.containsKey('batch') &&
        columns.containsKey('timetable')) {
      return _ListHeader(row: row, columns: columns);
    }
  }
  return null;
}

/// Parses one class per row and joins continuation rows to their preceding class.
/// For example, `Wednesday – 3:00pm ~ 6:00pm` becomes Wednesday 15:00–18:00.
TimetableParseResult _parseList(List<List<String?>> rows, _ListHeader header) {
  final List<List<String?>> dataRows = [
    for (int row = header.row + 1; row < rows.length; row++)
      List<String?>.from(rows[row]),
  ];
  final List<int> sourceRows = [
    for (int row = header.row + 1; row < rows.length; row++) row,
  ];
  final int courseColumn = header.columns['course']!;
  final int? codeColumn = header.columns['code'];
  final int batchColumn = header.columns['batch']!;

  int? lastCourseRow;
  for (int index = 0; index < dataRows.length; index++) {
    final List<String?> current = dataRows[index];
    final bool hasCourse =
        _valueAt(current, courseColumn).isNotEmpty ||
        (codeColumn != null && _valueAt(current, codeColumn).isNotEmpty);
    if (hasCourse) {
      if (lastCourseRow != null &&
          _isRepeatedListSlot(
            current,
            dataRows[lastCourseRow],
            header.columns,
          )) {
        _joinContinuationRow(current, dataRows[lastCourseRow]);
        current[courseColumn] = null;
        if (codeColumn != null) {
          current[codeColumn] = null;
        }
        continue;
      }
      lastCourseRow = index;
      continue;
    }
    if (lastCourseRow == null) {
      continue;
    }
    _joinContinuationRow(current, dataRows[lastCourseRow]);
  }

  final List<TimetableSession> sessions = [];
  final List<TimetableParseProblem> problems = [];
  for (int index = 0; index < dataRows.length; index++) {
    final List<String?> row = dataRows[index];
    final String courseText = _valueAt(row, courseColumn);
    final String codeText = codeColumn == null ? '' : _valueAt(row, codeColumn);
    if (courseText.isEmpty && codeText.isEmpty) {
      continue;
    }
    final String batch = _valueAt(row, batchColumn);
    final int? timetableColumn = header.columns['timetable'];
    final String timetable = timetableColumn == null
        ? ''
        : _valueAt(row, timetableColumn);
    final int? day = _weekdayNumber(timetable);
    final TimetableTimeRange? time = parseTimeRange(timetable);
    if (batch.isEmpty || day == null || time == null) {
      problems.add(
        TimetableParseProblem(
          cell: _cellAddress(
            timetableColumn ?? courseColumn,
            sourceRows[index],
          ),
          text: '$courseText $timetable'.trim(),
          reason: 'Missing batch, weekday, or class time',
          batch: batch.isEmpty ? null : batch,
        ),
      );
      continue;
    }

    final String combined = [
      if (codeText.isNotEmpty) codeText,
      courseText,
    ].join(' ');
    final ParsedTimetableCell parsed = parseClassCell(combined);
    final String code = _normalizeCode(codeText) ?? parsed.code ?? '';
    if (code.isEmpty) {
      problems.add(
        TimetableParseProblem(
          cell: _cellAddress(codeColumn ?? courseColumn, sourceRows[index]),
          text: combined,
          reason: 'Course code was not found',
          batch: batch,
        ),
      );
      continue;
    }

    final String? teacher = _optionalCellAt(row, header.columns['teacher']);
    final String? room = _optionalCellAt(row, header.columns['room']);
    final String? normalizedRoom = room == null
        ? null
        : findTimetableRoom(room) ?? room;
    final String? normalizedTeacher = teacher == null
        ? null
        : _findTeacher(teacher) ?? teacher;
    sessions.add(
      TimetableSession(
        batch: batch,
        day: day,
        start: _formatMinutes(time.startMinutes),
        end: _formatMinutes(time.endMinutes),
        code: code,
        name: _cleanListCourseName(courseText, codeText, parsed.name),
        type: parsed.type ?? 'lecture',
        room: normalizedRoom ?? parsed.room,
        teacher: normalizedTeacher ?? parsed.teacher,
        cells: [
          _cellAddress(timetableColumn ?? courseColumn, sourceRows[index]),
        ],
        text: combined,
      ),
    );
  }

  final List<String> batches =
      sessions.map((TimetableSession session) => session.batch).toSet().toList()
        ..sort();
  return TimetableParseResult(
    layout: TimetableLayout.list,
    headerRow: header.row + 1,
    timeSlots: const [],
    sessions: sessions,
    otherItems: const [],
    problems: problems,
    batches: batches,
  );
}

/// Converts 12-hour or 24-hour fields into minutes, e.g. 3:00 pm becomes 900.
/// Without a suffix, hours 1–7 are treated as afternoon university times.
int _toMinutes(String hourText, String minuteText, String? meridiem) {
  int hour = int.parse(hourText);
  final int minute = int.parse(minuteText);
  if (minute > 59) {
    throw const FormatException('Minutes must be between 00 and 59.');
  }
  if (meridiem != null) {
    if (hour < 1 || hour > 12) {
      throw const FormatException(
        '12-hour time must use an hour from 1 to 12.',
      );
    }
    if (meridiem.toLowerCase() == 'pm' && hour != 12) {
      hour += 12;
    } else if (meridiem.toLowerCase() == 'am' && hour == 12) {
      hour = 0;
    }
  } else if (hour >= 1 && hour <= 7) {
    hour += 12;
  }
  if (hour > 23) {
    throw const FormatException('Hour must be between 00 and 23.');
  }
  return hour * 60 + minute;
}

/// Formats minutes after midnight as a two-digit clock, e.g. 825 becomes 13:45.
String _formatMinutes(int minutes) {
  final String hour = (minutes ~/ 60).toString().padLeft(2, '0');
  final String minute = (minutes % 60).toString().padLeft(2, '0');
  return '$hour:$minute';
}

/// Finds the first course-code token while ignoring R, LAB, and E room labels.
/// For example, `E-Comerece (SE346)` returns the `SE346` token.
RegExpMatch? _findCourseCode(String text) {
  for (final RegExpMatch match in _courseCodePattern.allMatches(text)) {
    final String letters = match.group(1)!.toUpperCase();
    if (letters != 'R' && letters != 'LAB' && letters != 'E') {
      return match;
    }
  }
  return null;
}

/// Extracts and normalizes a code from a dedicated list column, e.g. `CS-322`.
String? _normalizeCode(String value) {
  final RegExpMatch? match = _findCourseCode(value);
  if (match == null) {
    return null;
  }
  return '${match.group(1)!.toUpperCase()}${match.group(2)}';
}

/// Returns a normalized course code, e.g. `CS-363` becomes `CS363`.
String? normalizeCourseCode(String value) => _normalizeCode(value);

/// Extracts the course name before or after its code and removes annotations.
/// For example, `E-Comerece (SE346) (T)` yields `E-Comerece`.
String? _courseName(String text, RegExpMatch codeMatch) {
  final String source = codeMatch.start > 3
      ? text.substring(0, codeMatch.start)
      : text.substring(codeMatch.end);
  String name = source;
  final List<RegExp> endings = [
    RegExp(r'\(\s*(?:dr|mr|ms|prof|engr)\b', caseSensitive: false),
    RegExp(r'\b(?:dr|mr|ms|mrs|prof|engr|hafiz)\.?\s', caseSensitive: false),
    _roomPattern,
    RegExp(r'\bLAB\s*\d|\bLab\s*-?\d', caseSensitive: false),
  ];
  for (final RegExp ending in endings) {
    final RegExpMatch? match = ending.firstMatch(name);
    if (match != null) {
      name = name.substring(0, match.start);
    }
  }
  name = name
      .replaceAll(RegExp(r'\(\s*[TLP]\s*\)', caseSensitive: false), ' ')
      .replaceAll(RegExp(r'^\s*-?\s*\(?[TL]\)?\s+', caseSensitive: false), ' ')
      .replaceAll(RegExp(r'^\s*L\s+', caseSensitive: false), ' ')
      .replaceAll(RegExp(r'\(QR\d\)|\(QR\d-.*', caseSensitive: false), ' ');
  final String cleaned = _normalizeText(name)
      .replaceAll(RegExp(r'^[\s\-(,]+|[\s\-(,]+$'), '');
  return cleaned.isEmpty ? null : cleaned;
}

/// Detects lecture or lab markers, e.g. `(P)` and `ADBMS Lab` mean lab.
String _sessionType(String text) {
  if (RegExp(
    r'\(\s*T\s*\)|-\s*\(?T\)?(?![a-z])',
    caseSensitive: false,
  ).hasMatch(text)) {
    return 'lecture';
  }
  if (RegExp(
    r'\(\s*[LP]\s*\)|-\s*\(?L\)?(?![a-z])|'
    r'\d{3}\s*-?\s*L\b|\bLab\b(?!\s*-?\s*\d)|\bPractical',
    caseSensitive: false,
  ).hasMatch(text)) {
    return 'lab';
  }
  return 'lecture';
}

/// Returns the last room token, e.g. `R21` becomes `R021`.
String? findTimetableRoom(String text) {
  final List<RegExpMatch> matches = _roomPattern.allMatches(text).toList();
  if (matches.isEmpty) {
    return null;
  }
  final RegExpMatch match = matches.last;
  final String? roomNumber = match.group(1);
  if (roomNumber != null) {
    return 'R${roomNumber.padLeft(3, '0')}';
  }
  final String labNumber = int.parse(match.group(2)!).toString();
  final String? labRoom = match.group(3);
  final String? extra = match.group(4);
  return 'Lab $labNumber'
      '${labRoom == null ? '' : ' (R$labRoom)'}'
      '${extra == null ? '' : ' + $extra'}';
}

/// Extracts a titled instructor name, e.g. `(dr. Adeel)` becomes `Dr. Adeel`.
String? _findTeacher(String text) {
  final RegExp titlePattern = RegExp(
    r'\b(Dr|Mrs|Mr|Ms|Miss|Prof|Engr|Eng|Hafiz)\b\.?\s*,?\s*',
    caseSensitive: false,
  );
  final RegExpMatch? titleMatch = titlePattern.firstMatch(text);
  if (titleMatch == null) {
    return null;
  }
  final String source = text.substring(titleMatch.end);
  final List<RegExp> endings = [
    RegExp(r'[()]'),
    _roomPattern,
    RegExp(r'Lab', caseSensitive: false),
  ];
  int end = source.length;
  for (final RegExp ending in endings) {
    final RegExpMatch? match = ending.firstMatch(source);
    if (match != null && match.start < end) {
      end = match.start;
    }
  }
  final String name = _normalizeText(source.substring(0, end))
      .replaceAll(RegExp(r'^[,.\s-]+|[,.\s-]+$'), '');
  if (name.isEmpty) {
    return null;
  }
  final String title = _capitalize(titleMatch.group(1)!);
  return '$title. $name';
}

/// Detects a weekday in a cell, e.g. text beginning `Wednesday` returns 3.
int? _weekdayNumber(String text) {
  final String value = text.trim().toLowerCase();
  const Map<String, int> days = {
    'mon': DateTime.monday,
    'tue': DateTime.tuesday,
    'wed': DateTime.wednesday,
    'thu': DateTime.thursday,
    'fri': DateTime.friday,
    'sat': DateTime.saturday,
    'sun': DateTime.sunday,
  };
  for (final MapEntry<String, int> entry in days.entries) {
    if (value.startsWith(entry.key)) {
      return entry.value;
    }
  }
  return null;
}

/// Normalizes whitespace and newlines, e.g. `Parallel\nDistributed` to one line.
String _normalizeText(String value) {
  return value.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Returns a trimmed cell value, or an empty string when the row is short.
String _cellAt(List<List<String?>> rows, int row, int column) {
  return _valueAt(rows[row], column);
}

/// Returns a trimmed cell value, or an empty string when the column is missing.
String _valueAt(List<String?> row, int column) {
  if (column < 0 || column >= row.length) {
    return '';
  }
  return _normalizeText(row[column] ?? '');
}

/// Reads an optional list-layout cell without treating blank text as a value.
String? _optionalCellAt(List<String?> row, int? column) {
  if (column == null) {
    return null;
  }
  final String value = _valueAt(row, column);
  return value.isEmpty ? null : value;
}

/// Detects a repeated class and time row, e.g. a merged course with another venue.
bool _isRepeatedListSlot(
  List<String?> current,
  List<String?> previous,
  Map<String, int> columns,
) {
  final String currentCourse = _valueAt(current, columns['course']!);
  final String previousCourse = _valueAt(previous, columns['course']!);
  final int? codeColumn = columns['code'];
  final String currentCode = codeColumn == null
      ? ''
      : _valueAt(current, codeColumn);
  final String previousCode = codeColumn == null
      ? ''
      : _valueAt(previous, codeColumn);
  final String currentBatch = _valueAt(current, columns['batch']!);
  final String previousBatch = _valueAt(previous, columns['batch']!);
  final int? timeColumn = columns['timetable'];
  final String currentTime = timeColumn == null
      ? ''
      : _valueAt(current, timeColumn);
  final String previousTime = timeColumn == null
      ? ''
      : _valueAt(previous, timeColumn);
  final bool sameCourse =
      currentCourse == previousCourse &&
      currentCode == previousCode &&
      (currentCourse.isNotEmpty || currentCode.isNotEmpty);
  final bool sameBatch =
      currentBatch.isEmpty ||
      previousBatch.isEmpty ||
      currentBatch == previousBatch;
  final bool sameTime =
      currentTime.isEmpty ||
      previousTime.isEmpty ||
      currentTime == previousTime;
  return sameCourse && sameBatch && sameTime;
}

/// Adds unique continuation details, e.g. a second venue, to the prior row.
void _joinContinuationRow(List<String?> current, List<String?> previous) {
  for (int column = 0; column < current.length; column++) {
    final String continuation = _valueAt(current, column);
    if (continuation.isEmpty) {
      continue;
    }
    final String existing = _valueAt(previous, column);
    if (existing.isEmpty) {
      previous[column] = continuation;
    } else if (existing != continuation) {
      previous[column] = '$existing $continuation';
    }
  }
}

/// Normalizes each row before parsing, e.g. ` BSCS  F23 ` becomes `BSCS F23`.
List<List<String?>> _normalizeRows(List<List<String?>> rows) {
  return [
    for (final List<String?> row in rows)
      [
        for (final String? value in row)
          value == null ? null : _normalizeText(value),
      ],
  ];
}

/// Converts a zero-based coordinate into an Excel address, e.g. (8, 20) is I21.
String _cellAddress(int column, int row) {
  int current = column + 1;
  String letters = '';
  while (current > 0) {
    final int remainder = (current - 1) % 26;
    letters = String.fromCharCode(65 + remainder) + letters;
    current = (current - 1) ~/ 26;
  }
  return '$letters${row + 1}';
}

/// Converts a title to sentence case, e.g. `DR` becomes `Dr`.
String _capitalize(String value) {
  final String lower = value.toLowerCase();
  return '${lower[0].toUpperCase()}${lower.substring(1)}';
}

/// Removes whitespace from program names, e.g. `PhD CS` becomes `PHDCS`.
String _normalizeProgram(String value) {
  return value.replaceAll(RegExp(r'\s+'), '').toUpperCase();
}

/// Keeps the list course label when present, otherwise uses its parsed name.
String? _cleanListCourseName(
  String courseText,
  String codeText,
  String? parsedName,
) {
  final String? code = _normalizeCode(codeText);
  String name = _normalizeText(courseText);
  if (code != null) {
    name = name.replaceFirst(
      RegExp(RegExp.escape(codeText), caseSensitive: false),
      '',
    );
  }
  name = name.replaceAll(RegExp(r'^[\s\-()]+|[\s\-()]+$'), '');
  return name.isEmpty ? parsedName : name;
}

class _ListHeader {
  final int row;
  final Map<String, int> columns;

  const _ListHeader({required this.row, required this.columns});
}

class _PendingGridSession {
  final String batch;
  final int day;
  final int startMinutes;
  int endMinutes;
  final String code;
  final String? name;
  final String type;
  String? room;
  final String? teacher;
  final List<String> cells;
  final String text;
  int lastColumn;

  _PendingGridSession({
    required this.batch,
    required this.day,
    required this.startMinutes,
    required this.endMinutes,
    required this.code,
    required this.name,
    required this.type,
    required this.room,
    required this.teacher,
    required this.cells,
    required this.text,
    required this.lastColumn,
  });

  /// Freezes adjacent grid cells into one session, e.g. 2 merged slots to 1.
  TimetableSession toSession() {
    return TimetableSession(
      batch: batch,
      day: day,
      start: _formatMinutes(startMinutes),
      end: _formatMinutes(endMinutes),
      code: code,
      name: name,
      type: type,
      room: room,
      teacher: teacher,
      cells: List<String>.unmodifiable(cells),
      text: text,
    );
  }
}
