// Attendance meter card (US-9, SPEC §6.1): %, "Attended X of Y", and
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
    final Color statusColor;
    final String statusText;
    if (meter.held == 0) {
      statusColor = Theme.of(context).colorScheme.outline;
      statusText = 'No classes yet';
    } else if (meter.isOkay) {
      final int? canMiss = meter.canMiss;
      if (canMiss == null) {
        throw StateError('A successful attendance meter is missing canMiss.');
      }
      statusColor = canMiss >= 2 ? AppColors.success : AppColors.warning;
      statusText = 'You can miss $canMiss more';
    } else {
      final int? mustAttend = meter.mustAttend;
      if (mustAttend == null) {
        throw StateError('A short attendance meter is missing mustAttend.');
      }
      statusColor = AppColors.danger;
      statusText = 'Short: attend the next $mustAttend';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    courseAttendance.course.displayName,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (meter.percent != null)
                  Text(
                    '${meter.percent!.toStringAsFixed(1)}%',
                    style: TextStyle(
                      color: statusColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            if (meter.held > 0)
              Text('Attended ${meter.attended} of ${meter.held}'),
            Text(statusText, style: TextStyle(color: statusColor)),
          ],
        ),
      ),
    );
  }
}
