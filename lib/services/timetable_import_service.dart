// Picks import files and converts workbook sheets to parser-ready grids.

import 'dart:convert';
import 'dart:typed_data';

import 'package:excel_community/excel_community.dart';
import 'package:file_picker/file_picker.dart';

import '../logic/bus_import_parser.dart';
import '../logic/exam_sheet_parser.dart';
import '../logic/timetable_parser.dart';

class PickedImportFile {
  final String name;
  final Uint8List bytes;

  const PickedImportFile({required this.name, required this.bytes});
}

class ParsedTimetableSheet {
  final String name;
  final List<List<String?>> rows;
  final TimetableParseResult result;

  const ParsedTimetableSheet({
    required this.name,
    required this.rows,
    required this.result,
  });
}

class ParsedExamSheet {
  final String name;
  final ExamSheetParseResult result;

  const ParsedExamSheet({required this.name, required this.result});
}

class ImportGridSheet {
  final String name;
  final List<List<String?>> rows;

  const ImportGridSheet({required this.name, required this.rows});
}

class ParsedBusSheet {
  final String name;
  final BusImportResult result;

  const ParsedBusSheet({required this.name, required this.result});
}

class TimetableImportService {
  const TimetableImportService();

  /// Opens the native picker for supported files, returning null when canceled.
  Future<PickedImportFile?> pickFile() async {
    final List<PlatformFile> files = await FilePicker.pickFiles(
      dialogTitle: 'Choose a timetable, exam date sheet, or bus list',
      type: FileType.custom,
      allowedExtensions: const ['xlsx', 'xls', 'csv'],
    );
    if (files.isEmpty) {
      return null;
    }
    final PlatformFile file = files.first;
    return PickedImportFile(name: file.name, bytes: await file.readAsBytes());
  }

  /// Reads every sheet and ranks recognized timetable layouts by parsed content.
  List<ParsedTimetableSheet> parseTimetableFile({
    required String fileName,
    required List<int> bytes,
  }) {
    final List<ParsedTimetableSheet> candidates = [];
    final List<String> rejectedSheets = [];
    for (final ImportGridSheet sheet in readGrids(
      fileName: fileName,
      bytes: bytes,
    )) {
      try {
        candidates.add(
          ParsedTimetableSheet(
            name: sheet.name,
            rows: sheet.rows,
            result: parseTimetableSheet(sheet.rows),
          ),
        );
      } on FormatException catch (error) {
        rejectedSheets.add('${sheet.name}: ${error.message}');
      }
    }
    if (candidates.isEmpty) {
      throw FormatException(
        'No timetable layout was recognized. ${rejectedSheets.join('; ')}',
      );
    }
    candidates.sort(
      (ParsedTimetableSheet first, ParsedTimetableSheet second) =>
          _timetableScore(second.result)
              .compareTo(_timetableScore(first.result)),
    );
    return candidates;
  }

  /// Parses recognized exam sheets and ranks them by the number of exam rows.
  List<ParsedExamSheet> parseExamFile({
    required String fileName,
    required List<int> bytes,
  }) {
    final List<ParsedExamSheet> candidates = [];
    final List<String> rejectedSheets = [];
    for (final ImportGridSheet sheet in readGrids(
      fileName: fileName,
      bytes: bytes,
    )) {
      try {
        final ExamSheetParseResult result = parseExamSheet(sheet.rows);
        if (result.exams.isNotEmpty) {
          candidates.add(ParsedExamSheet(name: sheet.name, result: result));
        }
      } on FormatException catch (error) {
        rejectedSheets.add('${sheet.name}: ${error.message}');
      }
    }
    if (candidates.isEmpty) {
      throw FormatException(
        'No exam date sheet was recognized. ${rejectedSheets.join('; ')}',
      );
    }
    candidates.sort(
      (ParsedExamSheet first, ParsedExamSheet second) =>
          second.result.exams.length.compareTo(first.result.exams.length),
    );
    return candidates;
  }

