// Today tab (US-6): greeting, date and semester week, exam countdown,
// "Add your marks" prompts, next class, bus, Classroom status, tasks due soon
// and today's classes with attendance buttons.

import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../logic/attendance.dart';
import '../../logic/bus_schedule.dart';
import '../../logic/exams.dart';
import '../../logic/semester.dart';
import '../../models/attendance_record.dart';
import '../../models/component.dart';
import '../../models/course.dart';
import '../../models/mark.dart';
import '../../models/task.dart';
import '../../repositories/attendance_repo.dart';
import '../../repositories/course_repo.dart';
import '../../repositories/marks_repo.dart';
import '../../repositories/settings_repo.dart';
import '../../repositories/task_repo.dart';
import '../../repositories/timetable_repo.dart';
import '../../services/bus_schedule_service.dart';
import '../../services/classroom_service.dart';
import '../../services/classroom_sync_coordinator.dart';
import '../../services/notification_service.dart';
import '../../utils/constants.dart';
import '../../utils/theme.dart';
import '../../widgets/bus_schedule_card.dart';
import '../../widgets/classroom_reconnect_banner.dart';
import '../grades/add_marks_sheet.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> with WidgetsBindingObserver {
  TimetableRepo? _timetableRepo;
  AttendanceRepo? _attendanceRepo;
  CourseRepo? _courseRepo;
  TaskRepo? _taskRepo;
  SettingsRepo? _settingsRepo;
  MarksRepo? _marksRepo;
  BusScheduleService? _busScheduleService;
  ClassroomSyncCoordinator? _classroomSyncCoordinator;
  NotificationService? _notificationService;
  Future<_TodaySummary>? _todaySummary;
  bool _classroomSyncInProgress = false;
  Object? _classroomSyncError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_todaySummary == null) {
      _timetableRepo = Provider.of<TimetableRepo>(context, listen: false);
      _attendanceRepo = Provider.of<AttendanceRepo>(context, listen: false);
      _courseRepo = Provider.of<CourseRepo>(context, listen: false);
      _taskRepo = Provider.of<TaskRepo>(context, listen: false);
      _settingsRepo = Provider.of<SettingsRepo>(context, listen: false);
      _marksRepo = Provider.of<MarksRepo>(context, listen: false);
      _busScheduleService = Provider.of<BusScheduleService>(
        context,
        listen: false,
      );
      _classroomSyncCoordinator = Provider.of<ClassroomSyncCoordinator>(
        context,
        listen: false,
      );
      _notificationService = Provider.of<NotificationService>(
        context,
        listen: false,
      );
      _todaySummary = _loadToday();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() {
        _todaySummary = _loadToday();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<_TodaySummary> _loadToday() async {
    final DateTime now = DateTime.now();
    _startClassroomSync();
    final NotificationService notificationService = _notificationService!;
    final TimetableRepo timetableRepo = _timetableRepo!;
    final AttendanceRepo attendanceRepo = _attendanceRepo!;
    await attendanceRepo.materializeAutoPresent(now);
    await notificationService.initialize();
    await notificationService.rescheduleAll(now: now);
    final DaySchedule schedule = await timetableRepo.getDaySchedule(now);
    final List<CourseAttendance> meters = await attendanceRepo
        .getCourseMeters();
    final List<BusDayPlan> busWeek = await _busScheduleService!.loadWeek(now);
    final List<Task> dueTasks = await _taskRepo!.getDueWithin(
      now,
      now.add(const Duration(days: 3)),
    );
    final List<Course> courses = await _courseRepo!.getCourses();
    final Map<int, String> courseNames = {
      for (final Course course in courses)
        if (course.id != null) course.id!: course.displayName,
    };
    final _TodayExtras extras = await _loadExtras(now, schedule.semesterStart);
    return _TodaySummary(
      now: now,
      schedule: schedule,
      meters: meters,
      busWeek: busWeek,
      dueTasks: dueTasks,
      courseNames: courseNames,
      extras: extras,
    );
  }

  /// Loads the greeting, Classroom status, exam countdown and "Add your marks"
  /// prompts. If any of it fails, Today still shows everything else.
  Future<_TodayExtras> _loadExtras(DateTime now, DateTime semesterStart) async {
    try {
      final Map<String, String> settings = await _settingsRepo!.getAll();
      final List<Task> exams = await _taskRepo!.getExamTasks();

      DateTime? finalsExpected;
      final DateTime expected = expectedFinalsStart(semesterStart);
      if (!hasFinalExam(exams) && daysUntil(now, expected) >= 0) {
        finalsExpected = expected;
      }

      final List<_MarksPrompt> prompts = [];
      for (final Task exam in exams) {
        final int? courseId = exam.courseId;
        if (courseId == null || !examIsOver(exam, now)) {
          continue;
        }
        // New courses get the IIUI split here too, so a Mid component exists.
        await _marksRepo!.ensureDefaultComponents(courseId);
        final List<Component> components = await _marksRepo!.getComponents(
          courseId,
        );
        final Component? component = componentForExam(exam.kind, components);
        if (component == null) {
          continue;
        }
        final List<Mark> marks = await _marksRepo!.getMarksForCourse(courseId);
        bool hasMarks = false;
        for (final Mark mark in marks) {
          if (mark.componentId == component.id) {
            hasMarks = true;
          }
        }
        if (!hasMarks) {
          prompts.add(_MarksPrompt(exam, components, component));
        }
      }

      return _TodayExtras(
        studentName: (settings[SettingsKeys.studentName] ?? '').trim(),
        needsReconnect:
            settings[SettingsKeys.classroomConnected] == '1' &&
            settings[SettingsKeys.classroomNeedsReconnect] == '1',
        nextExam: nextExam(exams, now),
        finalsExpected: finalsExpected,
        marksPrompts: prompts,
      );
    } catch (error) {
      debugPrint('Could not load Today extras: $error');
      return const _TodayExtras();
    }
  }

  Future<void> _openAddMarks(_MarksPrompt prompt) async {
    final bool? saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) => AddMarksSheet(
        components: prompt.components,
        componentId: prompt.component.id,
      ),
    );
    if (saved == true && mounted) {
      _refresh();
    }
  }

  void _startClassroomSync() {
    if (_classroomSyncInProgress) {
      return;
    }
    _classroomSyncInProgress = true;
    _classroomSyncError = null;
    unawaited(_syncClassroomIfDue());
  }

  Future<void> _syncClassroomIfDue() async {
    try {
      final bool synced = await _classroomSyncCoordinator!.syncIfDue();
      if (synced && mounted) {
        setState(() {
          _todaySummary = _loadToday();
        });
      }
    } catch (error) {
      debugPrint('Automatic Classroom sync failed: $error');
      if (mounted) {
        setState(() {
          _classroomSyncError = error;
        });
      }
    } finally {
      _classroomSyncInProgress = false;
    }
  }

  void _refresh() {
    setState(() {
      _todaySummary = _loadToday();
    });
  }

  Future<void> _markAttendance(
    ScheduledClass scheduledClass,
    String status,
  ) async {
    final int? slotId = scheduledClass.occurrence.slot.id;
    final int? courseId = scheduledClass.course.id;
    if (slotId == null || courseId == null) {
      throw StateError('Attendance requires saved course and class IDs.');
    }
    try {
      await _attendanceRepo!.markOccurrence(
        courseId: courseId,
        slotId: slotId,
        date: scheduledClass.occurrence.date,
        status: status,
      );
      if (mounted) {
        _refresh();
      }
    } on AttendanceStorageException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't save attendance. Try again.")),
        );
      }
      debugPrint('Attendance save failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Today'),
        actions: [
          IconButton(
            tooltip: 'Refresh today and reminders',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<_TodaySummary>(
        future: _todaySummary,
        builder: (BuildContext context, AsyncSnapshot<_TodaySummary> snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _buildError(context, snapshot.error!);
          }
          final _TodaySummary? summary = snapshot.data;
          if (summary == null) {
            return _buildError(
              context,
              StateError('Today could not be loaded.'),
            );
          }
          return _buildSummary(context, summary);
        },
      ),
    );
  }

  /// Exam countdown chips (US-14): the next exam, and "Finals expected from"
  /// when no finals task exists yet (IIUI week 17, SPEC §6.0).
  Widget _buildExamChips(BuildContext context, _TodaySummary summary) {
    final List<Widget> chips = [];
    final Task? exam = summary.extras.nextExam;
    if (exam != null) {
      final DateTime due = DateTime.parse(exam.dueAt);
      final int days = daysUntil(summary.now, due);
      final String course = exam.courseId == null
          ? exam.title
          : summary.courseNames[exam.courseId] ?? exam.title;
      final String when = days == 0
          ? 'today'
          : days == 1
          ? 'tomorrow'
          : 'in $days days';
      chips.add(
        Chip(
          avatar: const Icon(Icons.event_note, size: 18),
          label: Text('$course ${exam.kind} $when'),
        ),
      );
    }
    final DateTime? finals = summary.extras.finalsExpected;
    if (finals != null) {
      chips.add(
        Chip(
          avatar: const Icon(Icons.flag_outlined, size: 18),
          label: Text(
            'Finals expected from ${DateFormat('d MMM').format(finals)}',
          ),
        ),
      );
    }
    if (chips.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(spacing: 8, runSpacing: 4, children: chips),
    );
  }

  /// SPEC §12 "Add your marks card", word for word.
  Widget _buildMarksPromptCard(
    BuildContext context,
    _MarksPrompt prompt,
    Map<int, String> courseNames,
  ) {
    final String course =
        courseNames[prompt.exam.courseId] ?? prompt.exam.title;
    final String kind = prompt.exam.kind == 'final' ? 'final' : 'mid';
    return Card(
      child: ListTile(
        leading: const Icon(Icons.edit_note),
        title: Text(
          'How did your $course $kind go? Add your marks so What do I need? '
          'stays accurate.',
        ),
        trailing: TextButton(
          onPressed: () => _openAddMarks(prompt),
          child: const Text('Add marks'),
        ),
      ),
    );
  }

  Widget _buildError(BuildContext context, Object error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 40),
            const SizedBox(height: 12),
            const Text('Today could not be loaded.'),
            const SizedBox(height: 8),
            Text('$error', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: _refresh, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }

  Widget _buildSummary(BuildContext context, _TodaySummary summary) {
    final String date = DateFormat('EEE, d MMM').format(summary.now);
    final int week = semesterWeekNumber(
      summary.now,
      summary.schedule.semesterStart,
    );
    final int totalWeeks = semesterWeekCount(
      summary.schedule.semesterStart,
      summary.schedule.semesterEnd,
    );
    final ScheduledClass? nextClass = _findNextClass(summary);

    final _TodayExtras extras = summary.extras;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (extras.studentName.isNotEmpty)
          Text(
            'Assalam o Alaikum, ${extras.studentName}',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        Text(
          '$date · Week $week of $totalWeeks',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        _buildExamChips(context, summary),
        if (extras.needsReconnect) ClassroomReconnectBanner(onReturn: _refresh),
        for (final _MarksPrompt prompt in extras.marksPrompts)
          _buildMarksPromptCard(context, prompt, summary.courseNames),
        const SizedBox(height: 16),
        _buildNextClassCard(context, nextClass, summary.now),
        const SizedBox(height: 20),
        BusScheduleCard(week: summary.busWeek, todayOnly: true),
        if (_classroomSyncError != null && !extras.needsReconnect) ...[
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.cloud_off_outlined),
              title: const Text('Classroom could not sync'),
              subtitle: Text(
                classroomProblemMessage(
                  classroomProblemFor(_classroomSyncError!),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(
          'Due in the next 3 days',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        if (summary.dueTasks.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No tasks due in the next 3 days.'),
            ),
          )
        else
          for (final Task task in summary.dueTasks)
            _buildDueTaskCard(context, task, summary.courseNames),
        const SizedBox(height: 12),
        Text("Today's classes", style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        if (summary.schedule.classes.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text('No classes scheduled today.'),
            ),
          )
        else
          for (final ScheduledClass scheduledClass in summary.schedule.classes)
            _buildClassCard(context, scheduledClass, summary.now),
        if (summary.meters.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('Attendance', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          for (final CourseAttendance courseAttendance in summary.meters)
            _buildAttendanceCard(context, courseAttendance),
        ],
      ],
    );
  }

  Widget _buildDueTaskCard(
    BuildContext context,
    Task task,
    Map<int, String> courseNames,
  ) {
    final String due = DateFormat('EEE, d MMM · HH:mm')
        .format(DateTime.parse(task.dueAt));
    final String? courseName = task.courseId == null
        ? null
        : courseNames[task.courseId];
    final String subtitle = [?courseName, task.kind, due].join(' · ');
    final bool fromClassroom = task.source == sourceClassroom;

    return Card(
      child: ListTile(
        leading: Icon(
          fromClassroom ? Icons.school_outlined : Icons.assignment_outlined,
          semanticLabel: fromClassroom ? 'From Google Classroom' : 'Task',
        ),
        title: Text(task.title),
        subtitle: Text(subtitle),
        trailing: fromClassroom
            ? const Text('Classroom', style: TextStyle(fontSize: 12))
            : null,
        onTap: task.link == null ? null : () => _openTaskLink(task),
      ),
    );
  }

  Future<void> _openTaskLink(Task task) async {
    final String? link = task.link;
    final Uri? uri = link == null ? null : Uri.tryParse(link);
    if (uri == null || !await launchUrl(uri)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't open this Classroom task.")),
        );
      }
    }
  }

  ScheduledClass? _findNextClass(_TodaySummary summary) {
    for (final ScheduledClass scheduledClass in summary.schedule.classes) {
      if (scheduledClass.attendance?.status != 'cancelled' &&
          summary.now.isBefore(scheduledClass.occurrence.endsAt)) {
        return scheduledClass;
      }
    }
    return null;
  }

  Widget _buildNextClassCard(
    BuildContext context,
    ScheduledClass? scheduledClass,
    DateTime now,
  ) {
    String message;
    if (scheduledClass == null) {
      message = 'No more classes today.';
    } else {
      final DateTime start = scheduledClass.occurrence.startsAt;
      final DateTime end = scheduledClass.occurrence.endsAt;
      final bool inProgress = !now.isBefore(start) && now.isBefore(end);
      final String status = inProgress
          ? 'Now'
          : 'in ${_minutesUntil(start, now)} min';
      final String room = scheduledClass.room == null
          ? ''
          : ' · ${scheduledClass.room}';
      message =
          '${scheduledClass.displayName} · $status · '
          '${_time(start)}–${_time(end)}$room';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Next class', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(message, style: Theme.of(context).textTheme.titleLarge),
            if (scheduledClass?.teacher != null) ...[
              const SizedBox(height: 4),
              Text(scheduledClass!.teacher!),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildClassCard(
    BuildContext context,
    ScheduledClass scheduledClass,
    DateTime now,
  ) {
    final AttendanceRecord? attendance = scheduledClass.attendance;
    final ClassStatus status = _statusFor(scheduledClass, now);
    final Color statusColor = attendance?.status == 'cancelled'
        ? AppColors.danger
        : switch (status) {
            ClassStatus.now => AppColors.seed,
            ClassStatus.finished => Theme.of(context).colorScheme.outline,
            ClassStatus.upcoming => AppColors.success,
          };
    final String room = scheduledClass.room == null
        ? ''
        : ' · ${scheduledClass.room}';
    final String teacher = scheduledClass.teacher == null
        ? ''
        : ' · ${scheduledClass.teacher}';

    final String attendanceLabel = _attendanceLabel(attendance);

    return Card(
      child: Column(
        children: [
          ListTile(
            leading: Container(
              width: 5,
              height: 48,
              decoration: BoxDecoration(
                color: Color(scheduledClass.course.color),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            title: Text(scheduledClass.displayName),
            subtitle: Text(
              '${_time(scheduledClass.occurrence.startsAt)}–'
              '${_time(scheduledClass.occurrence.endsAt)}$room$teacher',
            ),
            trailing: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  attendance?.status == 'cancelled'
                      ? 'Cancelled'
                      : status.label,
                  style: TextStyle(color: statusColor),
                ),
                if (scheduledClass.occurrence.slot.source == sourceImport)
                  const Text('imported', style: TextStyle(fontSize: 11)),
                if (attendance?.source == sourceAuto)
                  const Text('auto', style: TextStyle(fontSize: 11)),
              ],
            ),
          ),
          if (attendance != null)
            Padding(
              padding: const EdgeInsets.only(left: 16, right: 16, bottom: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(attendanceLabel),
              ),
            ),
          if (scheduledClass.occurrence.slot.kind != slotKindEvent)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Wrap(
                spacing: 4,
                children: [
                  TextButton(
                    onPressed: () => _markAttendance(scheduledClass, 'present'),
                    child: const Text('Present'),
                  ),
                  TextButton(
                    onPressed: () => _markAttendance(scheduledClass, 'absent'),
                    child: const Text('Absent'),
                  ),
                  TextButton(
                    onPressed: () =>
                        _markAttendance(scheduledClass, 'cancelled'),
                    child: const Text('Cancelled'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAttendanceCard(
    BuildContext context,
    CourseAttendance courseAttendance,
  ) {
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

  String _attendanceLabel(AttendanceRecord? attendance) {
    if (attendance == null) {
      return '';
    }
    if (attendance.source == sourceAuto && attendance.status == 'present') {
      return '✓ Present (auto)';
    }
    return switch (attendance.status) {
      'present' => 'Present',
      'absent' => 'Absent',
      'cancelled' => 'Cancelled',
      _ => throw StateError('The attendance record has an invalid status.'),
    };
  }

  ClassStatus _statusFor(ScheduledClass scheduledClass, DateTime now) {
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

  int _minutesUntil(DateTime time, DateTime now) {
    final int seconds = time.difference(now).inSeconds;
    return (seconds + 59) ~/ 60;
  }
}

enum ClassStatus {
  upcoming('Upcoming'),
  now('Now'),
  finished('Finished');

  final String label;

  const ClassStatus(this.label);
}

/// An exam that is over whose marks haven't been added yet (US-4b).
class _MarksPrompt {
  final Task exam;
  final List<Component> components;
  final Component component;

  const _MarksPrompt(this.exam, this.components, this.component);
}

/// The optional parts of Today. Empty values if they couldn't be loaded.
class _TodayExtras {
  final String studentName;
  final bool needsReconnect;
  final Task? nextExam;
  final DateTime? finalsExpected;
  final List<_MarksPrompt> marksPrompts;

  const _TodayExtras({
    this.studentName = '',
    this.needsReconnect = false,
    this.nextExam,
    this.finalsExpected,
    this.marksPrompts = const [],
  });
}

class _TodaySummary {
  final _TodayExtras extras;
  final DateTime now;
  final DaySchedule schedule;
  final List<CourseAttendance> meters;
  final List<BusDayPlan> busWeek;
  final List<Task> dueTasks;
  final Map<int, String> courseNames;

  const _TodaySummary({
    required this.now,
    required this.schedule,
    required this.meters,
    required this.busWeek,
    required this.dueTasks,
    required this.courseNames,
    this.extras = const _TodayExtras(),
  });
}
