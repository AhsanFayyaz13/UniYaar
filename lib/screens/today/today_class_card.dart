// Today class card with a live countdown and editable attendance (US-6).

import 'package:material_ui/material_ui.dart';

import '../../logic/schedule.dart';
import '../../logic/time_labels.dart';
import '../../models/attendance_record.dart';
import '../../repositories/timetable_repo.dart';
import '../../utils/constants.dart';
import '../../utils/theme.dart';
import '../../widgets/source_badge.dart';

class TodayClassCard extends StatelessWidget {
  final ScheduledClass scheduledClass;
  final DateTime now;
  final bool featured;
  final bool editing;
  final VoidCallback onOpen;
  final VoidCallback onChange;
  final ValueChanged<String> onMark;

  const TodayClassCard({
    super.key,
    required this.scheduledClass,
    required this.now,
    required this.featured,
    required this.editing,
    required this.onOpen,
    required this.onChange,
    required this.onMark,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final StatusColors statusColors = StatusColors.of(context);
    final AttendanceRecord? attendance = scheduledClass.attendance;
    final bool cancelled = attendance?.status == 'cancelled';
    final ClassStatus status = _statusForClass();
    final ClassOccurrence occurrence = scheduledClass.occurrence;
    final bool isClass = occurrence.slot.kind != slotKindEvent;
    final bool live = status == ClassStatus.now;
    final bool imported = occurrence.slot.source == sourceImport;
    final Color foreground = featured ? Colors.white : colors.onSurface;
    final Color secondary = featured ? Colors.white : colors.onSurfaceVariant;
    final String when = live
        ? 'Ends ${countdownLabel(occurrence.endsAt.difference(now))}'
        : countdownLabel(occurrence.startsAt.difference(now));
    final String heading = isClass
        ? (live ? 'In class' : 'Next class')
        : (live ? 'In progress' : 'Next event');
    final String time =
        '${_time(occurrence.startsAt)}–${_time(occurrence.endsAt)}';

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Ink(
            decoration: featured
                ? BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: theme.brightness == Brightness.dark
                          ? const [Color(0xFF3730A3), Color(0xFF27245C)]
                          : const [AppColors.seed, Color(0xFF3730A3)],
                    ),
                  )
                : null,
            color: featured ? null : Colors.transparent,
            child: InkWell(
              onTap: onOpen,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (featured) ...[
                      Wrap(
                        spacing: 12,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            heading,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: foreground,
                            ),
                          ),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              child: Text(
                                when,
                                style: theme.textTheme.labelLarge?.copyWith(
                                  color: AppColors.seed,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                    ],
                    Row(
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: Color(scheduledClass.course.color),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: featured
                                  ? foreground
                                  : colors.outlineVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            scheduledClass.displayName,
                            style:
                                (featured
                                        ? theme.textTheme.headlineSmall
                                        : theme.textTheme.titleMedium)
                                    ?.copyWith(color: foreground),
                          ),
                        ),
                        Icon(Icons.chevron_right, color: secondary),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 16,
                      runSpacing: 6,
                      children: [
                        _classDetail(Icons.schedule, time, secondary),
                        if (scheduledClass.room != null)
                          _classDetail(
                            Icons.place_outlined,
                            scheduledClass.room!,
                            secondary,
                          ),
                      ],
                    ),
                    if (scheduledClass.teacher != null ||
                        imported ||
                        !featured) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (scheduledClass.teacher != null)
                            _classDetail(
                              Icons.person_outline,
                              scheduledClass.teacher!,
                              secondary,
                            ),
                          if (!featured && !cancelled)
                            Text(
                              status.label,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: live ? colors.primary : secondary,
                              ),
                            ),
                          if (imported) const SourceBadge(label: 'imported'),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (isClass)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
              child: attendance == null || editing
                  ? _buildAttendanceButtons()
                  : _buildAttendanceResult(context, attendance, statusColors),
            ),
        ],
      ),
    );
  }

  Widget _classDetail(IconData icon, String text, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 6),
        Flexible(
          child: Text(text, style: TextStyle(color: color)),
        ),
      ],
    );
  }

  /// The saved answer, e.g. "✓ Present", with a Change link that shows the
  /// three buttons again to fix a mistake.
  Widget _buildAttendanceResult(
    BuildContext context,
    AttendanceRecord attendance,
    StatusColors statusColors,
  ) {
    final ThemeData theme = Theme.of(context);
    final String status = attendance.status;
    final IconData icon;
    final Color color;
    final String label;
    if (status == 'present') {
      icon = Icons.check_circle;
      color = statusColors.success;
      label = attendance.source == sourceAuto ? 'Present (auto)' : 'Present';
    } else if (status == 'absent') {
      icon = Icons.cancel;
      color = statusColors.danger;
      label = 'Absent';
    } else {
      icon = Icons.event_busy;
      color = theme.colorScheme.onSurfaceVariant;
      label = 'Cancelled';
    }
    return Row(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: color, fontWeight: FontWeight.w600),
          ),
        ),
        TextButton(onPressed: onChange, child: const Text('Change')),
      ],
    );
  }

  /// Present / Absent / Cancelled as one segmented button. The saved status
  /// is shown filled in, so the student can see what they picked.
  Widget _buildAttendanceButtons() {
    final String? saved = scheduledClass.attendance?.status;
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<String>(
        showSelectedIcon: false,
        emptySelectionAllowed: true,
        selected: saved == null ? <String>{} : <String>{saved},
        onSelectionChanged: (Set<String> selection) {
          // Tapping the already selected button gives an empty set; there's
          // nothing to change then.
          if (selection.isEmpty) {
            return;
          }
          onMark(selection.first);
        },
        segments: const [
          ButtonSegment<String>(value: 'present', label: Text('Present')),
          ButtonSegment<String>(value: 'absent', label: Text('Absent')),
          ButtonSegment<String>(value: 'cancelled', label: Text('Cancelled')),
        ],
      ),
    );
  }

  ClassStatus _statusForClass() {
    if (!now.isBefore(scheduledClass.occurrence.endsAt)) {
      return ClassStatus.finished;
    }
    if (!now.isBefore(scheduledClass.occurrence.startsAt)) {
      return ClassStatus.now;
    }
    return ClassStatus.upcoming;
  }

  String _time(DateTime value) {
    return '${value.hour.toString().padLeft(2, '0')}:'
        '${value.minute.toString().padLeft(2, '0')}';
  }
}

enum ClassStatus {
  upcoming('Upcoming'),
  now('Now'),
  finished('Finished');

  final String label;

  const ClassStatus(this.label);
}