  /// Parses and ranks workbook sheets with the Route · Direction · Stop · Time · Days headers.
  List<ParsedBusSheet> parseBusFile({
    required String fileName,
    required List<int> bytes,
  }) {
    final List<ParsedBusSheet> candidates = [];
    final List<String> rejectedSheets = [];
    for (final ImportGridSheet sheet in readGrids(
      fileName: fileName,
      bytes: bytes,
    )) {
      try {
        final BusImportResult result = parseBusSheet(sheet.rows);
        if (result.departures.isNotEmpty) {
          candidates.add(ParsedBusSheet(name: sheet.name, result: result));
        }
      } on FormatException catch (error) {
        rejectedSheets.add('${sheet.name}: ${error.message}');
      }
    }
    if (candidates.isEmpty) {
      throw FormatException(
        'No bus list was recognized. ${rejectedSheets.join('; ')}',
      );
    }
    candidates.sort(
      (ParsedBusSheet first, ParsedBusSheet second) => second
          .result
          .departures
          .length
          .compareTo(first.result.departures.length),
    );
    return candidates;
  }

  /// Reads CSV or Excel worksheets into grids shared by timetable, exam and bus import.
  List<ImportGridSheet> readGrids({
    required String fileName,
    required List<int> bytes,
  }) {
    final String extension = _extension(fileName);
    if (extension == 'csv') {
      return [
        ImportGridSheet(name: fileName, rows: _parseCsv(utf8.decode(bytes))),
      ];
    }
    if (extension != 'xlsx' && extension != 'xls') {
      throw FormatException('Unsupported import file: $fileName');
    }

    final Excel workbook = Excel.decodeBytes(bytes);
    return [
      for (final MapEntry<String, Sheet> entry in workbook.tables.entries)
        ImportGridSheet(
          name: entry.key,
          rows: _sheetToGrid(workbook, entry.value),
        ),
    ];
  }
}

/// Returns the lower-case extension, e.g. `timetable.XLSX` becomes `xlsx`.
String _extension(String fileName) {
  final int dot = fileName.lastIndexOf('.');
  return dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
}

/// Scores a candidate by class rows first, then available batch choices.
int _timetableScore(TimetableParseResult result) {
  return result.sessions.length * 10 + result.batches.length;
}

/// Converts Excel cells to normalized text and propagates merged-cell values.
List<List<String?>> _sheetToGrid(Excel workbook, Sheet sheet) {
  final List<List<String?>> grid = [
    for (final List<Data?> row in sheet.rows)
      [for (final Data? cell in row) _cellText(cell)],
  ];
  for (final String mergedRange in workbook.getMergedCells(sheet.sheetName)) {
    final List<String> coordinates = mergedRange.split(':');
    final CellIndex start = CellIndex.indexByString(coordinates.first);
    final CellIndex end = CellIndex.indexByString(coordinates.last);
    final String? topLeftValue = grid[start.rowIndex][start.columnIndex];
    for (int row = start.rowIndex; row <= end.rowIndex; row++) {
      for (
        int column = start.columnIndex;
        column <= end.columnIndex;
        column++
      ) {
        grid[row][column] = topLeftValue;
      }
    }
  }
  return grid;
}

/// Formats values using Excel cell number formats, e.g. a time fraction.
String? _cellText(Data? cell) {
  final CellValue? value = cell?.value;
  if (value == null) {
    return null;
  }
  final String text = value.write(cell?.cellStyle?.numberFormat);
  final String normalized = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return normalized.isEmpty ? null : normalized;
}

/// Splits quoted CSV fields and reports malformed unterminated quoted cells.
List<List<String?>> _parseCsv(String source) {
  final String text = source.replaceFirst('\uFEFF', '');
  final List<List<String?>> rows = [];
  final List<String?> row = [];
  final StringBuffer field = StringBuffer();
  bool quoted = false;

  void finishField() {
    final String value = field.toString().trim();
    row.add(value.isEmpty ? null : value);
    field.clear();
  }

  void finishRow() {
    finishField();
    if (row.any((String? value) => value != null)) {
      rows.add(List<String?>.from(row));
    }
    row.clear();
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
    if (!quoted && character == ',') {
      finishField();
      continue;
    }
    if (!quoted && (character == '\n' || character == '\r')) {
      finishRow();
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
    throw const FormatException('CSV contains an unterminated quoted cell.');
  }
  if (field.isNotEmpty || row.isNotEmpty) {
    finishRow();
  }
  return rows;
}
