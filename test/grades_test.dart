// Tests course marks, current % and "What do I need?" (SPEC §6.2, §14).

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/gpa.dart';
import 'package:uniyaar/logic/grades.dart';
import 'package:uniyaar/models/component.dart';
import 'package:uniyaar/models/grade_row.dart';
import 'package:uniyaar/models/mark.dart';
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

  // PDC from SPEC §6.2: Quizzes 15 + Assignments 10 + Mid 25 marked, Final left.
  const List<Component> pdcComponents = [
    Component(id: 1, courseId: 9, name: 'Quizzes', weight: 15, sort: 0),
    Component(id: 2, courseId: 9, name: 'Assignments', weight: 10, sort: 1),
    Component(
      id: 3,
      courseId: 9,
      name: 'Mid',
      weight: 25,
      plannedTotal: 50,
      sort: 2,
    ),
    Component(
      id: 4,
      courseId: 9,
      name: 'Final',
      weight: 50,
      plannedTotal: 100,
      sort: 3,
    ),
  ];
  const List<Mark> pdcMarks = [
    Mark(componentId: 1, title: 'Quiz 1', obtained: 6, total: 10),
    Mark(componentId: 1, title: 'Quiz 2', obtained: 8, total: 10),
    Mark(componentId: 2, title: 'Assignment 1', obtained: 18, total: 20),
    Mark(componentId: 3, title: 'Mid', obtained: 26.5, total: 50),
  ];

  group('componentAverage', () {
    test('Returns Σ obtained / Σ total', () {
      expect(componentAverage(pdcMarks.sublist(0, 2)), closeTo(0.70, 1e-9));
    });

    test('Returns null for a component without marks', () {
      expect(componentAverage(const []), isNull);
    });
  });

  test('totalWeight adds up the IIUI default split to 100', () {
    expect(totalWeight(pdcComponents), 100);
  });

  group('summarizeMarks', () {
    test('PDC example: 32.75 earned from 50 done is 65.5% (C+)', () {
      final MarksSummary summary = summarizeMarks(pdcComponents, pdcMarks);
      expect(summary.doneWeight, 50);
      expect(summary.earned, closeTo(32.75, 1e-9));
      expect(summary.remainingWeight, 50);
      expect(summary.currentPercent, closeTo(65.5, 1e-9));
      expect(summary.remaining.single.name, 'Final');
      expect(letterFor(summary.currentPercent!, iiuiScale)!.letter, 'C+');
      expect(letterFor(summary.currentPercent!, iiuiScale)!.points, 2.5);
    });

    test('No marks yet: no current % and everything remains', () {
      final MarksSummary summary = summarizeMarks(pdcComponents, const []);
      expect(summary.currentPercent, isNull);
      expect(summary.doneWeight, 0);
      expect(summary.remainingWeight, 100);
      expect(summary.remaining.length, 4);
    });
  });

  group('neededFor', () {
    final MarksSummary pdc = summarizeMarks(pdcComponents, pdcMarks);

    test('PDC example gives the marks needed on the Final', () {
      final Map<String, int> expected = {
        'A': 95,
        'B+': 85,
        'B': 75,
        'C': 55,
        'D': 35,
      };
      for (final MapEntry<String, int> entry in expected.entries) {
        final GradeRow row = iiuiScale.firstWhere(
          (GradeRow r) => r.letter == entry.key,
        );
        final NeededResult result = neededFor(row.minPercent, pdc);
        expect(result.kind, NeededKind.needed, reason: entry.key);
        expect(result.marks, entry.value, reason: entry.key);
        expect(result.outOf, 100);
      }
      expect(neededFor(80, pdc).percent, closeTo(94.5, 1e-9));
    });

    test('A letter already reached is Secured', () {
      expect(neededFor(0, pdc).kind, NeededKind.secured);
    });

    test('A letter out of reach is Not possible', () {
      const List<Mark> lowMarks = [
        Mark(componentId: 1, title: 'Quiz', obtained: 0, total: 10),
        Mark(componentId: 2, title: 'Assignment', obtained: 0, total: 10),
        Mark(componentId: 3, title: 'Mid', obtained: 0, total: 50),
      ];
      final MarksSummary summary = summarizeMarks(pdcComponents, lowMarks);
      // A needs (80 − 0) / 50 × 100 = 160% → Not possible.
      expect(neededFor(80, summary).kind, NeededKind.notPossible);
      // To pass needs exactly 100% → still possible.
      expect(neededFor(50, summary).marks, 100);
    });

    test('Two remaining components with no planned total give only a %', () {
      const List<Component> components = [
        Component(id: 1, courseId: 1, name: 'Sessional', weight: 25),
        Component(id: 2, courseId: 1, name: 'Mid', weight: 25),
        Component(id: 3, courseId: 1, name: 'Final', weight: 50),
      ];
      const List<Mark> marks = [
        Mark(componentId: 1, title: 'Quiz', obtained: 20, total: 25),
      ];
      final NeededResult result = neededFor(
        70,
        summarizeMarks(components, marks),
      );
      // (70 − 20) / 75 × 100 = 66.67%.
      expect(result.kind, NeededKind.needed);
      expect(result.percent, closeTo(66.6667, 1e-3));
      expect(result.marks, isNull);
    });

    test('Nothing remaining: Secured or Not possible from the final total', () {
      const List<Component> components = [
        Component(id: 1, courseId: 1, name: 'All', weight: 100),
      ];
      const List<Mark> marks = [
        Mark(componentId: 1, title: 'All', obtained: 72, total: 100),
      ];
      final MarksSummary summary = summarizeMarks(components, marks);
      expect(summary.remainingWeight, 0);
      expect(neededFor(70, summary).kind, NeededKind.secured);
      expect(neededFor(75, summary).kind, NeededKind.notPossible);
    });
  });

  group('letterFor', () {
    test('79.99% is B+ and 80% is A', () {
      expect(letterFor(79.99, iiuiScale)!.letter, 'B+');
      expect(letterFor(80, iiuiScale)!.letter, 'A');
    });

    test('Below 50% is F', () {
      expect(letterFor(49.9, iiuiScale)!.letter, 'F');
    });

    test('An empty scale gives no letter', () {
      expect(letterFor(90, const []), isNull);
    });
  });
}
