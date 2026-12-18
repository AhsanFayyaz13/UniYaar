// Letters, GPA and CGPA (SPEC §6.3).
// Used by the Marks tab, What do I need?, Grades and the grading scale editor.
// Pure functions only: no Flutter, database or network code.

import '../models/grade_row.dart';
import '../models/prev_semester.dart';

/// A tiny tolerance for comparing decimals.
const double _epsilon = 1e-9;

/// Grades that are left out of GPA and CGPA (IIUI Ch. 2, Sec. 4, cl. 3).
const List<String> gradesLeftOut = ['W', 'I'];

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
    if (percent + _epsilon >= row.minPercent) {
      return row;
    }
  }
  return null;
}

/// Finds a scale row by its letter, e.g. "B+". Returns null if it isn't there.
GradeRow? rowForLetter(String letter, List<GradeRow> scale) {
  for (final GradeRow row in scale) {
    if (row.letter == letter) {
      return row;
    }
  }
  return null;
}

/// One course as GPA sees it: its credit hours and grade points.
class GpaCourse {
  final double credits;

  /// Grade points, e.g. 2.50 for C+. Null when the course is left out
  /// (grade W or I, or no marks and no actual grade yet).
  final double? points;

  const GpaCourse({required this.credits, required this.points});
}

/// Works out a course's grade points.
///
/// The actual grade, once entered, overrides the projection (SPEC §6.2).
/// W and I give null (left out of GPA). Without an actual grade, the letter of
/// the current % is used; with no marks at all, null.
/// Example: actual null, current 65.5% → C+ → 2.50. Actual "W" → null.
double? gradePointsFor({
  required String? actualGrade,
  required double? currentPercent,
  required List<GradeRow> scale,
}) {
  if (actualGrade != null) {
    if (gradesLeftOut.contains(actualGrade)) {
      return null;
    }
    final GradeRow? row = rowForLetter(actualGrade, scale);
    return row?.points;
  }
  if (currentPercent == null) {
    return null;
  }
  final GradeRow? row = letterFor(currentPercent, scale);
  return row?.points;
}

/// The result of adding up one semester's courses.
class GpaResult {
  /// Σ (points × credits) over the counted courses.
  final double qualityPoints;

  /// Σ credits over the counted courses.
  final double credits;

  const GpaResult({required this.qualityPoints, required this.credits});

  /// qualityPoints / credits, or null when no course is counted yet.
  double? get gpa {
    if (credits <= 0) {
      return null;
    }
    return qualityPoints / credits;
  }
}

/// GPA = Σ (points × credits) / Σ credits, over courses whose points are known
/// (courses with grade W or I, or with no marks yet, are left out).
///
/// Example: PDC 3 cr C+ (2.50), MAD 4 cr A (4.00), OS 3 cr W
/// → (7.5 + 16) / 7 = 3.357… → shown as 3.36.
GpaResult gpaOf(List<GpaCourse> courses) {
  double qualityPoints = 0;
  double credits = 0;
  for (final GpaCourse course in courses) {
    final double? points = course.points;
    if (points == null || course.credits <= 0) {
      continue;
    }
    qualityPoints = qualityPoints + points * course.credits;
    credits = credits + course.credits;
  }
  return GpaResult(qualityPoints: qualityPoints, credits: credits);
}

/// Adds up previous semesters (or one transcript line) as Σ prevGpa × prevCredits.
///
/// Per semester or as one line from the transcript gives the same total:
/// semesters 3.00 × 18 and 3.50 × 18 → 117 points over 36 credits,
/// the same as one line "CGPA 3.25 over 36 credits".
GpaResult previousTotals(List<PrevSemester> semesters) {
  double qualityPoints = 0;
  double credits = 0;
  for (final PrevSemester semester in semesters) {
    if (semester.creditHours <= 0) {
      continue;
    }
    qualityPoints = qualityPoints + semester.gpa * semester.creditHours;
    credits = credits + semester.creditHours;
  }
  return GpaResult(qualityPoints: qualityPoints, credits: credits);
}

/// CGPA = (Σ prevGpa × prevCredits + Σ points × credits)
///        / (Σ prevCredits + Σ credits).
///
/// Example: previous 117 points over 36 credits, this semester 23.5 over 7
/// → 140.5 / 43 = 3.267… → shown as 3.27. Returns null with no credits at all.
double? cgpaOf(GpaResult previous, GpaResult current) {
  final double credits = previous.credits + current.credits;
  if (credits <= 0) {
    return null;
  }
  return (previous.qualityPoints + current.qualityPoints) / credits;
}

/// How serious a projected CGPA is under IIUI rules (SPEC §6.0, §6.3).
enum ProbationLevel { none, probation, cancellation }

/// CGPA below 2.00 is the probation range; below 1.00 admission can be cancelled.
///
/// Example: 2.00 → none, 1.99 → probation, 0.99 → cancellation.
ProbationLevel probationLevel(double cgpa) {
  if (cgpa < 1.0 - _epsilon) {
    return ProbationLevel.cancellation;
  }
  if (cgpa < 2.0 - _epsilon) {
    return ProbationLevel.probation;
  }
  return ProbationLevel.none;
}

/// Checks a grading scale before it is saved. Returns a problem to show,
/// or null when the scale is fine.
///
/// Rules: at least one row, letters filled in and unique, min % from 0 to 100,
/// points from 0 to 4, and one row starting at 0% so every % gets a letter.
/// Example: the IIUI table (A 80 … F 0) → null.
String? checkGradeScale(List<GradeRow> rows) {
  if (rows.isEmpty) {
    return 'Add at least one grade.';
  }
  final List<String> seen = [];
  bool hasZero = false;
  for (final GradeRow row in rows) {
    final String letter = row.letter.trim();
    if (letter.isEmpty) {
      return 'Every row needs a letter.';
    }
    if (gradesLeftOut.contains(letter)) {
      return '$letter is used for withdrawn or incomplete courses.';
    }
    if (seen.contains(letter)) {
      return '$letter is in the table twice.';
    }
    seen.add(letter);
    if (row.minPercent < 0 || row.minPercent > 100) {
      return 'Min % for $letter must be from 0 to 100.';
    }
    if (row.points < 0 || row.points > 4) {
      return 'Points for $letter must be from 0 to 4.';
    }
    if (row.minPercent.abs() < _epsilon) {
      hasZero = true;
    }
  }
  if (!hasZero) {
    return 'One grade must start at 0% (usually F).';
  }
  return null;
}
