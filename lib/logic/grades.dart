// Course marks and "What do I need?" (SPEC §6.2).
// Used by the Marks tab in Course detail, What do I need? and Grades.
// Pure functions only: no Flutter, database or network code.

import '../models/component.dart';
import '../models/mark.dart';

/// A tiny tolerance for comparing decimals (e.g. 94.50000000001 is 94.5).
const double _epsilon = 1e-9;

/// Average of one component's marks: Σ obtained / Σ total.
///
/// Returns null when the component has no marks yet (it is "remaining").
/// Example: Quiz 1 6/10 and Quiz 2 8/10 → 14 / 20 = 0.70.
double? componentAverage(List<Mark> marks) {
  if (marks.isEmpty) {
    return null;
  }
  double obtained = 0;
  double total = 0;
  for (final Mark mark in marks) {
    obtained = obtained + mark.obtained;
    total = total + mark.total;
  }
  if (total <= 0) {
    return null;
  }
  return obtained / total;
}

/// Adds up the weights of all components.
///
/// The weights should total 100. Example: Sessional 25 + Mid 25 + Final 50 = 100.
double totalWeight(List<Component> components) {
  double total = 0;
  for (final Component component in components) {
    total = total + component.weight;
  }
  return total;
}

/// The result of adding up a course's marks (SPEC §6.2).
class MarksSummary {
  /// Σ weight of components that have at least one mark.
  final double doneWeight;

  /// Σ (weight × average) over marked components, in course percent points.
  final double earned;

  /// 100 − doneWeight.
  final double remainingWeight;

  /// earned / doneWeight × 100, or null when nothing is marked yet.
  final double? currentPercent;

  /// Components without any marks, in their saved order.
  final List<Component> remaining;

  const MarksSummary({
    required this.doneWeight,
    required this.earned,
    required this.remainingWeight,
    required this.currentPercent,
    required this.remaining,
  });
}

/// Adds up a course's marks.
///
/// For each component with marks: earned_c = weight × average.
/// doneWeight = Σ weight of marked components; earned = Σ earned_c;
/// remainingWeight = 100 − doneWeight; current % = earned / doneWeight × 100.
///
/// Example (PDC): Quizzes 15 at 70%, Assignments 10 at 90%, Mid 25 at 53%
/// → earned 10.5 + 9 + 13.25 = 32.75 from doneWeight 50 → current 65.5%.
MarksSummary summarizeMarks(List<Component> components, List<Mark> marks) {
  double doneWeight = 0;
  double earned = 0;
  final List<Component> remaining = [];

  for (final Component component in components) {
    final List<Mark> componentMarks = [];
    for (final Mark mark in marks) {
      if (mark.componentId == component.id) {
        componentMarks.add(mark);
      }
    }

    final double? average = componentAverage(componentMarks);
    if (average == null) {
      remaining.add(component);
    } else {
      doneWeight = doneWeight + component.weight;
      earned = earned + component.weight * average;
    }
  }

  double? currentPercent;
  if (doneWeight > 0) {
    currentPercent = earned / doneWeight * 100;
  }

  return MarksSummary(
    doneWeight: doneWeight,
    earned: earned,
    remainingWeight: 100 - doneWeight,
    currentPercent: currentPercent,
    remaining: remaining,
  );
}

/// What a row of the "What do I need?" table says.
enum NeededKind { secured, notPossible, needed }

/// One row of the "What do I need?" table for one letter.
class NeededResult {
  final NeededKind kind;

  /// The % needed on the remaining work (only when kind is needed).
  final double? percent;

  /// Marks needed on the one remaining component with a planned total,
  /// e.g. 95 (out of 100). Null when that can't be worked out.
  final int? marks;

  /// The planned total the marks are out of, e.g. 100.
  final double? outOf;

  const NeededResult({
    required this.kind,
    this.percent,
    this.marks,
    this.outOf,
  });
}

/// The % needed on the remaining work to reach a letter's minimum.
///
/// need = (minPercent − earned) / remainingWeight × 100.
/// need ≤ 0 → "Secured"; need > 100 → "Not possible".
/// If exactly one remaining component has a planned total P,
/// marks = ceil(need / 100 × P).
/// When remainingWeight is 0 the caller shows the final letter instead,
/// so this returns secured or notPossible from the earned total.
///
/// Example (PDC): earned 32.75, remaining Final (weight 50, out of 100).
/// A (80): (80 − 32.75) / 50 × 100 = 94.5% → 95/100.
/// To pass (D, 50): (50 − 32.75) / 50 × 100 = 34.5% → 35/100.
NeededResult neededFor(double minPercent, MarksSummary summary) {
  if (summary.remainingWeight <= _epsilon) {
    if (summary.earned + _epsilon >= minPercent) {
      return const NeededResult(kind: NeededKind.secured);
    }
    return const NeededResult(kind: NeededKind.notPossible);
  }

  final double need =
      (minPercent - summary.earned) / summary.remainingWeight * 100;

  if (need <= _epsilon) {
    return const NeededResult(kind: NeededKind.secured);
  }
  if (need > 100 + _epsilon) {
    return const NeededResult(kind: NeededKind.notPossible);
  }

  // Find the remaining components that have a planned total.
  final List<Component> withTotal = [];
  for (final Component component in summary.remaining) {
    if (component.plannedTotal != null && component.plannedTotal! > 0) {
      withTotal.add(component);
    }
  }

  if (withTotal.length != 1) {
    return NeededResult(kind: NeededKind.needed, percent: need);
  }

  final double plannedTotal = withTotal.single.plannedTotal!;
  // Subtract the tolerance first so 85.0000000001 rounds up to 85, not 86.
  final int marks = (need / 100 * plannedTotal - _epsilon).ceil();
  return NeededResult(
    kind: NeededKind.needed,
    percent: need,
    marks: marks,
    outOf: plannedTotal,
  );
}
