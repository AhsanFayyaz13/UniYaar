// Attendance meter card (US-9, SPEC §6.1): %, a progress bar with a marker at
// the attendance rule (e.g. 75%), "Attended X of Y", and
// "You can miss N more" (green if N ≥ 2, amber if 0–1) or
// "Short: attend the next M" (red). Used by Today and Course detail.

import 'package:material_ui/material_ui.dart';

import '../logic/attendance.dart';
import '../utils/theme.dart';

class AttendanceMeterCard extends StatelessWidget {
  final CourseAttendance courseAttendance;

  const AttendanceMeterCard({super.key, required this.courseAttendance});

  @override
  Widget build(BuildContext context) {
    final AttendanceMeter meter = courseAttendance.meter;
    final StatusColors status = StatusColors.of(context);
    final ColorScheme colors = Theme.of(context).colorScheme;
    final Color statusColor;
    final String statusText;
    if (meter.held == 0) {
      statusColor = colors.onSurfaceVariant;
      statusText = 'No classes yet';
    } else if (meter.isOkay) {
      final int? canMiss = meter.canMiss;
      if (canMiss == null) {
        throw StateError('A successful attendance meter is missing canMiss.');
      }
      statusColor = canMiss >= 2 ? status.success : status.warning;
      statusText = 'You can miss $canMiss more';
    } else {
      final int? mustAttend = meter.mustAttend;
      if (mustAttend == null) {
        throw StateError('A short attendance meter is missing mustAttend.');
      }
      statusColor = status.danger;
      statusText = 'Short: attend the next $mustAttend';
    }

    // The bar is filled up to the attendance %, from 0 to 1.
    final double fraction = meter.percent == null ? 0 : meter.percent! / 100;
    final int rulePercent = (meter.threshold * 100).round();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: Color(courseAttendance.course.color),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    courseAttendance.course.displayName,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (meter.percent != null)
                  Text(
                    '${meter.percent!.toStringAsFixed(1)}%',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(color: statusColor),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Semantics(
              label: 'Attendance bar, the rule is $rulePercent percent',
              child: _MeterBar(
                fraction: fraction,
                threshold: meter.threshold,
                color: statusColor,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    statusText,
                    style: TextStyle(
                      color: statusColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (meter.held > 0)
                  Text(
                    'Attended ${meter.attended} of ${meter.held}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A rounded progress bar with a thin vertical line at the attendance rule,
/// so the student can see how far above or below the line they are.
class _MeterBar extends StatelessWidget {
  final double fraction;
  final double threshold;
  final Color color;

  const _MeterBar({
    required this.fraction,
    required this.threshold,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final Color markerColor = Theme.of(context).colorScheme.onSurface;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double markerLeft = constraints.maxWidth * threshold.clamp(0, 1);
        return SizedBox(
          height: 14,
          child: Stack(
            children: [
              Positioned.fill(
                top: 3,
                bottom: 3,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: fraction.clamp(0, 1),
                    color: color,
                    minHeight: 8,
                  ),
                ),
              ),
              Positioned(
                left: markerLeft - 1,
                top: 0,
                bottom: 0,
                child: Container(width: 2, color: markerColor),
              ),
            ],
          ),
        );
      },
    );
  }
}
