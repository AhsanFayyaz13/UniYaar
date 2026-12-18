// Optional student profile fields (name, university, program/batch,
// registration number). Used by the setup wizard and the About you screen.
// There is no account: these are stored only in the phone's `settings` table.

import 'package:material_ui/material_ui.dart';

import '../utils/constants.dart';

/// Holds the four text fields and converts them to and from settings.
class StudentProfileControllers {
  final TextEditingController name = TextEditingController();
  final TextEditingController university = TextEditingController(
    text: defaultUniversity,
  );
  final TextEditingController program = TextEditingController();
  final TextEditingController regNo = TextEditingController();

  /// Fills the fields from saved settings. The program falls back to the batch
  /// chosen in the timetable import, e.g. "BSCS F23 C".
  void fill(Map<String, String> settings) {
    name.text = settings[SettingsKeys.studentName] ?? '';
    university.text =
        settings[SettingsKeys.studentUniversity] ?? defaultUniversity;
    final String program = settings[SettingsKeys.studentProgram] ?? '';
    this.program.text = program.isNotEmpty
        ? program
        : settings[SettingsKeys.myBatch] ?? '';
    regNo.text = settings[SettingsKeys.studentRegNo] ?? '';
  }

  /// The values to save, trimmed.
  Map<String, String> toSettings() {
    return {
      SettingsKeys.studentName: name.text.trim(),
      SettingsKeys.studentUniversity: university.text.trim(),
      SettingsKeys.studentProgram: program.text.trim(),
      SettingsKeys.studentRegNo: regNo.text.trim(),
    };
  }

  void dispose() {
    name.dispose();
    university.dispose();
    program.dispose();
    regNo.dispose();
  }
}

class StudentProfileFields extends StatelessWidget {
  final StudentProfileControllers controllers;

  const StudentProfileFields({super.key, required this.controllers});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          key: const Key('profileName'),
          controller: controllers.name,
          decoration: const InputDecoration(labelText: 'Your name'),
          textCapitalization: TextCapitalization.words,
        ),
        const SizedBox(height: 12),
        TextFormField(
          key: const Key('profileUniversity'),
          controller: controllers.university,
          decoration: const InputDecoration(labelText: 'University'),
        ),
        const SizedBox(height: 12),
        TextFormField(
          key: const Key('profileProgram'),
          controller: controllers.program,
          decoration: const InputDecoration(
            labelText: 'Program and batch',
            hintText: 'e.g. BSCS F23 C',
          ),
          textCapitalization: TextCapitalization.characters,
        ),
        const SizedBox(height: 12),
        TextFormField(
          key: const Key('profileRegNo'),
          controller: controllers.regNo,
          decoration: const InputDecoration(
            labelText: 'Registration number',
            hintText: 'e.g. 4279-FOC/BSCS/F23',
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Optional. UniYaar has no account: this stays on your phone and is '
          'only used to greet you.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
