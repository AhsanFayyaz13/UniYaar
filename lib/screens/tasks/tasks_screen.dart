// Shows upcoming and completed tasks, including synced Classroom deadlines.

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/course.dart';
import '../../models/task.dart';
import '../../repositories/course_repo.dart';
import '../../repositories/settings_repo.dart';
import '../../repositories/task_repo.dart';
import '../../services/classroom_sync_coordinator.dart';
import '../../utils/constants.dart';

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
  bool _classroomOnly = false;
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
      final List<List<Task>> tasks = await Future.wait([
        _taskRepo!.getTasks(done: false),
        _taskRepo!.getTasks(done: true),
      ]);
      final List<Course> courses = await _courseRepo!.getCourses();
      if (!mounted) {
        return;
      }
      setState(() {
        _upcomingTasks = tasks[0];
        _doneTasks = tasks[1];
        _courseNames = {
          for (final Course course in courses)
            if (course.id != null) course.id!: course.displayName,
        };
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
          const SnackBar(
            content: Text(
              'Classroom could not sync. Your saved tasks were kept.',
            ),
          ),
        );
      }
    }
    await _loadTasks();
  }

  Future<void> _openLink(Task task) async {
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
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FilterChip(
              label: const Text('Classroom only'),
              selected: _classroomOnly,
              onSelected: (bool selected) {
                setState(() {
                  _classroomOnly = selected;
                });
              },
            ),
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
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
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
      task.kind,
      if (dueAt != null) DateFormat('EEE, d MMM · HH:mm').format(dueAt),
    ].join(' · ');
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
        onTap: task.link == null ? null : () => _openLink(task),
      ),
    );
  }
}
