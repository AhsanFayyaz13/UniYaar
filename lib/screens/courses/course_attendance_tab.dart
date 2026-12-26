// Attendance tab in Course detail (US-8, US-9): the course's meter and every
// saved attendance mark, newest first. Tap a mark to change it, e.g. turn an
// auto-present class into Absent.

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/attendance.dart';
import '../../logic/study_stats.dart';
import '../../repositories/timetable_editor_repo.dart';
import '../../models/attendance_record.dart';
import '../../repositories/attendance_repo.dart';
import '../../services/notification_service.dart';
import '../../utils/constants.dart';
import '../../widgets/attendance_meter_card.dart';

/// The meter and records, loaded together.
class _AttendanceData {
  final CourseAttendance? meter;
  final List<AttendanceRecord> records;

  final StudyStats stats;
  const _AttendanceData(this.meter, this.records, this.stats);
}

class CourseAttendanceTab extends StatefulWidget {
  final int courseId;

  const CourseAttendanceTab({super.key, required this.courseId});

  @override
  State<CourseAttendanceTab> createState() => _CourseAttendanceTabState();
}

class _CourseAttendanceTabState extends State<CourseAttendanceTab> {
  bool _absencesOnly = false;
  AttendanceRepo? _repo;
  Future<_AttendanceData>? _dataFuture;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_dataFuture == null) {
      _repo = Provider.of<AttendanceRepo>(context, listen: false);
      _dataFuture = _load();
    }
  }

  Future<_AttendanceData> _load() async {
    final editor = context.read<TimetableEditorRepo>();
    final List<CourseAttendance> meters = await _repo!.getCourseMeters();
    CourseAttendance? meter;
    for (final CourseAttendance item in meters) {
      if (item.course.id == widget.courseId) {
        meter = item;
      }
    }
    final List<AttendanceRecord> records = await _repo!.getRecordsForCourse(
      widget.courseId,
    );
    final slots = await editor.getClassSlots(courseId: widget.courseId);
    return _AttendanceData(
      meter,
      records,
      studyStats(records, {
        for (final slot in slots)
          if (slot.id != null) slot.id!: slot.kind,
      }),
    );
  }

  void _reload() {
    setState(() {
      _dataFuture = _load();
    });
  }

  Future<void> _changeRecord(AttendanceRecord record) async {
    final String? status = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => SimpleDialog(
        title: Text('Class on ${_formatDate(record.date)}'),
        children: [
          for (final String option in ['present', 'absent', 'cancelled'])
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(option),
              child: Text(_statusLabel(option)),
            ),
        ],
      ),
    );
    if (status == null || status == record.status || !mounted) {
      return;
    }
    try {
      await _repo!.updateRecordStatus(record.id!, status);
    } catch (error) {
      debugPrint('Could not change attendance: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't save attendance. Try again.")),
        );
      }
      return;
    }
    _reload();
    // A class marked Cancelled no longer needs its reminder.
    try {
      if (mounted) {
        await context.read<NotificationService>().rescheduleAll();
      }
    } catch (error) {
      debugPrint('Could not update reminders: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_AttendanceData>(
      future: _dataFuture,
      builder: (BuildContext context, AsyncSnapshot<_AttendanceData> snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError || snapshot.data == null) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text("Attendance couldn't be loaded."),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _reload,
                  child: const Text('Try again'),
                ),
              ],
            ),
          );
        }
        final _AttendanceData data = snapshot.data!;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (data.meter != null)
              AttendanceMeterCard(courseAttendance: data.meter!),
            if (data.stats.held > 0) _analytics(data.stats),
            const SizedBox(height: 8),
            Text('Classes', style: Theme.of(context).textTheme.titleMedium),
            if (data.records.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: FilterChip(
                  label: const Text('Absences only'),
                  selected: _absencesOnly,
                  onSelected: (value) => setState(() => _absencesOnly = value),
                ),
              ),
            if (_absencesOnly &&
                data.records.isNotEmpty &&
                !data.records.any((record) => record.status == 'absent'))
              const ListTile(title: Text('No absences recorded.')),
            if (data.records.isEmpty)
              const Card(
                child: ListTile(
                  title: Text('No attendance marked yet.'),
                  subtitle: Text(
                    'Mark classes from Today or from the after-class '
                    'notification.',
                  ),
                ),
              ),
            for (final AttendanceRecord record in data.records)
              if (!_absencesOnly || record.status == "absent")
                Card(
                  child: ListTile(
                    leading: Icon(_statusIcon(record.status)),
                    title: Text(_formatDate(record.date)),
                    subtitle: Text(_statusLabel(record.status)),
                    trailing: record.source == sourceAuto
                        ? const Text('auto', style: TextStyle(fontSize: 12))
                        : const Icon(Icons.edit_outlined),
                    onTap: () => _changeRecord(record),
                  ),
                ),
          ],
        );
      },
    );
  }

  String _formatDate(String date) {
    final DateTime? parsed = DateTime.tryParse(date);
    return parsed == null ? date : DateFormat('EEE d MMM').format(parsed);
  }

  Widget _analytics(StudyStats stats) {
    final theme = Theme.of(context);
    Widget bar(String label, AttendanceCount count) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label · ${count.present}/${count.held} · ${(count.ratio * 100).toStringAsFixed(1)}%',
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: count.ratio,
            minHeight: 7,
            borderRadius: BorderRadius.circular(8),
          ),
        ],
      ),
    );
    return Card(
      child: ExpansionTile(
        title: const Text('Attendance insights'),
        subtitle: Text('Current streak · ${stats.streak} in a row'),
        childrenPadding: const EdgeInsets.all(16),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('If you miss the next class', style: theme.textTheme.labelLarge),
          Text(
            '${stats.afterMiss.toStringAsFixed(1)}%',
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: 16),
          for (final group in stats.counts.entries) bar(group.key, group.value),
          Text('Monthly attendance', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final month in stats.months.entries)
            bar(
              DateFormat('MMM yyyy').format(DateTime.parse('${month.key}-01')),
              month.value,
            ),
        ],
      ),
    );
  }

  String _statusLabel(String status) {
    return switch (status) {
      'present' => 'Present',
      'absent' => 'Absent',
      'cancelled' => 'Cancelled',
      _ => status,
    };
  }

  IconData _statusIcon(String status) {
    return switch (status) {
      'present' => Icons.check_circle_outline,
      'absent' => Icons.cancel_outlined,
      _ => Icons.event_busy_outlined,
    };
  }
}
