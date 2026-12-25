// Adds, edits or deletes a weekly class slot (Course detail → Classes) and
// warns about overlapping times. Pops true when something was saved or deleted.

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../logic/timetable.dart';
import '../../models/class_slot.dart';
import '../../repositories/timetable_editor_repo.dart';
import '../../utils/constants.dart';

class SlotFormSheet extends StatefulWidget {
  final int courseId;
  final ClassSlot? slot;

  const SlotFormSheet({super.key, required this.courseId, this.slot});

  @override
  State<SlotFormSheet> createState() => _SlotFormSheetState();
}

class _SlotFormSheetState extends State<SlotFormSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _roomController = TextEditingController();
  final TextEditingController _teacherController = TextEditingController();
  late int _weekday;
  TimeOfDay? _startTime;
  TimeOfDay? _endTime;
  String _kind = slotKindLecture;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final ClassSlot? slot = widget.slot;
    _weekday = slot?.weekday ?? DateTime.monday;
    _startTime = _parseTime(slot?.startTime);
    _endTime = _parseTime(slot?.endTime);
    _roomController.text = slot?.room ?? '';
    _teacherController.text = slot?.teacher ?? '';
    _kind = slot?.kind ?? slotKindLecture;
  }

  @override
  void dispose() {
    _roomController.dispose();
    _teacherController.dispose();
    super.dispose();
  }

  TimeOfDay? _parseTime(String? value) {
    if (value == null) {
      return null;
    }
    final int minutes = timeToMinutes(value);
    return TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          top: 20,
          right: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.slot == null ? 'Add class time' : 'Edit class time',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: _weekday,
                  decoration: const InputDecoration(labelText: 'Weekday'),
                  items: [
                    for (
                      int day = DateTime.monday;
                      day <= DateTime.sunday;
                      day++
                    )
                      DropdownMenuItem<int>(
                        value: day,
                        child: Text(_weekdayName(day)),
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (int? value) {
                          if (value != null) {
                            setState(() {
                              _weekday = value;
                            });
                          }
                        },
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _saving ? null : () => _pickTime(isStart: true),
                  child: Text('Start: ${_formatTime(_startTime)}'),
                ),
                OutlinedButton(
                  onPressed: _saving ? null : () => _pickTime(isStart: false),
                  child: Text('End: ${_formatTime(_endTime)}'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  textInputAction: TextInputAction.next,
                  controller: _roomController,
                  decoration: const InputDecoration(labelText: 'Room'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _teacherController,
                  decoration: const InputDecoration(labelText: 'Teacher'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _kind,
                  decoration: const InputDecoration(labelText: 'Class type'),
                  items: const [
                    DropdownMenuItem<String>(
                      value: slotKindLecture,
                      child: Text('Lecture'),
                    ),
                    DropdownMenuItem<String>(
                      value: slotKindLab,
                      child: Text('Lab'),
                    ),
                    DropdownMenuItem<String>(
                      value: slotKindEvent,
                      child: Text('Event (no attendance)'),
                    ),
                  ],
                  onChanged: _saving
                      ? null
                      : (String? value) {
                          if (value != null) {
                            setState(() {
                              _kind = value;
                            });
                          }
                        },
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _saving ? null : _saveSlot,
                  child: Text(_saving ? 'Saving…' : 'Save class time'),
                ),
                // Only a saved class time can be deleted.
                if (widget.slot?.id != null) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: _saving ? null : _deleteSlot,
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Delete class time'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickTime({required bool isStart}) async {
    final TimeOfDay initial = isStart
        ? _startTime ?? const TimeOfDay(hour: 9, minute: 0)
        : _endTime ?? const TimeOfDay(hour: 10, minute: 0);
    final TimeOfDay? selected = await showTimePicker(
      context: context,
      initialTime: initial,
    );
    if (selected == null || !mounted) {
      return;
    }
    setState(() {
      if (isStart) {
        _startTime = selected;
      } else {
        _endTime = selected;
      }
    });
  }

  Future<void> _saveSlot() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final TimeOfDay? start = _startTime;
    final TimeOfDay? end = _endTime;
    if (start == null || end == null) {
      _showMessage('Choose a start and end time.');
      return;
    }
    final ClassSlot slot = ClassSlot(
      id: widget.slot?.id,
      courseId: widget.courseId,
      weekday: _weekday,
      startTime: _formatTime(start),
      endTime: _formatTime(end),
      room: _emptyToNull(_roomController.text),
      teacher: _emptyToNull(_teacherController.text),
      kind: _kind,
      source: widget.slot?.source ?? sourceManual,
    );
    final int startMinutes = timeToMinutes(slot.startTime);
    final int endMinutes = timeToMinutes(slot.endTime);
    if (endMinutes <= startMinutes) {
      _showMessage('The end time must be after the start time.');
      return;
    }

    setState(() {
      _saving = true;
    });
    try {
      final TimetableEditorRepo repo = context.read<TimetableEditorRepo>();
      final List<ClassSlot> existing = await repo.getClassSlots();
      final bool overlaps = existing.any(
        (ClassSlot other) => classSlotsOverlap(slot, other),
      );
      if (overlaps && !await _confirmOverlap()) {
        return;
      }
      await repo.saveClassSlot(slot);
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } on DatabaseException catch (error) {
      debugPrint('Saving class time failed: $error');
      _showMessage("Couldn't save the class time. Try again.");
    } on PlatformException catch (error) {
      debugPrint('Saving class time failed: $error');
      _showMessage("Couldn't save the class time. Try again.");
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  /// Deletes this class time after asking. Its past attendance is kept
  /// (the database sets its slot to null), so the meter doesn't change.
  Future<void> _deleteSlot() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Delete this class time?'),
        content: const Text(
          'Its reminders stop. Attendance you already marked is kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() {
      _saving = true;
    });
    try {
      await context.read<TimetableEditorRepo>().deleteClassSlot(
        widget.slot!.id!,
      );
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } on DatabaseException catch (error) {
      debugPrint('Deleting class time failed: $error');
      _showMessage("Couldn't delete the class time. Try again.");
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  Future<bool> _confirmOverlap() async {
    return await showDialog<bool>(
          context: context,
          builder: (BuildContext context) {
            return AlertDialog(
              scrollable: true,
              title: const Text('Class time overlaps'),
              content: const Text(
                'This class overlaps with another class. Save it anyway?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Edit'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Save anyway'),
                ),
              ],
            );
          },
        ) ??
        false;
  }

  String _weekdayName(int day) {
    const List<String> names = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return names[day - 1];
  }

  String _formatTime(TimeOfDay? value) {
    if (value == null) {
      return 'Choose time';
    }
    return '${value.hour.toString().padLeft(2, '0')}:'
        '${value.minute.toString().padLeft(2, '0')}';
  }

  String? _emptyToNull(String value) {
    final String trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
