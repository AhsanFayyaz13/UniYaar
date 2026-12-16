// Loads real Excel fixtures and expands merged cells into parser-ready grids.

import 'dart:io';

import 'package:excel_community/excel_community.dart';

/// Reads a workbook below `test/fixtures`, for example the IIUI date sheet.
Excel loadExcelFixture(String fileName) {
  final File file = File('test/fixtures/$fileName');
  return Excel.decodeBytes(file.readAsBytesSync());
}

/// Converts a sheet to trimmed strings and copies merged top-left values down.
List<List<String?>> excelSheetToGrid(Excel workbook, Sheet sheet) {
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

/// Formats cell data according to its Excel number format, e.g. a time fraction.
String? _cellText(Data? cell) {
  final CellValue? value = cell?.value;
  if (value == null) {
    return null;
  }
  final String text = value.write(cell?.cellStyle?.numberFormat);
  final String normalized = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return normalized.isEmpty ? null : normalized;
}
