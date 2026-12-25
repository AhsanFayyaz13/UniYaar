// Previous semester sheet (US-15, SPEC §6.3): adds, edits or deletes a finished
// semester (GPA + credits) or one line from the transcript (CGPA so far +
// credits so far). Both are stored in `prev_semesters`. Used by Grades.

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/prev_semester.dart';
import '../../repositories/marks_repo.dart';
import '../../utils/format.dart';

class PrevSemesterSheet extends StatefulWidget {
  final PrevSemester? semester;

  const PrevSemesterSheet({super.key, this.semester});

  @override
  State<PrevSemesterSheet> createState() => _PrevSemesterSheetState();
}

class _PrevSemesterSheetState extends State<PrevSemesterSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _gpaController = TextEditingController();
  final TextEditingController _creditsController = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final PrevSemester? semester = widget.semester;
    if (semester != null) {
      _nameController.text = semester.name;
      _gpaController.text = formatNumber(semester.gpa);
      _creditsController.text = formatNumber(semester.creditHours);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _gpaController.dispose();
    _creditsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isNew = widget.semester == null;
    final TextInputFormatter decimals = FilteringTextInputFormatter.allow(
      RegExp(r'[0-9.]'),
    );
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
                  isNew ? 'Add previous semester' : 'Edit previous semester',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                const Text(
                  'Enter one semester (its GPA and credits), or one line from '
                  'your transcript (CGPA so far and credits so far).',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  textInputAction: TextInputAction.next,
                  key: const Key('prevName'),
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Name',
                    hintText: 'e.g. Spring 2026 or Transcript so far',
                  ),
                  validator: (String? value) =>
                      (value == null || value.trim().isEmpty)
                      ? 'Enter a name.'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  textInputAction: TextInputAction.next,
                  key: const Key('prevGpa'),
                  controller: _gpaController,
                  decoration: const InputDecoration(labelText: 'GPA or CGPA'),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [decimals],
                  validator: (String? value) {
                    final double? gpa = double.tryParse(value ?? '');
                    if (gpa == null || gpa < 0 || gpa > 4) {
                      return 'Enter a GPA from 0 to 4.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('prevCredits'),
                  controller: _creditsController,
                  decoration: const InputDecoration(labelText: 'Credit hours'),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [decimals],
                  validator: (String? value) {
                    final double? credits = double.tryParse(value ?? '');
                    if (credits == null || credits <= 0) {
                      return 'Enter credit hours above 0.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Saving…' : 'Save'),
                ),
                if (!isNew)
                  TextButton(
                    onPressed: _saving ? null : _delete,
                    child: const Text('Delete'),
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
    final PrevSemester semester = PrevSemester(
      id: widget.semester?.id,
      name: _nameController.text.trim(),
      gpa: double.parse(_gpaController.text),
      creditHours: double.parse(_creditsController.text),
    );
    await _run(
      () => Provider.of<MarksRepo>(
        context,
        listen: false,
      ).savePrevSemester(semester),
    );
  }

  Future<void> _delete() async {
    final int id = widget.semester!.id!;
    await _run(
      () =>
          Provider.of<MarksRepo>(context, listen: false).deletePrevSemester(id),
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
        const SnackBar(content: Text("Couldn't save. Try again.")),
      );
    }
  }
}
