// Today (US-6): live class and bus information, attendance and deadlines.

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
import '../../logic/today.dart';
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
import '../../widgets/attendance_meter_card.dart';
import '../../widgets/error_state.dart';
import '../../widgets/profile_avatar.dart';
import '../../widgets/section_header.dart';
import '../bus/bus_screen.dart';
import '../courses/course_detail_screen.dart';
import '../grades/add_marks_sheet.dart';
import '../settings/profile_screen.dart';
import '../tasks/task_form_screen.dart';
import '../timetable/timetable_screen.dart';
import '../timetable/study_breaks_screen.dart';
import '../../logic/study_breaks.dart';
import 'today_class_card.dart';
import 'today_deadlines.dart';

class TodayScreen extends StatefulWidget {
  final DateTime Function() now;
  final bool active;
  final VoidCallback? onViewTasks;
  final VoidCallback? onTasksChanged;
  final VoidCallback? onCoursesChanged;

  const TodayScreen({
    super.key,
    this.now = DateTime.now,
    this.active = true,
    this.onViewTasks,
    this.onTasksChanged,
    this.onCoursesChanged,
  });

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
  Timer? _clock;
  late DateTime _now;
  DateTime? _nextEnd;
  final Set<int> _savingTasks = {};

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
    _now = widget.now();
    _scheduleTick();
  }

  // Only refresh the labels each minute. Re-read SQLite at midnight and
  // when a class ends, so auto-present can fill in the finished class.
  void _scheduleTick() {
    _clock?.cancel();
    if (!widget.active) {
      return;
    }
    final DateTime now = widget.now();
    final DateTime next = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute + 1,
    );
    _clock = Timer(next.difference(now), () {
      final DateTime time = widget.now();
      final bool newDay = !DateUtils.isSameDay(_now, time);
      if (newDay || (_nextEnd != null && !time.isBefore(_nextEnd!))) {
        _refresh(reschedule: newDay);
      } else {
        setState(() => _now = time);
      }
      _scheduleTick();
    });
  }

  @override
  void didUpdateWidget(TodayScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active != oldWidget.active) {
      _scheduleTick();
      if (widget.active) {
        _todaySummary = _loadToday();
      }
    }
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
    _clock?.cancel();
    if (state == AppLifecycleState.resumed && mounted && widget.active) {
      _scheduleTick();
      _refresh();
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<_TodaySummary> _loadToday({bool reschedule = true}) async {
    final DateTime now = widget.now();
    _now = now;
    if (reschedule) {
      _startClassroomSync();
    }
    final TimetableRepo timetableRepo = _timetableRepo!;
    final AttendanceRepo attendanceRepo = _attendanceRepo!;
    await attendanceRepo.materializeAutoPresent(now);
    if (reschedule) {
      await _updateReminders(now);
    }
    final DaySchedule schedule = await timetableRepo.getDaySchedule(now);
    _nextEnd = null;
    for (final ScheduledClass item in schedule.classes) {
      final DateTime end = item.occurrence.endsAt;
      if (end.isAfter(now) && (_nextEnd == null || end.isBefore(_nextEnd!))) {
        _nextEnd = end;
      }
    }
    final List<CourseAttendance> meters = await attendanceRepo
        .getCourseMeters();
    final List<BusDayPlan> busWeek = await _busScheduleService!.loadWeek(now);
    final List<Task> tasks = await _taskRepo!.getTasks(done: false);
    final List<Course> courses = await _courseRepo!.getCourses();
    final Map<int, String> courseNames = {
      for (final Course course in courses)
        if (course.id != null) course.id!: course.displayName,
    };
    final _TodayExtras extras = await _loadExtras(now, schedule.semesterStart);
    final List<_CancelHint> cancelHints = await _loadCancelHints(now, schedule);
    return _TodaySummary(
      cancelHints: cancelHints,
      schedule: schedule,
      meters: meters,
      busWeek: busWeek,
      tasks: tasks,
      courseNames: courseNames,
      extras: extras,
    );
  }

  Future<void> _updateReminders(DateTime now) async {
    try {
      await _notificationService!.rescheduleAll(now: now);
    } catch (error) {
      // An unavailable Android notification service must not hide local data.
      debugPrint('Could not update Today reminders: $error');
      if (mounted && widget.active) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Couldn't update reminders. Pull down to retry."),
          ),
        );
      }
    }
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
        if (courseId == null || !showMarksPrompt(exam, now)) {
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
        widget.onTasksChanged?.call();
        await _refresh(reschedule: false);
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
  Future<void> _refresh({bool reschedule = true}) async {
    final Future<_TodaySummary> next = _loadToday(reschedule: reschedule);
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
        _refresh(reschedule: false);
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

  Future<void> _openSchedulePage(Widget page) async {
    await Navigator.of(context)
        .push<void>(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) {
      if (page is CourseDetailScreen || page is TimetableScreen) {
        widget.onCoursesChanged?.call();
        widget.onTasksChanged?.call();
      }
      await _refresh(reschedule: false);
    }
  }

  Future<void> _openTask([Task? task]) async {
    if (task?.source == sourceClassroom && task?.link != null) {
      await _openTaskLink(task!);
      return;
    }
    final bool? saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => TaskFormScreen(task: task),
      ),
    );
    if (saved == true && mounted) {
      widget.onTasksChanged?.call();
      await _refresh(reschedule: false);
    }
  }

  Future<void> _setTaskDone(Task task, bool done) async {
    final int? id = task.id;
    if (!mounted ||
        task.source != sourceManual ||
        id == null ||
        _savingTasks.contains(id)) {
      return;
    }
    setState(() => _savingTasks.add(id));
    try {
      await _taskRepo!.setDone(id, done);
    } catch (error) {
      debugPrint('Could not update the task: $error');
      if (mounted) {
        setState(() => _savingTasks.remove(id));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't update the task.")),
        );
      }
      return;
    }
    // Let the list reload straight away, but finish cancelling reminders
    // before offering Undo, which schedules them again.
    final Future<void> reminders = _updateReminders(widget.now());
    if (!mounted) {
      return;
    }
    widget.onTasksChanged?.call();
    await _refresh(reschedule: false);
    await reminders;
    if (!mounted) {
      return;
    }
    setState(() => _savingTasks.remove(id));
    if (done) {
      final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Task completed'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => _setTaskDone(task, false),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Today'),
        actions: [
          IconButton(
            tooltip: 'Open timetable',
            onPressed: () => _openSchedulePage(const TimetableScreen()),
            icon: const Icon(Icons.calendar_month_outlined),
          ),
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
        onPressed: () => _openTask(),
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
    final List<ScheduledClass> otherClasses = summary.schedule.classes
        .where((item) => item != nextClass)
        .toList();
    final TodayDeadlines deadlines = todayDeadlines(summary.tasks, _now);
    final gap =
        freePeriods([
              for (final c in summary.schedule.classes)
                if (c.attendance?.status != 'cancelled')
                  Period(c.occurrence.startsAt, c.occurrence.endsAt),
            ], summary.tasks)
            .where(
              (p) => DateUtils.isSameDay(p.start, _now) && p.end.isAfter(_now),
            )
            .firstOrNull;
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
        const SizedBox(height: 12),
        if (nextClass != null)
          _classCard(nextClass, featured: true)
        else if (summary.schedule.classes.isEmpty)
          _buildQuietCard(
            context,
            Icons.weekend_outlined,
            'No classes scheduled today.',
          )
        else
          _buildQuietCard(
            context,
            Icons.check_circle_outline,
            'No more classes today.',
          ),
        _buildBus(context, summary.busWeek),
        if (gap != null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.free_breakfast_outlined),
              title: Text(
                gap.start.isAfter(_now)
                    ? 'Free period · ${periodLabel(gap)}'
                    : 'Free until ${DateFormat("HH:mm").format(gap.end)}',
              ),
              subtitle: const Text('See free periods and rooms'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _openSchedulePage(const StudyBreaksScreen()),
            ),
          ),
        for (final _CancelHint hint in summary.cancelHints)
          _buildCancelHintCard(context, hint),
        _buildExamChips(context, summary, deadlines),
        if (otherClasses.isNotEmpty) ...[
          SectionHeader(
            title: nextClass == null ? "Today's classes" : 'Also today',
          ),
          for (final ScheduledClass item in otherClasses) _classCard(item),
        ],
        TodayDeadlineList(
          deadlines: deadlines,
          now: _now,
          courseNames: summary.courseNames,
          saving: _savingTasks,
          onViewTasks: widget.onViewTasks,
          onOpen: _openTask,
          onComplete: (task) => _setTaskDone(task, true),
        ),
        if (gap == null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.meeting_room_outlined),
              label: const Text('Free periods & rooms'),
              onPressed: () => _openSchedulePage(const StudyBreaksScreen()),
            ),
          ),
        for (final _MarksPrompt prompt in extras.marksPrompts)
          _buildMarksPromptCard(context, prompt, summary.courseNames),
        if (meters.isNotEmpty) ...[
          const SectionHeader(title: 'Attendance'),
          for (final CourseAttendance courseAttendance in meters)
            InkWell(
              onTap: () => _openSchedulePage(
                CourseDetailScreen(
                  course: courseAttendance.course,
                  initialTab: 1,
                ),
              ),
              child: AttendanceMeterCard(courseAttendance: courseAttendance),
            ),
        ],
      ],
    );
  }

  /// Greeting, date and "Week N of M" with a bar showing how far into the
  /// semester we are (US-6).
  Widget _buildHeader(BuildContext context, _TodaySummary summary) {
    final ThemeData theme = Theme.of(context);
    final String date = DateFormat('EEEE, d MMMM').format(_now);
    final int week = semesterWeekNumber(_now, summary.schedule.semesterStart);
    final int totalWeeks = semesterWeekCount(
      summary.schedule.semesterStart,
      summary.schedule.semesterEnd,
    );
    final String name = summary.extras.studentName;
    final String semesterLabel;
    if (week < 1) {
      semesterLabel =
          'Starts ${DateFormat("d MMM").format(summary.schedule.semesterStart)}';
    } else if (DateUtils.dateOnly(_now).isAfter(summary.schedule.semesterEnd)) {
      semesterLabel = 'Semester complete';
    } else {
      semesterLabel = 'Week $week of $totalWeeks';
    }

    // Before the semester starts the week can be 0 or less, and after it ends
    // it can be more than the total, so the bar is kept between 0 and 1.
    double progress = 0;
    if (totalWeeks > 0) {
      progress = (week / totalWeeks).clamp(0, 1).toDouble();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (name.isNotEmpty) ...[
              Semantics(
                label: 'Edit profile',
                button: true,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _openProfile,
                  child: SizedBox.square(
                    dimension: 48,
                    child: Center(
                      child: ProfileAvatar(
                        photoPath: summary.extras.studentPhoto,
                        name: name,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (name.isNotEmpty)
                    Text(
                      'Assalam o Alaikum, $name',
                      style: theme.textTheme.titleLarge,
                    ),
                  Text(
                    date,
                    style: name.isEmpty
                        ? theme.textTheme.headlineSmall
                        : theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Flexible(
              child: Text(semesterLabel, style: theme.textTheme.labelLarge),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  semanticsLabel: semesterLabel,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Exam countdown chips (US-14): the next exam, and "Finals expected from"
  /// when no finals task exists yet (IIUI week 17, SPEC §6.0).
  Widget _buildExamChips(
    BuildContext context,
    _TodaySummary summary,
    TodayDeadlines deadlines,
  ) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final List<Widget> chips = [];
    final Task? exam = summary.extras.nextExam;
    // Exams in Deadlines already have their own countdown and room.
    if (exam != null &&
        !deadlines.upcoming.any((task) => task.id == exam.id) &&
        deadlines.nextLater?.id != exam.id) {
      final DateTime due = DateTime.parse(exam.dueAt);
      final int days = daysUntil(_now, due);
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

  /// A Classroom cancellation always needs the student's confirmation.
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

  Future<void> _openTaskLink(Task task) async {
    final Uri? uri = Uri.tryParse(task.link!);
    try {
      if (uri != null && uri.scheme == 'https' && await launchUrl(uri)) {
        return;
      }
    } catch (error) {
      debugPrint('Could not open Classroom: $error');
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't open this Classroom task.")),
      );
    }
  }

  ScheduledClass? _findNextClass(_TodaySummary summary) {
    for (final ScheduledClass scheduledClass in summary.schedule.classes) {
      if (scheduledClass.attendance?.status != 'cancelled' &&
          _now.isBefore(scheduledClass.occurrence.endsAt)) {
        return scheduledClass;
      }
    }
    return null;
  }

  Widget _buildBus(BuildContext context, List<BusDayPlan> week) {
    final List<BusTripPlan> trips = todayBusTrips(week, _now);
    final ThemeData theme = Theme.of(context);
    final String direction = trips.isEmpty
        ? 'Bus for today'
        : trips.first.toCampus
        ? 'Bus to campus'
        : 'Bus home';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: () => _openSchedulePage(const BusScreen()),
        leading: Icon(
          Icons.directions_bus_outlined,
          color: theme.colorScheme.primary,
        ),
        trailing: const Icon(Icons.chevron_right),
        title: Text(
          trips.length == 1
              ? '$direction · ${trips.first.departure.time}'
              : direction,
        ),
        subtitle: trips.isEmpty
            ? const Text('No upcoming trip. View routes.')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final BusTripPlan trip in trips) ...[
                    Text(
                      [
                        if (trips.length > 1) trip.departure.time,
                        trip.departure.stop,
                        trip.route.name,
                      ].join(' · '),
                    ),
                    if (trip.mayBeLate) const Text('You may be late'),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _classCard(ScheduledClass item, {bool featured = false}) {
    final String key = _attendanceKey(item);
    return TodayClassCard(
      scheduledClass: item,
      now: _now,
      featured: featured,
      editing: _changingAttendance.contains(key),
      onOpen: () => _openSchedulePage(CourseDetailScreen(course: item.course)),
      onChange: () => setState(() => _changingAttendance.add(key)),
      onMark: (status) => _markAttendance(item, status),
    );
  }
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
  final DaySchedule schedule;
  final List<CourseAttendance> meters;
  final List<BusDayPlan> busWeek;
  final List<Task> tasks;
  final Map<int, String> courseNames;

  const _TodaySummary({
    required this.schedule,
    required this.meters,
    required this.busWeek,
    required this.tasks,
    required this.courseNames,
    this.extras = const _TodayExtras(),
    this.cancelHints = const [],
  });
}
