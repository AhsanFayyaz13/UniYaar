// Today deadlines, with quick completion for personal tasks only (US-6, US-13).

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../logic/exams.dart';
import '../../logic/time_labels.dart';
import '../../logic/today.dart';
import '../../models/task.dart';
import '../../utils/constants.dart';
import '../../utils/theme.dart';
import '../../widgets/section_header.dart';
import '../../widgets/source_badge.dart';

class TodayDeadlineList extends StatelessWidget {
  final TodayDeadlines deadlines;
  final DateTime now;
  final Map<int, String> courseNames;
  final Set<int> saving;
  final VoidCallback? onViewTasks;
  final ValueChanged<Task> onOpen;
  final ValueChanged<Task> onComplete;

  const TodayDeadlineList({
    super.key,
    required this.deadlines,
    required this.now,
    required this.courseNames,
    required this.saving,
    required this.onViewTasks,
    required this.onOpen,
    required this.onComplete,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Task? later = deadlines.nextLater;
    final List<Task> overdue = deadlines.overdue;
    final List<Task> upcoming = deadlines.upcoming;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Deadlines',
          actionLabel: 'All tasks',
          onAction: onViewTasks,
        ),
        if (overdue.isNotEmpty) ...[
          Text(
            'Overdue (${overdue.length})',
            style: theme.textTheme.labelLarge?.copyWith(
              color: StatusColors.of(context).danger,
            ),
          ),
          for (final Task task in overdue.take(2)) _taskRow(context, task),
          if (overdue.length > 2)
            TextButton(
              onPressed: onViewTasks,
              child: Text('See ${overdue.length - 2} more in Tasks'),
            ),
          const SizedBox(height: 8),
        ],
        if (upcoming.isNotEmpty) ...[
          Text(
            'Next 3 days',
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          for (final Task task in upcoming) _taskRow(context, task),
        ] else if (later != null)
          _taskRow(context, later, later: true)
        else if (overdue.isEmpty)
          const Card(
            child: ListTile(
              leading: Icon(Icons.task_alt),
              title: Text('No tasks due in the next 3 days.'),
            ),
          ),
      ],
    );
  }

  Widget _taskRow(BuildContext context, Task task, {bool later = false}) {
    final ThemeData theme = Theme.of(context);
    final String? name = courseNames[task.courseId];
    final DateTime due = DateTime.parse(task.dueAt);
    final DueLabel label = dueLabel(due, now);
    final bool classroom = task.source == sourceClassroom;
    final bool exam = examKinds.contains(task.kind);
    final bool canComplete = task.id != null && task.source == sourceManual;
    final SourceBadge? badge = SourceBadge.forSource(task.source);
    final Color color = switch (label.urgency) {
      DueUrgency.overdue => StatusColors.of(context).danger,
      DueUrgency.soon => theme.colorScheme.primary,
      DueUrgency.later => theme.colorScheme.onSurfaceVariant,
    };
    final String time = label.urgency == DueUrgency.overdue
        ? 'Due ${DateFormat('d MMM, HH:mm').format(due)}'
        : label.text;
    final String title = later && !exam
        ? '${nextDueLabel(due, now)} · ${task.title}'
        : task.title;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          if (canComplete)
            IconButton(
              tooltip: 'Mark ${task.title} done',
              icon: const Icon(Icons.radio_button_unchecked),
              onPressed: saving.contains(task.id)
                  ? null
                  : () => onComplete(task),
            )
          else
            SizedBox(
              width: 48,
              child: Icon(
                classroom ? Icons.school_outlined : Icons.event_note_outlined,
                color: theme.colorScheme.primary,
                semanticLabel: classroom ? 'From Google Classroom' : 'Exam',
              ),
            ),
          Expanded(
            child: InkWell(
              onTap: saving.contains(task.id) ? null : () => onOpen(task),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      [?name, task.kind, ?task.location].join(' · '),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (exam)
                          _examCountdown(theme, due)
                        else
                          Text(
                            later
                                ? DateFormat('EEE d MMM, HH:mm').format(due)
                                : time,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: color,
                            ),
                          ),
                        ?badge,
                        if (classroom && task.link != null)
                          const Icon(
                            Icons.open_in_new,
                            size: 16,
                            semanticLabel: 'Open in Classroom',
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _examCountdown(ThemeData theme, DateTime due) {
    final int days = daysUntil(now, due);
    final String when = switch (days) {
      0 => 'Today',
      1 => 'Tomorrow',
      _ => 'In $days days',
    };
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
      child: Text(
        '$when · ${DateFormat('d MMM, HH:mm').format(due)}',
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.onTertiaryContainer,
        ),
      ),
    );
  }
}
