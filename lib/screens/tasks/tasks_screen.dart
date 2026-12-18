// Tasks tab (SPEC §4 screen 9, US-11–US-13): Upcoming and Done tabs, a
// Classroom filter, "New" badges on new Classroom tasks, ticking tasks off,
// adding your own tasks, and a Reconnect banner when the Google sign-in expired.
// Upcoming tasks show "Due tomorrow 14:00" (amber) or "Overdue" (red).

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/time_labels.dart';
import '../../models/course.dart';
import '../../models/task.dart';
import '../../repositories/classroom_repo.dart';
import '../../repositories/course_repo.dart';
import '../../repositories/settings_repo.dart';
import '../../repositories/task_repo.dart';
import '../../services/classroom_service.dart';
import '../../services/classroom_sync_coordinator.dart';
import '../../services/notification_service.dart';
import '../../utils/constants.dart';
import '../../utils/theme.dart';
import '../../widgets/classroom_reconnect_banner.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_state.dart';
import '../../widgets/source_badge.dart';
import 'task_form_screen.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  TaskRepo? _taskRepo;
  CourseRepo? _courseRepo;
  SettingsRepo? _settingsRepo;
  ClassroomSyncCoordinator? _classroomSyncCoordinator;
  List<Task> _upcomingTasks = [];
  List<Task> _doneTasks = [];
  Map<int, String> _courseNames = {};

  /// Classroom class names by coursework id, for work from a "Classroom
  /// only" class that has no app course (e.g. "FYP F-23").
  Map<String, String> _classroomNames = {};
  ClassroomRepo? _classroomRepo;

  /// Classroom tasks added since the student last looked (shown as "New").
  final Set<String> _newTaskIds = {};
  bool _classroomOnly = false;
  bool _showHidden = false;
  bool _needsReconnect = false;
  bool _loading = true;
  Object? _loadError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_taskRepo == null) {
      _taskRepo = Provider.of<TaskRepo>(context, listen: false);
      _courseRepo = Provider.of<CourseRepo>(context, listen: false);
      _settingsRepo = Provider.of<SettingsRepo>(context, listen: false);
      _classroomSyncCoordinator = Provider.of<ClassroomSyncCoordinator>(
        context,
        listen: false,
      );
      try {
        _classroomRepo = Provider.of<ClassroomRepo>(context, listen: false);
      } on ProviderNotFoundException {
        // Only the labels need it, so Tasks still works without it.
        _classroomRepo = null;
      }
      _loadTasks();
    }
  }

  Future<void> _loadTasks() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final List<Task> upcoming = await _taskRepo!.getTasks(
        done: false,
        includeHidden: _showHidden,
      );
      final List<Task> done = await _taskRepo!.getTasks(
        done: true,
        includeHidden: _showHidden,
      );
      final List<Course> courses = await _courseRepo!.getCourses();
      final Set<String> newIds = await _taskRepo!.takeNewClassroomTaskIds();
      final Map<String, String> classroomNames = await _loadClassroomNames();
      final bool needsReconnect =
          await _settingsRepo!.getBool(SettingsKeys.classroomConnected) &&
          await _settingsRepo!.getBool(SettingsKeys.classroomNeedsReconnect);
      if (!mounted) {
        return;
      }
      setState(() {
        _upcomingTasks = upcoming;
        _doneTasks = done;
        _courseNames = {
          for (final Course course in courses)
            if (course.id != null) course.id!: course.displayName,
        };
        _classroomNames = classroomNames;
        _newTaskIds.addAll(newIds);
        _needsReconnect = needsReconnect;
        _loading = false;
      });
    } catch (error) {
      debugPrint('Could not load tasks: $error');
      if (mounted) {
        setState(() {
          _loadError = error;
          _loading = false;
        });
      }
    }
  }

  /// The labels are only a nicety, so a failure leaves them empty.
  Future<Map<String, String>> _loadClassroomNames() async {
    final ClassroomRepo? repo = _classroomRepo;
    if (repo == null) {
      return {};
    }
    try {
      return await repo.getClassNamesByWorkId();
    } catch (error) {
      debugPrint('Could not load Classroom class names: $error');
      return {};
    }
  }

  Future<void> _syncAndReload() async {
    try {
      if (await _settingsRepo!.getBool(SettingsKeys.classroomConnected)) {
        await _classroomSyncCoordinator!.syncNow();
      }
    } catch (error) {
      debugPrint('Classroom task refresh failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(classroomProblemMessage(classroomProblemFor(error))),
          ),
        );
      }
    }
    await _loadTasks();
  }

  Future<void> _openForm({Task? task}) async {
    final bool? saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => TaskFormScreen(task: task),
      ),
    );
    if (saved == true && mounted) {
      await _loadTasks();
    }
  }

  Future<void> _toggleDone(Task task) async {
    try {
      await _taskRepo!.setDone(task.id!, !task.done);
    } catch (error) {
      debugPrint('Could not update the task: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't update the task.")),
        );
      }
      return;
    }
    await _loadTasks();
    // Done tasks get no reminders; a failure here keeps the saved task.
    try {
      if (mounted) {
        await context.read<NotificationService>().rescheduleAll();
      }
    } catch (error) {
      debugPrint('Could not update task reminders: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Tasks'),
          actions: [
            IconButton(
              tooltip: 'Sync tasks',
              onPressed: _loading ? null : _syncAndReload,
              icon: const Icon(Icons.sync),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Upcoming'),
              Tab(text: 'Done'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _loadError != null
            ? _buildLoadError()
            : TabBarView(
                children: [
                  _buildTaskList(
                    _upcomingTasks,
                    emptyTitle: 'No upcoming tasks.',
                    emptyMessage:
                        'Tap Add task, or connect Google Classroom in More.',
                  ),
                  _buildTaskList(
                    _doneTasks,
                    emptyTitle: 'No completed tasks.',
                    emptyMessage: 'Tasks you tick off will show here.',
                  ),
                ],
              ),
        floatingActionButton: // The button grows at most 1.3× with large text, so it stays
            // narrower than the screen.
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: FloatingActionButton.extended(
                onPressed: () => _openForm(),
                icon: const Icon(Icons.add),
                label: const Text('Add task'),
              ),
            ),
      ),
    );
  }

  Widget _buildLoadError() {
    return ErrorState(title: "Tasks couldn't be loaded.", onRetry: _loadTasks);
  }

  Widget _buildTaskList(
    List<Task> tasks, {
    required String emptyTitle,
    required String emptyMessage,
  }) {
    final List<Task> visibleTasks = tasks
        .where((Task task) => !_classroomOnly || task.source == sourceClassroom)
        .toList();
    return Column(
      children: [
        if (_needsReconnect)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: ClassroomReconnectBanner(onReturn: _loadTasks),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Wrap(
            spacing: 8,
            children: [
              FilterChip(
                label: const Text('Classroom only'),
                selected: _classroomOnly,
                onSelected: (bool selected) {
                  setState(() {
                    _classroomOnly = selected;
                  });
                },
              ),
              FilterChip(
                label: const Text('Show hidden'),
                selected: _showHidden,
                onSelected: (bool selected) {
                  _showHidden = selected;
                  _loadTasks();
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _syncAndReload,
            child: visibleTasks.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 40),
                      EmptyState(title: emptyTitle, message: emptyMessage),
                    ],
                  )
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                    itemCount: visibleTasks.length,
                    itemBuilder: (BuildContext context, int index) =>
                        _buildTaskCard(visibleTasks[index]),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildTaskCard(Task task) {
    final DateTime? dueAt = DateTime.tryParse(task.dueAt);
    final String courseName = task.courseId == null
        ? _classroomNames[task.externalId] ?? ''
        : _courseNames[task.courseId] ?? '';
    final String subtitle = [
      if (courseName.isNotEmpty) courseName,
      taskKindLabels[task.kind] ?? task.kind,
      if (task.hidden) 'hidden',
    ].join(' · ');
    final bool fromClassroom = task.source == sourceClassroom;
    final bool isNew = fromClassroom && _newTaskIds.contains(task.externalId);
    final Widget? badge = _buildBadge(task, isNew);

    return Card(
      child: ListTile(
        // Classroom tasks are ticked off by sync, when you turn them in (US-12).
        leading: fromClassroom
            ? Icon(
                task.done ? Icons.check_circle : Icons.school_outlined,
                semanticLabel: 'From Google Classroom',
              )
            : Checkbox(value: task.done, onChanged: (_) => _toggleDone(task)),
        title: Text(
          task.title,
          style: task.done
              ? const TextStyle(decoration: TextDecoration.lineThrough)
              : null,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(subtitle),
            if (dueAt != null) ...[
              const SizedBox(height: 2),
              _buildDueText(task, dueAt),
            ],
            // The badge sits under the title, not on the right, so long
            // titles keep the full width.
            if (badge != null) ...[const SizedBox(height: 6), badge],
          ],
        ),
        onTap: () => _openForm(task: task),
      ),
    );
  }

  /// Upcoming tasks: "Due tomorrow 14:00" in amber or "Overdue" in red.
  /// Done tasks: just the date, since "Overdue" would be wrong for them.
  Widget _buildDueText(Task task, DateTime dueAt) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    if (task.done) {
      return Text(
        DateFormat('EEE, d MMM · HH:mm').format(dueAt),
        style: TextStyle(color: colors.onSurfaceVariant),
      );
    }
    final StatusColors status = StatusColors.of(context);
    final DueLabel due = dueLabel(dueAt, DateTime.now());
    final Color color = switch (due.urgency) {
      DueUrgency.overdue => status.danger,
      DueUrgency.soon => status.warning,
      DueUrgency.later => colors.onSurfaceVariant,
    };
    return Text(
      due.text,
      style: TextStyle(color: color, fontWeight: FontWeight.w600),
    );
  }

  /// Source badge (SPEC §11): New / Classroom / imported.
  Widget? _buildBadge(Task task, bool isNew) {
    if (isNew) {
      final ColorScheme colors = Theme.of(context).colorScheme;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: colors.primaryContainer,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          'New from Classroom',
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: colors.onPrimaryContainer),
        ),
      );
    }
    return SourceBadge.forSource(task.source);
  }
}
