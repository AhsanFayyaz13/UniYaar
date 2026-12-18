// What do I need? (SPEC §4 screen 13, US-15, §6.2): for each letter, shows
// "Secured", "Not possible", the % needed on the remaining work, or the marks
// needed on the one remaining component with a planned total. Opened from the Marks tab.

import 'package:material_ui/material_ui.dart';

import '../../logic/gpa.dart';
import '../../logic/grades.dart';
import '../../models/component.dart';
import '../../models/grade_row.dart';
import '../../models/mark.dart';
import '../../utils/format.dart';

/// SPEC §12 footer, word for word.
const String whatDoINeedFooter =
    "Uses IIUI's grading table and absolute grading (UG regulations, Fall 2023). "
    'Assumes you keep your current average on partly marked components. '
    "Your teacher's course outline and the latest IIUI rules are final.";

class WhatDoINeedScreen extends StatelessWidget {
  final String courseName;
  final List<Component> components;
  final List<Mark> marks;
  final List<GradeRow> scale;

  const WhatDoINeedScreen({
    super.key,
    required this.courseName,
    required this.components,
    required this.marks,
    required this.scale,
  });

  @override
  Widget build(BuildContext context) {
    final MarksSummary summary = summarizeMarks(components, marks);
    final double? current = summary.currentPercent;

    // Highest letter first; F (from 0%) is always reached, so it isn't listed.
    final List<GradeRow> rows = [];
    for (final GradeRow row in scale) {
      if (row.minPercent > 0) {
        rows.add(row);
      }
    }
    rows.sort((GradeRow a, GradeRow b) => b.minPercent.compareTo(a.minPercent));

    return Scaffold(
      appBar: AppBar(title: Text('What do I need? · $courseName')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildStatusCard(context, summary, current),
          const SizedBox(height: 12),
          if (summary.remainingWeight > 1e-9) ...[
            Text('To get…', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Card(
              child: Column(
                children: [
                  for (final GradeRow row in rows)
                    _buildLetterRow(context, row, summary),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text(whatDoINeedFooter, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }

  Widget _buildStatusCard(
    BuildContext context,
    MarksSummary summary,
    double? current,
  ) {
    // Everything is marked: show the final letter instead of the table.
    if (summary.remainingWeight <= 1e-9 && current != null) {
      final GradeRow? letter = letterFor(current, scale);
      return Card(
        child: ListTile(
          leading: const Icon(Icons.flag_outlined),
          title: Text(
            'Final: ${letter?.letter ?? '–'} (${formatPercent(current)})',
          ),
          subtitle: const Text('All components are marked.'),
        ),
      );
    }

    final List<String> remainingNames = [];
    for (final Component component in summary.remaining) {
      remainingNames.add(
        '${component.name} ${formatNumber(component.weight)}%',
      );
    }
    final String currentText = current == null
        ? 'No marks yet'
        : 'Current ${formatPercent(current)} '
              '(${letterFor(current, scale)?.letter ?? '–'})';
    return Card(
      child: ListTile(
        leading: const Icon(Icons.calculate_outlined),
        title: Text(currentText),
        subtitle: Text('Remaining: ${remainingNames.join(' · ')}'),
      ),
    );
  }

  Widget _buildLetterRow(
    BuildContext context,
    GradeRow row,
    MarksSummary summary,
  ) {
    final NeededResult result = neededFor(row.minPercent, summary);
    final ColorScheme colors = Theme.of(context).colorScheme;

    String text;
    Color? color;
    switch (result.kind) {
      case NeededKind.secured:
        text = 'Secured';
        color = colors.primary;
      case NeededKind.notPossible:
        text = 'Not possible';
        color = colors.error;
      case NeededKind.needed:
        if (result.marks != null) {
          text =
              '${result.marks}/${formatNumber(result.outOf!)} '
              '(${formatPercent(result.percent!)})';
        } else {
          text = '${formatPercent(result.percent!)} on the rest';
        }
    }

    // The D row is labelled "To pass" (IIUI pass mark 50%, SPEC §6.2).
    final String label = row.letter == 'D'
        ? 'To pass (D)'
        : '${row.letter} (${formatNumber(row.minPercent)}%+)';

    // Label on the left, result on the right; both wrap with large text.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              text,
              textAlign: TextAlign.end,
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
