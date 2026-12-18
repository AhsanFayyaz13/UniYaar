// Tests letters, GPA, CGPA, probation and grading scale checks (SPEC §6.3, §14).

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/gpa.dart';
import 'package:uniyaar/models/grade_row.dart';
import 'package:uniyaar/models/prev_semester.dart';
import 'package:uniyaar/utils/constants.dart';

void main() {
  final List<GradeRow> iiuiScale = [
    for (final GradePresetRow row in iiuiGradeScale)
      GradeRow(
        letter: row.letter,
        minPercent: row.minPercent,
        points: row.points,
      ),
  ];

  group('gradePointsFor', () {
    test('Uses the letter of the current % as the projection', () {
      expect(
        gradePointsFor(
          actualGrade: null,
          currentPercent: 65.5,
          scale: iiuiScale,
        ),
        2.5,
      );
    });

    test('The actual grade overrides the projection', () {
      expect(
        gradePointsFor(
          actualGrade: 'A',
          currentPercent: 65.5,
          scale: iiuiScale,
        ),
        4.0,
      );
    });

    test('W and I are left out', () {
      expect(
        gradePointsFor(actualGrade: 'W', currentPercent: 90, scale: iiuiScale),
        isNull,
      );
      expect(
        gradePointsFor(actualGrade: 'I', currentPercent: 90, scale: iiuiScale),
        isNull,
      );
    });

    test('No marks and no actual grade gives nothing to count', () {
      expect(
        gradePointsFor(
          actualGrade: null,
          currentPercent: null,
          scale: iiuiScale,
        ),
        isNull,
      );
    });
  });

  test('GPA leaves out W: (2.5×3 + 4×4) / 7 = 3.36', () {
    final GpaResult result = gpaOf(const [
      GpaCourse(credits: 3, points: 2.5),
      GpaCourse(credits: 4, points: 4.0),
      GpaCourse(credits: 3, points: null), // W
    ]);
    expect(result.credits, 7);
    expect(result.qualityPoints, closeTo(23.5, 1e-9));
    expect(result.gpa, closeTo(3.357, 1e-3));
  });

  test('GPA with no counted courses is null', () {
    expect(gpaOf(const []).gpa, isNull);
  });

  group('CGPA', () {
    const GpaResult current = GpaResult(qualityPoints: 23.5, credits: 7);

    test('Per-semester rows and one transcript line give the same CGPA', () {
      final GpaResult perSemester = previousTotals(const [
        PrevSemester(name: 'Fall 2025', gpa: 3.0, creditHours: 18),
        PrevSemester(name: 'Spring 2026', gpa: 3.5, creditHours: 18),
      ]);
      final GpaResult transcript = previousTotals(const [
        PrevSemester(name: 'Transcript so far', gpa: 3.25, creditHours: 36),
      ]);
      expect(perSemester.qualityPoints, closeTo(117, 1e-9));
      expect(transcript.qualityPoints, closeTo(117, 1e-9));
      // 140.5 / 43 = 3.267…
      expect(cgpaOf(perSemester, current), closeTo(3.267, 1e-3));
      expect(cgpaOf(transcript, current), cgpaOf(perSemester, current));
    });

    test('No previous semesters: CGPA equals this GPA', () {
      expect(
        cgpaOf(previousTotals(const []), current),
        closeTo(current.gpa!, 1e-9),
      );
    });

    test('No credits at all gives no CGPA', () {
      expect(
        cgpaOf(
          previousTotals(const []),
          const GpaResult(qualityPoints: 0, credits: 0),
        ),
        isNull,
      );
    });
  });

  test('Probation thresholds: 2.00 ok, 1.99 probation, 0.99 cancellation', () {
    expect(probationLevel(2.0), ProbationLevel.none);
    expect(probationLevel(1.99), ProbationLevel.probation);
    expect(probationLevel(1.0), ProbationLevel.probation);
    expect(probationLevel(0.99), ProbationLevel.cancellation);
  });

  group('checkGradeScale', () {
    test('The IIUI table is fine', () {
      expect(checkGradeScale(iiuiScale), isNull);
    });

    test('Finds duplicate letters, a missing 0% row and W/I', () {
      expect(
        checkGradeScale(const [
          GradeRow(letter: 'A', minPercent: 80, points: 4),
          GradeRow(letter: 'A', minPercent: 0, points: 0),
        ]),
        'A is in the table twice.',
      );
      expect(
        checkGradeScale(const [
          GradeRow(letter: 'A', minPercent: 80, points: 4),
        ]),
        'One grade must start at 0% (usually F).',
      );
      expect(
        checkGradeScale(const [
          GradeRow(letter: 'W', minPercent: 0, points: 0),
        ]),
        'W is used for withdrawn or incomplete courses.',
      );
    });
  });
}
