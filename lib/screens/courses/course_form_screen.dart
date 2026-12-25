// Adds or edits a course and its manual course settings (US-3).

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../models/course.dart';
import '../../repositories/course_repo.dart';
import '../../utils/constants.dart';

class CourseFormScreen extends StatefulWidget {
  final Course? course;

  const CourseFormScreen({super.key, this.course});

  @override
  State<CourseFormScreen> createState() => _CourseFormScreenState();
}

class _CourseFormScreenState extends State<CourseFormScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _shortNameController;
  late final TextEditingController _codeController;
  late final TextEditingController _creditHoursController;
  late final TextEditingController _instructorController;
  late final TextEditingController _roomController;
  late final TextEditingController _attendanceRuleController;
  late final TextEditingController _reminderMinutesController;
  int _color = coursePalette.first;
  bool _saving = false;

  /// The form as it opened; Save only appears after something changes.
  String _initialValues = '';

  @override
  void initState() {
    super.initState();
    final Course? course = widget.course;
    _nameController = TextEditingController(text: course?.name ?? '');
    _shortNameController = TextEditingController(text: course?.shortName ?? '');
    _codeController = TextEditingController(text: course?.code ?? '');
    _creditHoursController = TextEditingController(
      text: course?.creditHours.toString() ?? '3',
    );
    _instructorController = TextEditingController(
      text: course?.instructor ?? '',
    );
    _roomController = TextEditingController(text: course?.room ?? '');
    _attendanceRuleController = TextEditingController(
      text: course?.attendanceRule?.toString() ?? '',
    );
    _reminderMinutesController = TextEditingController(
      text: course?.reminderMinutes?.toString() ?? '',
    );
    _color = course?.color ?? coursePalette.first;
    _initialValues = _currentValues();
  }

  List<TextEditingController> get _controllers => [
    _nameController,
    _shortNameController,
    _codeController,
    _creditHoursController,
    _instructorController,
    _roomController,
    _attendanceRuleController,
    _reminderMinutesController,
  ];

  /// Every field and the colour joined into one string, so two moments
  /// of the form can be compared.
  String _currentValues() {
    final List<String> parts = [];
    for (final TextEditingController controller in _controllers) {
      parts.add(controller.text.trim());
    }
    parts.add('$_color');
    return parts.join('|');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _shortNameController.dispose();
    _codeController.dispose();
    _creditHoursController.dispose();
    _instructorController.dispose();
    _roomController.dispose();
    _attendanceRuleController.dispose();
    _reminderMinutesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.course == null ? 'Add course' : 'Edit course'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            TextFormField(
              textInputAction: TextInputAction.next,
              controller: _nameController,
              decoration: const InputDecoration(labelText: 'Course name'),
              textCapitalization: TextCapitalization.words,
              validator: (String? value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Enter a course name.';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              textInputAction: TextInputAction.next,
              controller: _shortNameController,
              decoration: const InputDecoration(
                labelText: 'Short name (optional)',
              ),
              textCapitalization: TextCapitalization.characters,
            ),
            const SizedBox(height: 12),
            TextFormField(
              textInputAction: TextInputAction.next,
              controller: _codeController,
              decoration: const InputDecoration(labelText: 'Course code'),
              textCapitalization: TextCapitalization.characters,
            ),
            const SizedBox(height: 12),
            TextFormField(
              textInputAction: TextInputAction.next,
              controller: _creditHoursController,
              decoration: const InputDecoration(labelText: 'Credit hours'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: _validateCreditHours,
            ),
            const SizedBox(height: 12),
            TextFormField(
              textInputAction: TextInputAction.next,
              controller: _instructorController,
              decoration: const InputDecoration(
                labelText: 'Instructor (optional)',
              ),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 12),
            TextFormField(
              textInputAction: TextInputAction.next,
              controller: _roomController,
              decoration: const InputDecoration(labelText: 'Room (optional)'),
            ),
            const SizedBox(height: 16),
            Text(
              'Course colour',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (int index = 0; index < coursePalette.length; index++)
                  ChoiceChip(
                    label: Text('Colour ${index + 1}'),
                    avatar: CircleAvatar(
                      backgroundColor: Color(coursePalette[index]),
                    ),
                    selected: _color == coursePalette[index],
                    onSelected: _saving
                        ? null
                        : (bool selected) {
                            if (selected) {
                              setState(() {
                                _color = coursePalette[index];
                              });
                            }
                          },
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextFormField(
              textInputAction: TextInputAction.next,
              controller: _attendanceRuleController,
              decoration: const InputDecoration(
                labelText: 'Attendance rule (optional, 0.50–0.95)',
                helperText: 'Leave blank to use the semester rule.',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: _validateAttendanceRule,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _reminderMinutesController,
              decoration: const InputDecoration(
                labelText: 'Reminder minutes (optional, 0–120)',
                helperText: 'Leave blank to use the global reminder.',
              ),
              keyboardType: TextInputType.number,
              validator: _validateReminderMinutes,
            ),
            const SizedBox(height: 20),
            // Shown only once something was changed.
            ListenableBuilder(
              listenable: Listenable.merge(_controllers),
              builder: (BuildContext context, Widget? child) {
                if (_currentValues() == _initialValues) {
                  return const SizedBox.shrink();
                }
                return FilledButton(
                  onPressed: _saving ? null : _saveCourse,
                  child: Text(_saving ? 'Saving…' : 'Save course'),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  String? _validateCreditHours(String? value) {
    final double? creditHours = double.tryParse(value?.trim() ?? '');
    if (creditHours == null || !creditHours.isFinite || creditHours <= 0) {
      return 'Enter credit hours greater than zero.';
    }
    return null;
  }

  String? _validateAttendanceRule(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null;
    }
    final double? rule = double.tryParse(value.trim());
    if (rule == null ||
        !rule.isFinite ||
        rule < minAttendanceRule ||
        rule > maxAttendanceRule) {
      return 'Enter a rule from 0.50 to 0.95.';
    }
    return null;
  }

  String? _validateReminderMinutes(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null;
    }
    final int? minutes = int.tryParse(value.trim());
    if (minutes == null ||
        minutes < minReminderMinutes ||
        minutes > maxReminderMinutes) {
      return 'Enter a value from 0 to 120.';
    }
    return null;
  }

  Future<void> _saveCourse() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final Course? existing = widget.course;
    final String attendanceRule = _attendanceRuleController.text.trim();
    final String reminderMinutes = _reminderMinutesController.text.trim();
    final Course course = Course(
      id: existing?.id,
      name: _nameController.text.trim(),
      shortName: _emptyToNull(_shortNameController.text),
      code: _emptyToNull(_codeController.text),
      creditHours: double.parse(_creditHoursController.text.trim()),
      instructor: _emptyToNull(_instructorController.text),
      room: _emptyToNull(_roomController.text),
      color: _color,
      attendanceRule: attendanceRule.isEmpty
          ? null
          : double.parse(attendanceRule),
      reminderMinutes: reminderMinutes.isEmpty
          ? null
          : int.parse(reminderMinutes),
      actualGrade: existing?.actualGrade,
      repeatOldGrade: existing?.repeatOldGrade,
      source: existing?.source ?? sourceManual,
      archived: existing?.archived ?? false,
    );
    setState(() {
      _saving = true;
    });
    try {
      await context.read<CourseRepo>().saveCourse(course);
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } on DatabaseException catch (error) {
      debugPrint('Saving course failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't save the course. Try again.")),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  String? _emptyToNull(String value) {
    final String trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
