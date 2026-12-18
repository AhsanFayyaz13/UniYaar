// Tasks tab in Course detail (US-13): this course's tasks (Classroom, imported
// exams and your own), with a button to add a task for this course.

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/task.dart';
import '../../repositories/task_repo.dart';
import '../../utils/constants.dart';
import '../tasks/task_form_screen.dart';

class CourseTasksTab extends StatefulWidget {
  final int courseId;

  const CourseTasksTab({super.key, required this.courseId});

  @override
  State<CourseTasksTab> createState() => _CourseTasksTabState();
}

class _CourseTasksTabState extends State<CourseTasksTab> {
  TaskRepo? _repo;
  Future<List<Task>>? _tasksFuture;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_tasksFuture == null) {
      _repo = Provider.of<TaskRepo>(context, listen: false);
      _tasksFuture = _repo!.getTasksForCourse(widget.courseId);
    }
  }

  void _reload() {
    setState(() {
      _tasksFuture = _repo!.getTasksForCourse(widget.courseId);
    });
  }

  Future<void> _openForm({Task? task}) async {
    final bool? saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) =>
            TaskFormScreen(task: task, courseId: widget.courseId),
      ),
    );
    if (saved == true && mounted) {
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Task>>(
      future: _tasksFuture,
      builder: (BuildContext context, AsyncSnapshot<List<Task>> snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError || snapshot.data == null) {
          return Center(
            child: FilledButton(
              onPressed: _reload,
              child: const Text('Try again'),
            ),
          );
        }
        final List<Task> tasks = snapshot.data!;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            FilledButton.icon(
              onPressed: () => _openForm(),
              icon: const Icon(Icons.add),
              label: const Text('Add task for this course'),
            ),
            const SizedBox(height: 8),
            if (tasks.isEmpty)
              const Card(child: ListTile(title: Text('No tasks yet.'))),
            for (final Task task in tasks) _buildTaskTile(task),
          ],
        );
      },
    );
  }

  Widget _buildTaskTile(Task task) {
    final DateTime? due = DateTime.tryParse(task.dueAt);
    final String source = switch (task.source) {
      sourceClassroom => 'Classroom',
      sourceImport => 'imported',
      _ => '',
    };
    return Card(
      child: ListTile(
        leading: Icon(
          task.done ? Icons.check_circle : Icons.radio_button_unchecked,
        ),
        title: Text(
          task.title,
          style: task.done
              ? const TextStyle(decoration: TextDecoration.lineThrough)
              : null,
        ),
        subtitle: Text(
          [
            taskKindLabels[task.kind] ?? task.kind,
            if (due != null) DateFormat('EEE d MMM · HH:mm').format(due),
          ].join(' · '),
        ),
        trailing: source.isEmpty
            ? null
            : Text(source, style: const TextStyle(fontSize: 12)),
        onTap: () => _openForm(task: task),
      ),
    );
  }
}
