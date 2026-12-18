// Reads CSV files for the timetable, exam date sheet and bus imports
// (SPEC §6.8, §6.12). Pure functions, no Flutter imports.
// Handles the ways real CSV files differ: UTF-8 or Windows (Excel) encoding,
// comma / semicolon / tab separators, quoted cells and blank lines.

import 'dart:convert';

/// Turns the bytes of a CSV file into text.
/// Rule: try UTF-8 first (with or without a byte order mark). If the bytes
/// aren't valid UTF-8, the file was saved by Excel on Windows, so read it as
/// Windows-1252.
/// Example: the byte 0x96 is an en dash "–" in Windows-1252.
String decodeCsvBytes(List<int> bytes) {
  try {
    return utf8.decode(bytes).replaceFirst('\uFEFF', '');
  } on FormatException {
    final StringBuffer text = StringBuffer();
    for (final int byte in bytes) {
      final int? special = _windows1252[byte];
      text.writeCharCode(special ?? byte);
    }
    return text.toString();
  }
}

/// Splits CSV text into rows of cells. Empty cells are null.
/// Rules:
/// - the separator is whichever of `,` `;` or tab appears most in the first
///   line (Excel uses `;` in some countries)
/// - a cell in double quotes can contain separators and line breaks, and
///   `""` inside it is one `"`
/// - each cell is cleaned like an Excel cell: line breaks and repeated
///   spaces become one space, and the ends are trimmed (a timetable cell
///   "PDC⏎Dr. Tariq⏎R134" becomes "PDC Dr. Tariq R134")
/// - blank lines are kept as empty rows, so row numbers (and cell addresses
///   like I77) match the original spreadsheet; blank lines at the very end
///   are dropped
/// Example: `Day,Time\r\n\r\nMon,"8:30, 9:25"` → [[Day, Time], [], [Mon, "8:30, 9:25"]].
/// Throws a [FormatException] if a quoted cell is never closed.
List<List<String?>> parseCsv(String text) {
  final String separator = detectCsvSeparator(text);
  final List<List<String?>> rows = [];
  List<String?> row = [];
  final StringBuffer field = StringBuffer();
  bool quoted = false;

  void finishField() {
    final String value = field
        .toString()
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    row.add(value.isEmpty ? null : value);
    field.clear();
  }

  void finishRow() {
    finishField();
    final bool blank = row.every((String? value) => value == null);
    rows.add(blank ? <String?>[] : row);
    row = [];
  }

  for (int index = 0; index < text.length; index++) {
    final String character = text[index];
    if (character == '"') {
      if (quoted && index + 1 < text.length && text[index + 1] == '"') {
        field.write('"');
        index++;
      } else {
        quoted = !quoted;
      }
      continue;
    }
    if (!quoted && character == separator) {
      finishField();
      continue;
    }
    if (!quoted && (character == '\n' || character == '\r')) {
      finishRow();
      // \r\n (Windows line ending) is one line break, not two.
      if (character == '\r' &&
          index + 1 < text.length &&
          text[index + 1] == '\n') {
        index++;
      }
      continue;
    }
    field.write(character);
  }
  if (quoted) {
    throw const FormatException(
      'A cell starts with " but never ends. Open the file in Excel and save '
      'it again as CSV or .xlsx.',
    );
  }
  if (field.isNotEmpty || row.isNotEmpty) {
    finishRow();
  }

  // Drop blank lines at the end of the file.
  while (rows.isNotEmpty && rows.last.isEmpty) {
    rows.removeLast();
  }
  return rows;
}

/// Picks the separator used in the first line: `,`, `;` or tab.
/// Separators inside double quotes don't count. Comma wins a tie.
/// Example: `Day;Time;Course` → `;`.
String detectCsvSeparator(String text) {
  int commas = 0;
  int semicolons = 0;
  int tabs = 0;
  bool quoted = false;
  for (int index = 0; index < text.length; index++) {
    final String character = text[index];
    if (character == '"') {
      quoted = !quoted;
    } else if (!quoted && (character == '\n' || character == '\r')) {
      break;
    } else if (!quoted && character == ',') {
      commas++;
    } else if (!quoted && character == ';') {
      semicolons++;
    } else if (!quoted && character == '\t') {
      tabs++;
    }
  }
  if (semicolons > commas && semicolons >= tabs) {
    return ';';
  }
  if (tabs > commas && tabs > semicolons) {
    return '\t';
  }
  return ',';
}

/// The Windows-1252 bytes 0x80–0x9F that differ from Latin-1, e.g. smart
/// quotes and dashes that Excel writes. Every other byte is the same number
/// in Unicode.
const Map<int, int> _windows1252 = {
  0x80: 0x20AC, // €
  0x82: 0x201A, // ‚
  0x83: 0x0192, // ƒ
  0x84: 0x201E, // „
  0x85: 0x2026, // …
  0x86: 0x2020, // †
  0x87: 0x2021, // ‡
  0x88: 0x02C6, // ˆ
  0x89: 0x2030, // ‰
  0x8A: 0x0160, // Š
  0x8B: 0x2039, // ‹
  0x8C: 0x0152, // Œ
  0x8E: 0x017D, // Ž
  0x91: 0x2018, // '
  0x92: 0x2019, // '
  0x93: 0x201C, // "
  0x94: 0x201D, // "
  0x95: 0x2022, // •
  0x96: 0x2013, // –
  0x97: 0x2014, // —
  0x98: 0x02DC, // ˜
  0x99: 0x2122, // ™
  0x9A: 0x0161, // š
  0x9B: 0x203A, // ›
  0x9C: 0x0153, // œ
  0x9E: 0x017E, // ž
  0x9F: 0x0178, // Ÿ
};
