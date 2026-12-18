// "Which of these are your courses this semester?" (Google Classroom,
// SPEC §6.9 v2). Opens after a Google account connects, and from
// "Choose courses". Each ticked class is linked to an app course, or stays
// "Classroom only" (Classroom has no class times, so it isn't made a course).
// Pops with the ticked classes: Classroom class id → app course id or null.

import 'package:material_ui/material_ui.dart';

import '../../models/course.dart';
import '../../services/classroom_sync_coordinator.dart';

class ClassroomCoursePickerScreen extends StatefulWidget {
  final String email;
  final List<ClassroomCourseChoice> choices;
  final List<Course> courses;

  const ClassroomCoursePickerScreen({
    super.key,
    required this.email,
    required this.choices,
    required this.courses,
  });

  @override
  State<ClassroomCoursePickerScreen> createState() =>
      _ClassroomCoursePickerScreenState();
}

class _ClassroomCoursePickerScreenState
    extends State<ClassroomCoursePickerScreen> {
  // Classroom class id → ticked, and → the chosen app course (null = only
  // Classroom).
  final Map<String, bool> _chosen = {};
  final Map<String, int?> _courseIds = {};

  @override
  void initState() {
    super.initState();
    final Set<int> activeIds = {
      for (final Course course in widget.courses)
        if (course.id != null && !course.archived) course.id!,
    };
    for (final ClassroomCourseChoice choice in widget.choices) {
      final String id = choice.link.classroomCourseId;
      _chosen[id] = choice.chosen;
      // A link to an archived or deleted course starts as Classroom only.
      final int? courseId = choice.courseId;
      _courseIds[id] = activeIds.contains(courseId) ? courseId : null;
    }
  }

  int get _chosenCount => _chosen.values.where((bool chosen) => chosen).length;

  void _save() {
    final Map<String, int?> result = {};
    for (final MapEntry<String, bool> entry in _chosen.entries) {
      if (entry.value) {
        result[entry.key] = _courseIds[entry.key];
      }
    }
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Choose your courses')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text(
            'Which of these are your courses this semester?',
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(
            widget.email,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            "Classroom has no class times, so a class that doesn't match a "
            'timetable course stays Classroom only: its work still goes to '
            'Tasks.',
          ),
          const SizedBox(height: 12),
          if (widget.choices.isEmpty)
            const Text('No active Classroom courses were found.'),
          for (final ClassroomCourseChoice choice in widget.choices)
            _buildChoice(choice),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: FilledButton(
            onPressed: _save,
            child: Text(
              _chosenCount == 1
                  ? 'Save 1 course'
                  : 'Save $_chosenCount courses',
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildChoice(ClassroomCourseChoice choice) {
    final String id = choice.link.classroomCourseId;
    final bool chosen = _chosen[id] ?? false;
    final String? section = choice.link.classroomSection;
    return Card(
      child: Column(
        children: [
          CheckboxListTile(
            value: chosen,
            title: Text(choice.link.classroomName),
            subtitle: section == null ? null : Text(section),
            onChanged: (bool? value) {
              setState(() {
                _chosen[id] = value ?? false;
              });
            },
          ),
          if (chosen)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: DropdownButtonFormField<int?>(
                isExpanded: true,
                initialValue: _courseIds[id],
                decoration: const InputDecoration(labelText: 'Show it under'),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('Classroom only (Tasks)'),
                  ),
                  for (final Course course in widget.courses)
                    if (course.id != null && !course.archived)
                      DropdownMenuItem<int?>(
                        value: course.id,
                        child: Text(
                          course.displayName,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                ],
                onChanged: (int? courseId) {
                  setState(() {
                    _courseIds[id] = courseId;
                  });
                },
              ),
            ),
        ],
      ),
    );
  }
}
