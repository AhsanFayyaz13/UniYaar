// Tasks (US-11–US-13): search, group and filter saved work on both tabs.

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/task_list.dart';
import '../focus/focus_screen.dart';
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

class _TasksScreenState extends State<TasksScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  TaskRepo? _taskRepo;
  CourseRepo? _courseRepo;
  SettingsRepo? _settingsRepo;
  ClassroomSyncCoordinator? _classroomSyncCoordinator;
  List<Task> _upcomingTasks = [];
  List<Task> _doneTasks = [];
  Map<int, Course> _courses = {};
  int? _courseId;
  String _query = '';
  bool _searching = false;
  TaskSort _sort = TaskSort.date;

  /// Classroom class names by coursework id, for work from a "Classroom
  /// only" class that has no app course (e.g. "FYP F-23").
  Map<String, String> _classroomNames = {};
  ClassroomRepo? _classroomRepo;

  /// Classroom tasks added since the student last looked (shown as "New").
  final Set<String> _newTaskIds = {};
  bool _classroomOnly = false;
  bool _examsOnly = false;
  bool _showHidden = false;
  bool _needsReconnect = false;
  bool _loading = true;
  Object? _loadError;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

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
        _courses = {
          for (final Course course in courses)
            if (course.id != null) course.id!: course,
        };
        if (!_courses.containsKey(_courseId)) {
          _courseId = null;
        }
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
    if (mounted) {
      await _loadTasks();
    }
  }

  Future<void> _openForm({Task? task}) async {
    final bool? saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            TaskFormScreen(task: task, courseId: _courseId),
      ),
    );
    if (saved == true && mounted) {
      if (task == null) {
        // A new task is unfinished and may belong to a different course.
        _tabs.index = 0;
        _query = '';
        _searching = false;
        _courseId = null;
        _classroomOnly = false;
        _examsOnly = false;
      }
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

  Future<void> _chooseCourse() async {
    // Only a tap on a course or All courses changes the filter.
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheet) {
        void choose(int? id) {
          setState(() => _courseId = id);
          Navigator.pop(sheet);
        }

        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                title: const Text('All courses'),
                leading: const Icon(Icons.school_outlined),
                trailing: _courseId == null ? const Icon(Icons.check) : null,
                onTap: () => choose(null),
              ),
              for (final course in _courses.values)
                ListTile(
                  leading: CircleAvatar(
                    radius: 8,
                    backgroundColor: Color(course.color),
                  ),
                  title: Text(course.displayName),
                  subtitle: course.displayName == course.name
                      ? null
                      : Text(course.name),
                  trailing: course.id == _courseId
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () => choose(course.id),
                ),
            ],
          ),
        );
      },
    );
  }

  void _clearFilters() {
    final bool reload = _showHidden;
    setState(() {
      _searching = false;
      _query = '';
      _courseId = null;
      _classroomOnly = false;
      _examsOnly = false;
      _showHidden = false;
    });
    if (reload) {
      _loadTasks();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Search tasks',
                  border: InputBorder.none,
                ),
                textInputAction: TextInputAction.search,
                onChanged: (value) => setState(() => _query = value),
              )
            : const Text('Tasks'),
        actions: [
          IconButton(
            tooltip: _searching ? 'Close search' : 'Search tasks',
            onPressed: () => setState(() {
              _searching = !_searching;
              _query = '';
            }),
            icon: Icon(_searching ? Icons.close : Icons.search),
          ),
          if (!_searching) ...[
            PopupMenuButton<TaskSort>(
              tooltip: 'Sort tasks',
              icon: const Icon(Icons.sort),
              initialValue: _sort,
              onSelected: (value) => setState(() => _sort = value),
              itemBuilder: (_) => const [
                PopupMenuItem(value: TaskSort.date, child: Text('Date')),
                PopupMenuItem(value: TaskSort.title, child: Text('Title A–Z')),
                PopupMenuItem(value: TaskSort.course, child: Text('Course')),
              ],
            ),
            IconButton(
              tooltip: 'Sync tasks',
              onPressed: _loading ? null : _syncAndReload,
              icon: const Icon(Icons.sync),
            ),
          ],
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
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
              controller: _tabs,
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
    final DateTime now = DateTime.now();
    final List<Task> results = visibleTasks(
      tasks,
      courses: _courses,
      classroomNames: _classroomNames,
      query: _query,
      courseId: _courseId,
      classroomOnly: _classroomOnly,
      examsOnly: _examsOnly,
      sort: _sort,
      now: now,
    );
    final bool filtered =
        _query.trim().isNotEmpty ||
        _courseId != null ||
        _classroomOnly ||
        _examsOnly;
    final Course? selected = _courses[_courseId];
    return Column(
      children: [
        if (_needsReconnect)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: ClassroomReconnectBanner(onReturn: _loadTasks),
          ),
        SizedBox(
          width: double.infinity,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                ActionChip(
                  avatar: const Icon(Icons.expand_more),
                  label: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 180),
                    child: Text(
                      selected?.displayName ?? 'All courses',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  onPressed: _chooseCourse,
                ),
                const SizedBox(width: 8),
                ActionChip(
                  avatar: const Icon(Icons.timer_outlined),
                  label: const Text('Focus'),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => FocusScreen(courseId: _courseId),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('Classroom only'),
                  selected: _classroomOnly,
                  onSelected: (bool selected) {
                    setState(() {
                      _classroomOnly = selected;
                    });
                  },
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('Exams only'),
                  selected: _examsOnly,
                  onSelected: (value) => setState(() => _examsOnly = value),
                ),
                const SizedBox(width: 8),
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
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _syncAndReload,
            child: results.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    children: [
                      if (filtered) ...[
                        const SizedBox(height: 24),
                        Center(
                          child: Text(
                            'No matching tasks.',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        Center(
                          child: TextButton(
                            onPressed: _clearFilters,
                            child: const Text('Clear filters'),
                          ),
                        ),
                      ] else
                        EmptyState(title: emptyTitle, message: emptyMessage),
                    ],
                  )
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                    itemCount: results.length,
                    itemBuilder: (BuildContext context, int index) {
                      final Task task = results[index];
                      final Widget card = _buildTaskCard(task, now);
                      if (_sort != TaskSort.date || task.done) {
                        return card;
                      }
                      final String group = taskGroup(task, now);
                      if (index > 0 &&
                          taskGroup(results[index - 1], now) == group) {
                        return card;
                      }
                      final theme = Theme.of(context);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 10, bottom: 4),
                            child: Semantics(
                              header: true,
                              child: Text(
                                group,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: group == 'Overdue'
                                      ? theme.colorScheme.error
                                      : theme.colorScheme.primary,
                                ),
                              ),
                            ),
                          ),
                          card,
                        ],
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildTaskCard(Task task, DateTime now) {
    final DateTime? dueAt = DateTime.tryParse(task.dueAt);
    final String courseName = taskCourseName(task, _courses, _classroomNames);
    final String subtitle = [
      if (courseName.isNotEmpty) courseName,
      taskKindLabels[task.kind] ?? task.kind,
      ?task.location,
      if (task.hidden) 'hidden',
    ].join(' · ');
    final bool fromClassroom = task.source == sourceClassroom;
    final bool isNew = fromClassroom && _newTaskIds.contains(task.externalId);
    final Widget? badge = _buildBadge(task, isNew);

    return Card(
      child: ListTile(
        // Classroom tasks are ticked off by sync, when you turn them in (US-12).
        leading: fromClassroom
            ? SizedBox(
                width: 48,
                child: Icon(
                  task.done ? Icons.check_circle : Icons.school_outlined,
                  color: Theme.of(context).colorScheme.primary,
                  semanticLabel: 'From Google Classroom',
                ),
              )
            : Checkbox(
                semanticLabel: task.title,
                shape: const CircleBorder(),
                value: task.done,
                onChanged: (_) => _toggleDone(task),
              ),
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
              _buildDueText(task, dueAt, now),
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

  /// Show a specific local deadline even when the task is overdue.
  /// Done tasks: just the date, since "Overdue" would be wrong for them.
  Widget _buildDueText(Task task, DateTime dueAt, DateTime now) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    if (task.done || taskGroup(task, now) == 'Past exams') {
      return Text(
        DateFormat('EEE, d MMM · HH:mm').format(dueAt),
        style: TextStyle(color: colors.onSurfaceVariant),
      );
    }
    final StatusColors status = StatusColors.of(context);
    final DueLabel due = dueLabel(dueAt, now);
    final Color color = switch (due.urgency) {
      DueUrgency.overdue => status.danger,
      DueUrgency.soon => colors.primary,
      DueUrgency.later => colors.onSurfaceVariant,
    };
    return Text(
      due.urgency == DueUrgency.overdue
          ? 'Overdue · ${DateFormat('d MMM, HH:mm').format(dueAt)}'
          : due.text,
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
