// Tasks tab (SPEC §4 screen 9, US-11–US-13): Upcoming and Done tabs, a
// Classroom filter, "New" badges on new Classroom tasks, ticking tasks off,
// adding your own tasks, and a Reconnect banner when the Google sign-in expired.

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/course.dart';
import '../../models/task.dart';
import '../../repositories/course_repo.dart';
import '../../repositories/settings_repo.dart';
import '../../repositories/task_repo.dart';
import '../../services/classroom_service.dart';
import '../../services/classroom_sync_coordinator.dart';
import '../../services/notification_service.dart';
import '../../utils/constants.dart';
import '../../widgets/classroom_reconnect_banner.dart';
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
                    emptyMessage: 'No upcoming tasks.',
                  ),
                  _buildTaskList(
                    _doneTasks,
                    emptyMessage: 'No completed tasks.',
                  ),
                ],
              ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _openForm(),
          icon: const Icon(Icons.add),
          label: const Text('Add task'),
        ),
      ),
    );
  }

  Widget _buildLoadError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text("Tasks couldn't be loaded."),
            const SizedBox(height: 12),
            FilledButton(onPressed: _loadTasks, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }

  Widget _buildTaskList(List<Task> tasks, {required String emptyMessage}) {
    final List<Task> visibleTasks = tasks
        .where((Task task) => !_classroomOnly || task.source == sourceClassroom)
        .toList();
    return Column(
      children: [
        if (_needsReconnect)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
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
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Center(child: Text(emptyMessage)),
                      ),
                    ],
                  )
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 88),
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
        ? ''
        : _courseNames[task.courseId] ?? '';
    final String subtitle = [
      if (courseName.isNotEmpty) courseName,
      taskKindLabels[task.kind] ?? task.kind,
      if (dueAt != null) DateFormat('EEE, d MMM · HH:mm').format(dueAt),
      if (task.hidden) 'hidden',
    ].join(' · ');
    final bool fromClassroom = task.source == sourceClassroom;
    final bool isNew = fromClassroom && _newTaskIds.contains(task.externalId);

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
        subtitle: Text(subtitle),
        trailing: _buildBadge(task, isNew),
        onTap: () => _openForm(task: task),
      ),
    );
  }

  /// Source badge (SPEC §11): New / Classroom / imported.
  Widget? _buildBadge(Task task, bool isNew) {
    if (isNew) {
      return Chip(
        label: const Text('New from Classroom'),
        labelStyle: const TextStyle(fontSize: 11),
        visualDensity: VisualDensity.compact,
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      );
    }
    if (task.source == sourceClassroom) {
      return const Text('Classroom', style: TextStyle(fontSize: 12));
    }
    if (task.source == sourceImport) {
      return const Text('imported', style: TextStyle(fontSize: 12));
    }
    return null;
  }
}
