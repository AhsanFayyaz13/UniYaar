// Component form sheet (US-15): adds, edits or deletes an assessment component,
// e.g. split Sessional 25 into Quizzes 10 + Assignments 15. Used by the Marks tab.

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/component.dart';
import '../../repositories/marks_repo.dart';
import '../../utils/format.dart';

class ComponentFormSheet extends StatefulWidget {
  final int courseId;
  final Component? component;

  /// Sort position for a new component (after the existing ones).
  final int nextSort;

  const ComponentFormSheet({
    super.key,
    required this.courseId,
    this.component,
    this.nextSort = 0,
  });

  @override
  State<ComponentFormSheet> createState() => _ComponentFormSheetState();
}

class _ComponentFormSheetState extends State<ComponentFormSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _weightController = TextEditingController();
  final TextEditingController _plannedController = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final Component? component = widget.component;
    if (component != null) {
      _nameController.text = component.name;
      _weightController.text = formatNumber(component.weight);
      if (component.plannedTotal != null) {
        _plannedController.text = formatNumber(component.plannedTotal!);
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _weightController.dispose();
    _plannedController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isNew = widget.component == null;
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
                  isNew ? 'Add component' : 'Edit component',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  textInputAction: TextInputAction.next,
                  key: const Key('componentName'),
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Name',
                    hintText: 'e.g. Quizzes',
                  ),
                  validator: (String? value) =>
                      (value == null || value.trim().isEmpty)
                      ? 'Enter a name.'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  textInputAction: TextInputAction.next,
                  key: const Key('componentWeight'),
                  controller: _weightController,
                  decoration: const InputDecoration(
                    labelText: 'Weight (% of the course)',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  validator: (String? value) {
                    final double? weight = double.tryParse(value ?? '');
                    if (weight == null || weight <= 0 || weight > 100) {
                      return 'Enter a weight from 1 to 100.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('componentPlanned'),
                  controller: _plannedController,
                  decoration: const InputDecoration(
                    labelText: 'Planned total (optional)',
                    hintText: 'e.g. Final out of 100',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  validator: (String? value) {
                    if (value == null || value.trim().isEmpty) {
                      return null;
                    }
                    final double? total = double.tryParse(value);
                    if (total == null || total <= 0) {
                      return 'Enter a total above 0, or leave it empty.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Saving…' : 'Save component'),
                ),
                if (!isNew)
                  TextButton(
                    onPressed: _saving ? null : _confirmDelete,
                    child: const Text('Delete component'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final String plannedText = _plannedController.text.trim();
    final Component component = Component(
      id: widget.component?.id,
      courseId: widget.courseId,
      name: _nameController.text.trim(),
      weight: double.parse(_weightController.text),
      plannedTotal: plannedText.isEmpty ? null : double.parse(plannedText),
      sort: widget.component?.sort ?? widget.nextSort,
    );
    await _run(
      () => Provider.of<MarksRepo>(
        context,
        listen: false,
      ).saveComponent(component),
    );
  }

  Future<void> _confirmDelete() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Delete component?'),
        content: const Text('Its marks will be deleted too.'),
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
    final int id = widget.component!.id!;
    await _run(
      () => Provider.of<MarksRepo>(context, listen: false).deleteComponent(id),
    );
  }

  /// Runs a save or delete, closes the sheet on success, shows a SnackBar on error.
  Future<void> _run(Future<Object?> Function() action) async {
    setState(() {
      _saving = true;
    });
    try {
      await action();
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
        const SnackBar(
          content: Text("Couldn't save the component. Try again."),
        ),
      );
    }
  }
}
