// Letters, GPA and CGPA (SPEC §6.3).
// Used by the Marks tab, What do I need? and Grades.
// Pure functions only: no Flutter, database or network code.
// This step adds letterFor; GPA and CGPA come in the Grades step (SPEC §17).

import '../models/grade_row.dart';

/// Finds the letter for a percentage.
///
/// Sort the scale by minimum (highest first) and take the first row where
/// percent ≥ min.
/// Example (IIUI scale): 79.99% → B+ (min 75), 80% → A (min 80), 65.5% → C+.
/// Returns null when the scale is empty.
GradeRow? letterFor(double percent, List<GradeRow> scale) {
  final List<GradeRow> sorted = List<GradeRow>.of(scale);
  sorted.sort((GradeRow a, GradeRow b) => b.minPercent.compareTo(a.minPercent));

  for (final GradeRow row in sorted) {
    // The tiny tolerance stops 79.9999999999 (a rounding error for 80) from
    // dropping to B+.
    if (percent + 1e-9 >= row.minPercent) {
      return row;
    }
  }
  return null;
}
