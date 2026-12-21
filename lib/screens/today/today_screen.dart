// Today tab (US-6): greeting, date and semester week bar, exam countdown,
// "Add your marks" prompts, the next class card, today's classes with
// Present / Absent / Cancelled buttons, tasks due soon, bus, attendance
// meters (short courses first) and a "+" button to add a task.

import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../logic/attendance.dart';
import '../../logic/classroom_items.dart';
import '../../logic/bus_schedule.dart';
import '../../logic/exams.dart';
import '../../logic/schedule.dart';
import '../../logic/semester.dart';
import '../../logic/time_labels.dart';
import '../../models/attendance_record.dart';
import '../../models/classroom_item.dart';
import '../../models/component.dart';
import '../../models/course.dart';
import '../../models/mark.dart';
import '../../models/task.dart';
import '../../repositories/attendance_repo.dart';
import '../../repositories/classroom_repo.dart';
import '../../repositories/course_repo.dart';
import '../../repositories/marks_repo.dart';
import '../../repositories/settings_repo.dart';
import '../../repositories/task_repo.dart';
import '../../repositories/timetable_repo.dart';
import '../../services/bus_schedule_service.dart';
import '../../services/classroom_sync_coordinator.dart';
import '../../services/notification_service.dart';
import '../../utils/constants.dart';
import '../../utils/theme.dart';
import '../../widgets/attendance_meter_card.dart';
import '../../widgets/bus_schedule_card.dart';
import '../../widgets/error_state.dart';
import '../../widgets/profile_avatar.dart';
import '../../widgets/section_header.dart';
import '../../widgets/source_badge.dart';
import '../grades/add_marks_sheet.dart';
import '../settings/profile_screen.dart';
import '../tasks/task_form_screen.dart';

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

  /// Marked classes whose Present / Absent / Cancelled buttons are shown
  /// again because the student tapped Change. Key: "slotId|yyyy-MM-dd".
  final Set<String> _changingAttendance = {};

  /// Optional: only the cancelled-class suggestions use it.
  ClassroomRepo? _classroomRepo;

  /// "Mark today's class as cancelled?" cards closed with Not now.
  final Set<String> _dismissedCancelHints = {};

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
      try {
        _classroomRepo = Provider.of<ClassroomRepo>(context, listen: false);
      } on ProviderNotFoundException {
        _classroomRepo = null;
      }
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
    // The very next deadline, even if it is more than 3 days away.
    final Task? nextDue = await _taskRepo!.getNextDue(now);
    final List<Course> courses = await _courseRepo!.getCourses();
    final Map<int, String> courseNames = {
      for (final Course course in courses)
        if (course.id != null) course.id!: course.displayName,
    };
    final _TodayExtras extras = await _loadExtras(now, schedule.semesterStart);
    final List<_CancelHint> cancelHints = await _loadCancelHints(now, schedule);
    return _TodaySummary(
      cancelHints: cancelHints,
      now: now,
      schedule: schedule,
      meters: meters,
      busWeek: busWeek,
      dueTasks: dueTasks,
      nextDue: nextDue,
      courseNames: courseNames,
      extras: extras,
    );
  }

  /// US-17: today's classes not marked yet whose Classroom class posted an
  /// announcement today that sounds like a cancellation. Optional, so any
  /// failure just shows no suggestions.
  Future<List<_CancelHint>> _loadCancelHints(
    DateTime now,
    DaySchedule schedule,
  ) async {
    final ClassroomRepo? repo = _classroomRepo;
    if (repo == null) {
      return [];
    }
    try {
      final Map<int, List<ClassroomItem>> posts = await repo.getAnnouncementsOn(
        now,
      );
      final List<_CancelHint> hints = [];
      for (final ScheduledClass scheduledClass in schedule.classes) {
        final int? courseId = scheduledClass.course.id;
        if (scheduledClass.attendance != null ||
            courseId == null ||
            _dismissedCancelHints.contains(_cancelHintKey(scheduledClass))) {
          continue;
        }
        for (final ClassroomItem post in posts[courseId] ?? <ClassroomItem>[]) {
          if (mentionsCancellation(post.description ?? post.title)) {
            hints.add(_CancelHint(scheduledClass, post));
            break;
          }
        }
      }
      return hints;
    } catch (error) {
      debugPrint('Could not check announcements for cancelled classes: $error');
      return [];
    }
  }

  String _cancelHintKey(ScheduledClass scheduledClass) {
    return '${scheduledClass.occurrence.slot.id}-'
        '${scheduledClass.occurrence.date.toIso8601String()}';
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
        studentPhoto: settings[SettingsKeys.studentPhoto] ?? '',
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
      // The automatic sync is silent: a problem is shown on the Classroom
      // screen (and Tasks), not on Today. Saved data is kept as it was.
      debugPrint('Automatic Classroom sync failed: $error');
    } finally {
      _classroomSyncInProgress = false;
    }
  }

  /// Opens About you, then reloads Today so a new name or photo shows.
  Future<void> _openProfile() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => const ProfileScreen(),
      ),
    );
    if (mounted) {
      await _refresh();
    }
  }

  /// Reloads everything on Today. Returns when loading is done, so
  /// pull-to-refresh can hide its spinner at the right time.
  Future<void> _refresh() async {
    final Future<_TodaySummary> next = _loadToday();
    setState(() {
      _todaySummary = next;
    });
    try {
      await next;
    } catch (_) {
      // The FutureBuilder shows the error; nothing else to do here.
    }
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
        setState(() {
          _changingAttendance.remove(_attendanceKey(scheduledClass));
        });
        _refresh();
      }
      await _clearAttendanceNotification(
        slotId,
        scheduledClass.occurrence.date,
      );
    } on AttendanceStorageException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't save attendance. Try again.")),
        );
      }
      debugPrint('Attendance save failed: $error');
    }
  }

  /// The class is answered, so its "Did you attend?" notification is
  /// removed from the phone, and later reminders are rebuilt (a marked
  /// class gets no question). A failure here only affects notifications;
  /// the attendance is already saved.
  Future<void> _clearAttendanceNotification(int slotId, DateTime date) async {
    try {
      await _notificationService!.dismissAttendancePrompt(
        slotId: slotId,
        date: date,
      );
      await _notificationService!.rescheduleAll();
    } catch (error) {
      debugPrint('Could not update attendance notifications: $error');
    }
  }

  String _attendanceKey(ScheduledClass scheduledClass) {
    return '${scheduledClass.occurrence.slot.id}|'
        '${calendarDateKey(scheduledClass.occurrence.date)}';
  }

  Future<void> _addTask() async {
    final bool? saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => const TaskFormScreen(),
      ),
    );
    if (saved == true && mounted) {
      await _refresh();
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
      // The "+" button from US-6: adds a task.
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add task',
        onPressed: _addTask,
        child: const Icon(Icons.add),
      ),
      body: FutureBuilder<_TodaySummary>(
        future: _todaySummary,
        builder: (BuildContext context, AsyncSnapshot<_TodaySummary> snapshot) {
          final bool loading = snapshot.connectionState != ConnectionState.done;
          if (loading && !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!loading && snapshot.hasError) {
            debugPrint('Today could not be loaded: ${snapshot.error}');
            return ErrorState(
              title: 'Today could not be loaded.',
              onRetry: _refresh,
            );
          }
          final _TodaySummary? summary = snapshot.data;
          if (summary == null) {
            return ErrorState(
              title: 'Today could not be loaded.',
              onRetry: _refresh,
            );
          }
          // While reloading, keep showing the old data with a thin bar on top,
          // so the screen doesn't flash a spinner after every tap.
          return Column(
            children: [
              SizedBox(
                height: 2,
                child: loading ? const LinearProgressIndicator() : null,
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _refresh,
                  child: _buildSummary(context, summary),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSummary(BuildContext context, _TodaySummary summary) {
    final ScheduledClass? nextClass = _findNextClass(summary);
    final _TodayExtras extras = summary.extras;

    // Short courses first, so attendance alerts are at the top.
    final List<CourseAttendance> meters = [...summary.meters];
    meters.sort((CourseAttendance a, CourseAttendance b) {
      final int aShort = a.meter.held > 0 && !a.meter.isOkay ? 0 : 1;
      final int bShort = b.meter.held > 0 && !b.meter.isOkay ? 0 : 1;
      return aShort.compareTo(bShort);
    });

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      children: [
        _buildHeader(context, summary),
        _buildExamChips(context, summary),
        for (final _CancelHint hint in summary.cancelHints)
          _buildCancelHintCard(context, hint),
        for (final _MarksPrompt prompt in extras.marksPrompts)
          _buildMarksPromptCard(context, prompt, summary.courseNames),
        const SizedBox(height: 12),
        _buildNextClassCard(context, nextClass, summary.now),
        const SectionHeader(title: "Today's classes"),
        if (summary.schedule.classes.isEmpty)
          _buildQuietCard(
            context,
            Icons.weekend_outlined,
            'No classes scheduled today.',
          )
        else
          for (final ScheduledClass scheduledClass in summary.schedule.classes)
            _buildClassCard(context, scheduledClass, summary.now),
        const SectionHeader(title: 'Due in the next 3 days'),
        if (summary.nextDue != null) _buildNextDue(context, summary),
        if (summary.dueTasks.isEmpty)
          _buildQuietCard(
            context,
            Icons.task_alt,
            'No tasks due in the next 3 days.',
          )
        else
          for (final Task task in summary.dueTasks)
            _buildDueTaskCard(context, task, summary),
        const SectionHeader(title: 'Bus'),
        BusScheduleCard(
          week: summary.busWeek,
          todayOnly: true,
          margin: const EdgeInsets.symmetric(vertical: 4),
        ),
        if (meters.isNotEmpty) ...[
          const SectionHeader(title: 'Attendance'),
          for (final CourseAttendance courseAttendance in meters)
            AttendanceMeterCard(courseAttendance: courseAttendance),
        ],
      ],
    );
  }

  /// Greeting, date and "Week N of M" with a bar showing how far into the
  /// semester we are (US-6).
  Widget _buildHeader(BuildContext context, _TodaySummary summary) {
    final ThemeData theme = Theme.of(context);
    final String date = DateFormat('EEEE, d MMMM').format(summary.now);
    final int week = semesterWeekNumber(
      summary.now,
      summary.schedule.semesterStart,
    );
    final int totalWeeks = semesterWeekCount(
      summary.schedule.semesterStart,
      summary.schedule.semesterEnd,
    );
    final String name = summary.extras.studentName;

    // Before the semester starts the week can be 0 or less, and after it ends
    // it can be more than the total, so the bar is kept between 0 and 1.
    double progress = 0;
    if (totalWeeks > 0) {
      progress = (week / totalWeeks).clamp(0, 1).toDouble();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (name.isNotEmpty)
          Row(
            children: [
              // Tap the photo to edit About you.
              InkWell(
                customBorder: const CircleBorder(),
                onTap: _openProfile,
                child: ProfileAvatar(
                  photoPath: summary.extras.studentPhoto,
                  name: name,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Assalam o Alaikum, $name',
                  style: theme.textTheme.headlineSmall,
                ),
              ),
            ],
          ),
        Text(
          date,
          style: name.isEmpty
              ? theme.textTheme.headlineSmall
              : theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
        ),
        const SizedBox(height: 10),
        // Text above the bar (not beside it), so it fits at any text size.
        Text('Week $week of $totalWeeks', style: theme.textTheme.labelLarge),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(value: progress, minHeight: 6),
        ),
      ],
    );
  }

  /// Exam countdown chips (US-14): the next exam, and "Finals expected from"
  /// when no finals task exists yet (IIUI week 17, SPEC §6.0).
  Widget _buildExamChips(BuildContext context, _TodaySummary summary) {
    final ColorScheme colors = Theme.of(context).colorScheme;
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
        _buildInfoPill(
          icon: Icons.event_note,
          text: '$course ${exam.kind} $when',
          background: colors.tertiaryContainer,
          foreground: colors.onTertiaryContainer,
        ),
      );
    }
    final DateTime? finals = summary.extras.finalsExpected;
    if (finals != null) {
      chips.add(
        _buildInfoPill(
          icon: Icons.flag_outlined,
          text: 'Finals expected from ${DateFormat('d MMM').format(finals)}',
          background: colors.surfaceContainerHighest,
          foreground: colors.onSurfaceVariant,
        ),
      );
    }
    if (chips.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(spacing: 8, runSpacing: 6, children: chips),
    );
  }

  /// A rounded tag with an icon, like a chip, but its text wraps onto a
  /// second line instead of being cut off (long course names).
  Widget _buildInfoPill({
    required IconData icon,
    required String text,
    required Color background,
    required Color foreground,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: foreground),
          const SizedBox(width: 8),
          Flexible(
            child: Text(text, style: TextStyle(color: foreground)),
          ),
        ],
      ),
    );
  }

  /// "Next due in 5 days · Assignment 3 · Wed 23 Dec", above the due list.
  Widget _buildNextDue(BuildContext context, _TodaySummary summary) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final Task task = summary.nextDue!;
    final DateTime due = DateTime.parse(task.dueAt);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: _buildInfoPill(
          icon: Icons.upcoming_outlined,
          text:
              '${nextDueLabel(due, summary.now)} · ${task.title} · '
              '${DateFormat('EEE d MMM').format(due)}',
          background: colors.primaryContainer,
          foreground: colors.onPrimaryContainer,
        ),
      ),
    );
  }

  /// SPEC §12 "Add your marks card", word for word.
  /// "Mark today's MAD class as cancelled?" with the announcement under it.
  Widget _buildCancelHintCard(BuildContext context, _CancelHint hint) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Card(
      color: colors.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.event_busy, color: colors.onTertiaryContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Mark today's ${hint.scheduledClass.displayName} "
                        'class as cancelled?',
                        style: TextStyle(color: colors.onTertiaryContainer),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Classroom: ${hint.post.title}',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: colors.onTertiaryContainer),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.end,
              children: [
                TextButton(
                  onPressed: () {
                    _dismissedCancelHints.add(
                      _cancelHintKey(hint.scheduledClass),
                    );
                    _refresh();
                  },
                  child: const Text('Not now'),
                ),
                TextButton(
                  onPressed: () =>
                      _markAttendance(hint.scheduledClass, 'cancelled'),
                  child: const Text('Mark cancelled'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMarksPromptCard(
    BuildContext context,
    _MarksPrompt prompt,
    Map<int, String> courseNames,
  ) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final String course =
        courseNames[prompt.exam.courseId] ?? prompt.exam.title;
    final String kind = prompt.exam.kind == 'final' ? 'final' : 'mid';
    return Card(
      color: colors.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.edit_note, color: colors.onSecondaryContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'How did your $course $kind go? Add your marks so What do '
                    'I need? stays accurate.',
                    style: TextStyle(color: colors.onSecondaryContainer),
                  ),
                ),
              ],
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => _openAddMarks(prompt),
                child: const Text('Add marks'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A small card for an empty section, e.g. "No classes scheduled today."
  Widget _buildQuietCard(BuildContext context, IconData icon, String text) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(icon, color: colors.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDueTaskCard(
    BuildContext context,
    Task task,
    _TodaySummary summary,
  ) {
    final StatusColors status = StatusColors.of(context);
    final ColorScheme colors = Theme.of(context).colorScheme;
    final String? courseName = task.courseId == null
        ? null
        : summary.courseNames[task.courseId];
    final String subtitle = [?courseName, task.kind].join(' · ');
    final bool fromClassroom = task.source == sourceClassroom;
    final DueLabel due = dueLabel(DateTime.parse(task.dueAt), summary.now);
    final Color dueColor = switch (due.urgency) {
      DueUrgency.overdue => status.danger,
      DueUrgency.soon => status.warning,
      DueUrgency.later => colors.onSurfaceVariant,
    };
    final SourceBadge? badge = SourceBadge.forSource(task.source);

    return Card(
      child: ListTile(
        leading: Icon(
          fromClassroom ? Icons.school_outlined : Icons.assignment_outlined,
          semanticLabel: fromClassroom ? 'From Google Classroom' : 'Task',
        ),
        title: Text(task.title),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(subtitle),
            const SizedBox(height: 2),
            Text(
              due.text,
              style: TextStyle(color: dueColor, fontWeight: FontWeight.w600),
            ),
            if (badge != null) ...[const SizedBox(height: 6), badge],
          ],
        ),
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

  /// The big "Next class" card at the top, in the course's colour, with a
  /// countdown ("in 12 min" or "Now"), time, room and teacher (US-6).
  Widget _buildNextClassCard(
    BuildContext context,
    ScheduledClass? scheduledClass,
    DateTime now,
  ) {
    final ThemeData theme = Theme.of(context);
    if (scheduledClass == null) {
      return _buildQuietCard(
        context,
        Icons.check_circle_outline,
        'No more classes today.',
      );
    }

    final Color courseColor = Color(scheduledClass.course.color);
    final DateTime start = scheduledClass.occurrence.startsAt;
    final DateTime end = scheduledClass.occurrence.endsAt;
    final String countdown = countdownLabel(start.difference(now));
    final List<String> details = [
      '${_time(start)}–${_time(end)}',
      ?scheduledClass.room,
      ?scheduledClass.teacher,
    ];

    return Card(
      clipBehavior: Clip.antiAlias,
      child: _CourseStripe(
        color: courseColor,
        width: 6,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Next class',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Flexible so the countdown wraps instead of overflowing
                  // with very large text.
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(appCornerRadius),
                      ),
                      child: Text(
                        countdown,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                scheduledClass.displayName,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(details.join(' · ')),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildClassCard(
    BuildContext context,
    ScheduledClass scheduledClass,
    DateTime now,
  ) {
    final ThemeData theme = Theme.of(context);
    final StatusColors statusColors = StatusColors.of(context);
    final AttendanceRecord? attendance = scheduledClass.attendance;
    final bool cancelled = attendance?.status == 'cancelled';
    final ClassStatus status = _statusFor(scheduledClass, now);
    final Color statusColor = cancelled
        ? statusColors.danger
        : switch (status) {
            ClassStatus.now => theme.colorScheme.primary,
            ClassStatus.finished => theme.colorScheme.onSurfaceVariant,
            ClassStatus.upcoming => statusColors.success,
          };
    final List<String> details = [
      '${_time(scheduledClass.occurrence.startsAt)}–'
          '${_time(scheduledClass.occurrence.endsAt)}',
      ?scheduledClass.room,
      ?scheduledClass.teacher,
    ];
    final bool autoPresent =
        attendance?.source == sourceAuto && attendance?.status == 'present';
    final bool isClass = scheduledClass.occurrence.slot.kind != slotKindEvent;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: _CourseStripe(
        color: Color(scheduledClass.course.color),
        width: 5,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      scheduledClass.displayName,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Not flexible: the label is one short word, so the course
                  // name gets all the remaining width.
                  Text(
                    cancelled ? 'Cancelled' : status.label,
                    style: TextStyle(
                      color: statusColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                details.join(' · '),
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
              if (scheduledClass.occurrence.slot.source == sourceImport) ...[
                const SizedBox(height: 6),
                const SourceBadge(label: 'imported'),
              ],
              if (isClass) ...[
                const SizedBox(height: 10),
                if (attendance == null ||
                    _changingAttendance.contains(
                      _attendanceKey(scheduledClass),
                    ))
                  _buildAttendanceButtons(scheduledClass)
                else
                  _buildAttendanceResult(
                    scheduledClass,
                    attendance,
                    autoPresent,
                    statusColors,
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// The saved answer, e.g. "✓ Present", with a Change link that shows the
  /// three buttons again to fix a mistake.
  Widget _buildAttendanceResult(
    ScheduledClass scheduledClass,
    AttendanceRecord attendance,
    bool autoPresent,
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
      label = autoPresent ? 'Present (auto)' : 'Present';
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
        TextButton(
          onPressed: () {
            setState(() {
              _changingAttendance.add(_attendanceKey(scheduledClass));
            });
          },
          child: const Text('Change'),
        ),
      ],
    );
  }

  /// Present / Absent / Cancelled as one segmented button. The saved status
  /// is shown filled in, so the student can see what they picked.
  Widget _buildAttendanceButtons(ScheduledClass scheduledClass) {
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
          _markAttendance(scheduledClass, selection.first);
        },
        segments: const [
          ButtonSegment<String>(value: 'present', label: Text('Present')),
          ButtonSegment<String>(value: 'absent', label: Text('Absent')),
          ButtonSegment<String>(value: 'cancelled', label: Text('Cancelled')),
        ],
      ),
    );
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
}

/// A coloured line down the left side of a card, in the course's colour.
/// A left border is used (not a Row with a coloured box) so the card's
/// height always fits its content, whatever the text size.
class _CourseStripe extends StatelessWidget {
  final Color color;
  final double width;
  final Widget child;

  const _CourseStripe({
    required this.color,
    required this.width,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: color, width: width),
        ),
      ),
      child: child,
    );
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
  final String studentPhoto;
  final Task? nextExam;
  final DateTime? finalsExpected;
  final List<_MarksPrompt> marksPrompts;

  const _TodayExtras({
    this.studentName = '',
    this.studentPhoto = '',
    this.nextExam,
    this.finalsExpected,
    this.marksPrompts = const [],
  });
}

/// A class that a Classroom announcement says is cancelled (US-17).
class _CancelHint {
  final ScheduledClass scheduledClass;
  final ClassroomItem post;

  const _CancelHint(this.scheduledClass, this.post);
}

class _TodaySummary {
  final _TodayExtras extras;
  final List<_CancelHint> cancelHints;
  final DateTime now;
  final DaySchedule schedule;
  final List<CourseAttendance> meters;
  final List<BusDayPlan> busWeek;
  final List<Task> dueTasks;

  /// The next unfinished task, or null when nothing is due.
  final Task? nextDue;
  final Map<int, String> courseNames;

  const _TodaySummary({
    required this.now,
    required this.schedule,
    required this.meters,
    required this.busWeek,
    required this.dueTasks,
    this.nextDue,
    required this.courseNames,
    this.extras = const _TodayExtras(),
    this.cancelHints = const [],
  });
}
