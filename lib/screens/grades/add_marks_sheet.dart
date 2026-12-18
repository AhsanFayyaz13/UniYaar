// Add marks sheet (SPEC §4 screen 14, US-15): adds or edits one marked item,
// e.g. Quiz 1: 8/10, inside a course component.

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/component.dart';
import '../../models/mark.dart';
import '../../repositories/marks_repo.dart';
import '../../utils/format.dart';

class AddMarksSheet extends StatefulWidget {
  final List<Component> components;
  final Mark? mark;

  /// The component to pre-select for a new mark.
  final int? componentId;

  const AddMarksSheet({
    super.key,
    required this.components,
    this.mark,
    this.componentId,
  });

  @override
  State<AddMarksSheet> createState() => _AddMarksSheetState();
}

class _AddMarksSheetState extends State<AddMarksSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _obtainedController = TextEditingController();
  final TextEditingController _totalController = TextEditingController();
  int? _componentId;
  DateTime _date = DateTime.now();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final Mark? mark = widget.mark;
    if (mark != null) {
      _componentId = mark.componentId;
      _titleController.text = mark.title;
      _obtainedController.text = formatNumber(mark.obtained);
      _totalController.text = formatNumber(mark.total);
      if (mark.date != null) {
        _date = DateTime.tryParse(mark.date!) ?? DateTime.now();
      }
    } else {
      _componentId = widget.componentId;
      if (_componentId == null && widget.components.isNotEmpty) {
        _componentId = widget.components.first.id;
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _obtainedController.dispose();
    _totalController.dispose();
    super.dispose();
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
                  // A prefilled new mark (no id yet, e.g. from Classroom) is still
                  // "Add marks".
                  widget.mark?.id == null ? 'Add marks' : 'Edit marks',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: _componentId,
                  decoration: const InputDecoration(labelText: 'Component'),
                  items: [
                    for (final Component component in widget.components)
                      DropdownMenuItem<int>(
                        value: component.id,
                        child: Text(
                          '${component.name} (${formatNumber(component.weight)}%)',
                        ),
                      ),
                  ],
                  validator: (int? value) =>
                      value == null ? 'Choose a component.' : null,
                  onChanged: _saving
                      ? null
                      : (int? value) {
                          setState(() {
                            _componentId = value;
                          });
                        },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('markTitle'),
                  controller: _titleController,
                  decoration: const InputDecoration(
                    labelText: 'Title',
                    hintText: 'e.g. Quiz 1',
                  ),
                  validator: (String? value) =>
                      (value == null || value.trim().isEmpty)
                      ? 'Enter a title.'
                      : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const Key('markObtained'),
                        controller: _obtainedController,
                        decoration: const InputDecoration(
                          labelText: 'Obtained',
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [_decimalFormatter],
                        validator: _validateObtained,
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Text('out of'),
                    ),
                    Expanded(
                      child: TextFormField(
                        key: const Key('markTotal'),
                        controller: _totalController,
                        decoration: const InputDecoration(labelText: 'Total'),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [_decimalFormatter],
                        validator: _validateTotal,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _saving ? null : _pickDate,
                  icon: const Icon(Icons.event_outlined),
                  label: Text(
                    'Date: ${DateFormat('d MMM yyyy').format(_date)}',
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _saving ? null : _saveMark,
                  child: Text(_saving ? 'Saving…' : 'Save marks'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  final TextInputFormatter _decimalFormatter =
      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'));

  String? _validateTotal(String? value) {
    final double? total = double.tryParse(value ?? '');
    if (total == null || total <= 0) {
      return 'Enter a total above 0.';
    }
    return null;
  }

  String? _validateObtained(String? value) {
    final double? obtained = double.tryParse(value ?? '');
    if (obtained == null || obtained < 0) {
      return 'Enter your marks.';
    }
    final double? total = double.tryParse(_totalController.text);
    if (total != null && obtained > total) {
      return 'More than the total.';
    }
    return null;
  }

  Future<void> _pickDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null && mounted) {
      setState(() {
        _date = picked;
      });
    }
  }

  Future<void> _saveMark() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final Mark mark = Mark(
      id: widget.mark?.id,
      componentId: _componentId!,
      title: _titleController.text.trim(),
      obtained: double.parse(_obtainedController.text),
      total: double.parse(_totalController.text),
      date: DateFormat('yyyy-MM-dd').format(_date),
    );

    setState(() {
      _saving = true;
    });
    try {
      await Provider.of<MarksRepo>(context, listen: false).saveMark(mark);
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't save these marks. Try again.")),
      );
    }
  }
}
