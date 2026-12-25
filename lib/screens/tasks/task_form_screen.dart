// Task form (SPEC §4 screen 10, US-13): add or edit your own task (a
// presentation, a mid, …). For a Classroom task only the notes and reminders
// can change; it can be hidden or opened in Classroom. Opened from Tasks and Course detail.

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../logic/task_list.dart';
import '../../models/course.dart';
import '../../models/task.dart';
import '../../repositories/course_repo.dart';
import '../../repositories/task_repo.dart';
import '../../services/notification_service.dart';
import '../../utils/constants.dart';

/// Labels shown for the `kind` column values.
const Map<String, String> taskKindLabels = {
  'assignment': 'Assignment',
  'quiz': 'Quiz',
  'presentation': 'Presentation',
  'project': 'Project',
  'mid': 'Mid exam',
  'final': 'Final exam',
  'other': 'Other',
};

class TaskFormScreen extends StatefulWidget {
  final Task? task;

  /// Course to pre-select for a new task (from Course detail).
  final int? courseId;

  const TaskFormScreen({super.key, this.task, this.courseId});

  @override
  State<TaskFormScreen> createState() => _TaskFormScreenState();
}

class _TaskFormScreenState extends State<TaskFormScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _locationController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  String _kind = 'assignment';
  int? _courseId;
  late DateTime _dueAt;
  TimeOfDay? _endTime;
  bool _remindDayBefore = true;
  bool _remindTwoHours = true;
  List<Course> _courses = [];
  bool _saving = false;

  /// The form as it first appeared; Save only appears after a change.
  String? _initialValues;

  void _onTextChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  /// Every field joined into one string, so two moments can be compared.
  String _currentValues() {
    return [
      _titleController.text.trim(),
      _locationController.text.trim(),
      _notesController.text.trim(),
      _kind,
      '$_courseId',
      _dueAt.toIso8601String(),
      '${_endTime?.hour}:${_endTime?.minute}',
      '$_remindDayBefore',
      '$_remindTwoHours',
    ].join('|');
  }

  bool get _hasChanges => _currentValues() != _initialValues;

  bool get _isNew => widget.task == null;
  bool get _fromClassroom => widget.task?.source == sourceClassroom;

  @override
  void initState() {
    super.initState();
    // Typing rebuilds the screen, so Save appears after a change.
    _titleController.addListener(_onTextChanged);
    _locationController.addListener(_onTextChanged);
    _notesController.addListener(_onTextChanged);
    final Task? task = widget.task;
    if (task == null) {
      // New tasks default to tomorrow at 09:00.
      _dueAt = quickDueDate(DateTime.now(), QuickDue.tomorrow);
      _courseId = widget.courseId;
      return;
    }
    _titleController.text = task.title;
    _locationController.text = task.location ?? '';
    _notesController.text = task.notes ?? '';
    _kind = taskKinds.contains(task.kind) ? task.kind : 'other';
    _courseId = task.courseId;
    _dueAt = DateTime.tryParse(task.dueAt) ?? DateTime.now();
    final DateTime? end = task.endAt == null
        ? null
        : DateTime.tryParse(task.endAt!);
    if (end != null) {
      _endTime = TimeOfDay(hour: end.hour, minute: end.minute);
    }
    _remindDayBefore = task.remindDayBefore;
    _remindTwoHours = task.remindTwoHours;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_courses.isEmpty) {
      _loadCourses();
    }
  }

  Future<void> _loadCourses() async {
    try {
      final List<Course> courses = await Provider.of<CourseRepo>(
        context,
        listen: false,
      ).getCourses();
      if (mounted) {
        setState(() {
          _courses = courses;
        });
      }
    } catch (error) {
      debugPrint('Could not load courses for the task form: $error');
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _locationController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _initialValues ??= _currentValues();
    final String title = _isNew
        ? 'Add task'
        : _fromClassroom
        ? 'Classroom task'
        : 'Edit task';
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (_hasChanges)
            IconButton(
              tooltip: 'Save task',
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check),
            ),
          if (!_isNew && !_fromClassroom)
            IconButton(
              tooltip: 'Delete task',
              onPressed: _saving ? null : _delete,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            if (_fromClassroom)
              ..._buildClassroomDetails()
            else
              ..._buildFields(),
            const SizedBox(height: 12),
            TextFormField(
              controller: _notesController,
              decoration: const InputDecoration(labelText: 'Notes'),
              maxLines: 3,
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Remind me 1 day before'),
              value: _remindDayBefore,
              onChanged: (bool value) {
                setState(() {
                  _remindDayBefore = value;
                });
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Remind me 2 hours before'),
              value: _remindTwoHours,
              onChanged: (bool value) {
                setState(() {
                  _remindTwoHours = value;
                });
              },
            ),
            const SizedBox(height: 16),
            if (_hasChanges)
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Saving…' : 'Save task'),
              ),
            if (_fromClassroom)
              TextButton(
                onPressed: _saving ? null : _toggleHidden,
                child: Text(
                  widget.task!.hidden ? 'Show this task' : 'Hide this task',
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Read-only details of a Classroom task (they come from Classroom, US-13).
  List<Widget> _buildClassroomDetails() {
    final Task task = widget.task!;
    String courseName = '';
    for (final Course course in _courses) {
      if (course.id == task.courseId) {
        courseName = course.displayName;
      }
    }
    return [
      Text(task.title, style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 4),
      Text(
        [
          if (courseName.isNotEmpty) courseName,
          taskKindLabels[task.kind] ?? task.kind,
          'Due ${DateFormat('EEE d MMM · HH:mm').format(_dueAt)}',
        ].join(' · '),
      ),
      const SizedBox(height: 4),
      const Text(
        'From Google Classroom. Only notes and reminders can be changed here.',
      ),
      if (task.link != null)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _openLink(task.link!),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Open in Classroom'),
          ),
        ),
    ];
  }

  List<Widget> _buildFields() {
    return [
      TextFormField(
        textInputAction: TextInputAction.next,
        key: const Key('taskTitle'),
        controller: _titleController,
        decoration: const InputDecoration(
          labelText: 'Title',
          hintText: 'e.g. MAD presentation',
        ),
        textCapitalization: TextCapitalization.sentences,
        validator: (String? value) =>
            (value == null || value.trim().isEmpty) ? 'Enter a title.' : null,
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: _kind,
        decoration: const InputDecoration(labelText: 'Type'),
        items: [
          for (final String kind in taskKinds)
            DropdownMenuItem<String>(
              value: kind,
              child: Text(taskKindLabels[kind] ?? kind),
            ),
        ],
        onChanged: (String? value) {
          if (value != null) {
            setState(() {
              _kind = value;
            });
          }
        },
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<int?>(
        isExpanded: true,
        initialValue: _courseIdIfKnown(),
        decoration: const InputDecoration(labelText: 'Course'),
        items: [
          const DropdownMenuItem<int?>(value: null, child: Text('No course')),
          for (final Course course in _courses)
            DropdownMenuItem<int?>(
              value: course.id,
              child: Text(course.displayName),
            ),
        ],
        onChanged: (int? value) {
          setState(() {
            _courseId = value;
          });
        },
      ),
      const SizedBox(height: 8),
      if (_isNew) ...[
        Wrap(
          spacing: 8,
          children: [
            _dueChoice(QuickDue.tonight, 'Tonight'),
            _dueChoice(QuickDue.tomorrow, 'Tomorrow'),
            _dueChoice(QuickDue.nextWeek, 'In 7 days'),
          ],
        ),
        const SizedBox(height: 4),
      ],
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.event_outlined),
              label: Text(DateFormat('EEE d MMM yyyy').format(_dueAt)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _pickTime,
              icon: const Icon(Icons.schedule),
              label: Text('Due ${DateFormat('HH:mm').format(_dueAt)}'),
            ),
          ),
        ],
      ),
      if (_kind == 'mid' || _kind == 'final' || _kind == 'presentation') ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _pickEndTime,
          icon: const Icon(Icons.timelapse),
          label: Text(
            _endTime == null
                ? 'Add end time (optional)'
                : 'Ends ${_endTime!.format(context)}',
          ),
        ),
      ],
      const SizedBox(height: 12),
      TextFormField(
        key: const Key('taskLocation'),
        controller: _locationController,
        decoration: const InputDecoration(
          labelText: 'Place (optional)',
          hintText: 'e.g. Lab 5',
        ),
      ),
    ];
  }

  Widget _dueChoice(QuickDue choice, String label) {
    final DateTime date = quickDueDate(DateTime.now(), choice);
    return ChoiceChip(
      label: Text(label),
      tooltip: DateFormat('EEE d MMM, HH:mm').format(date),
      selected: date == _dueAt,
      onSelected: (_) {
        setState(() => _dueAt = quickDueDate(DateTime.now(), choice));
      },
    );
  }

  /// The dropdown needs a value that is in its list; the course may still be loading.
  int? _courseIdIfKnown() {
    for (final Course course in _courses) {
      if (course.id == _courseId) {
        return _courseId;
      }
    }
    return null;
  }

  Future<void> _pickDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _dueAt,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null && mounted) {
      setState(() {
        _dueAt = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _dueAt.hour,
          _dueAt.minute,
        );
      });
    }
  }

  Future<void> _pickTime() async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _dueAt.hour, minute: _dueAt.minute),
    );
    if (picked != null && mounted) {
      setState(() {
        _dueAt = DateTime(
          _dueAt.year,
          _dueAt.month,
          _dueAt.day,
          picked.hour,
          picked.minute,
        );
      });
    }
  }

  Future<void> _pickEndTime() async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime:
          _endTime ??
          TimeOfDay(hour: (_dueAt.hour + 1) % 24, minute: _dueAt.minute),
    );
    if (picked != null && mounted) {
      setState(() {
        _endTime = picked;
      });
    }
  }

  Future<void> _openLink(String link) async {
    final Uri? uri = Uri.tryParse(link);
    if (uri == null || !await launchUrl(uri)) {
      _showMessage("Couldn't open this Classroom task.");
    }
  }

  Future<void> _save() async {
    if (!_fromClassroom && !(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    String? endAt;
    final TimeOfDay? end = _endTime;
    final bool hasEnd =
        _kind == 'mid' || _kind == 'final' || _kind == 'presentation';
    if (hasEnd && end != null) {
      final DateTime endDate = DateTime(
        _dueAt.year,
        _dueAt.month,
        _dueAt.day,
        end.hour,
        end.minute,
      );
      if (!endDate.isAfter(_dueAt)) {
        _showMessage('The end time must be after the start.');
        return;
      }
      endAt = endDate.toIso8601String();
    }

    final Task? old = widget.task;
    final String location = _locationController.text.trim();
    final String notes = _notesController.text.trim();
    final Task task = Task(
      id: old?.id,
      courseId: _fromClassroom ? old!.courseId : _courseId,
      kind: _fromClassroom ? old!.kind : _kind,
      title: _fromClassroom ? old!.title : _titleController.text.trim(),
      dueAt: _fromClassroom ? old!.dueAt : _dueAt.toIso8601String(),
      endAt: _fromClassroom ? old!.endAt : endAt,
      location: location.isEmpty ? null : location,
      notes: notes.isEmpty ? null : notes,
      done: old?.done ?? false,
      doneAt: old?.doneAt,
      hidden: old?.hidden ?? false,
      remindDayBefore: _remindDayBefore,
      remindTwoHours: _remindTwoHours,
      source: old?.source ?? sourceManual,
      externalId: old?.externalId,
      link: old?.link,
    );
    await _run(() => context.read<TaskRepo>().saveTask(task));
  }

  Future<void> _toggleHidden() async {
    final Task task = widget.task!;
    await _run(
      () => context.read<TaskRepo>().setHidden(task.id!, !task.hidden),
    );
  }

  Future<void> _delete() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Delete this task?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final int id = widget.task!.id!;
    await _run(() => context.read<TaskRepo>().deleteTask(id));
  }

  /// Saves, then updates reminders. The task is kept even if reminders fail.
  Future<void> _run(Future<Object?> Function() action) async {
    setState(() {
      _saving = true;
    });
    try {
      await action();
    } catch (error) {
      debugPrint('Could not save the task: $error');
      if (mounted) {
        setState(() {
          _saving = false;
        });
        _showMessage("Couldn't save the task. Try again.");
      }
      return;
    }
    if (!mounted) {
      return;
    }
    try {
      await context.read<NotificationService>().rescheduleAll();
    } catch (error) {
      debugPrint('Could not update task reminders: $error');
      if (mounted) {
        _showMessage("The task was saved, but reminders couldn't be updated.");
      }
    }
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
