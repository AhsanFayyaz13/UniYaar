// Student profile fields (photo, name, university, degree, current semester,
// batch and section, registration number). Used by the first setup step and
// the About you screen. There is no account: everything, including the photo,
// is stored only on this phone (`settings` table and the app's own folder).

import 'package:material_ui/material_ui.dart';

import '../services/profile_photo_service.dart';
import '../utils/constants.dart';
import 'profile_avatar.dart';

/// Holds the profile values and converts them to and from settings.
class StudentProfileControllers {
  final TextEditingController name = TextEditingController();
  final TextEditingController university = TextEditingController(
    text: defaultUniversity,
  );
  final TextEditingController degree = TextEditingController();
  final TextEditingController program = TextEditingController();
  final TextEditingController regNo = TextEditingController();

  /// The current semester, 1 to 10, or null when not chosen.
  final ValueNotifier<int?> semester = ValueNotifier<int?>(null);

  /// The saved photo's file path, or '' for no photo.
  final ValueNotifier<String> photoPath = ValueNotifier<String>('');

  /// Fills the fields from saved settings. The batch falls back to the one
  /// chosen in the timetable import, e.g. "BSCS F23 C".
  void fill(Map<String, String> settings) {
    name.text = settings[SettingsKeys.studentName] ?? '';
    university.text =
        settings[SettingsKeys.studentUniversity] ?? defaultUniversity;
    degree.text = settings[SettingsKeys.studentDegree] ?? '';
    final String program = settings[SettingsKeys.studentProgram] ?? '';
    this.program.text = program.isNotEmpty
        ? program
        : settings[SettingsKeys.myBatch] ?? '';
    regNo.text = settings[SettingsKeys.studentRegNo] ?? '';
    semester.value = int.tryParse(settings[SettingsKeys.studentSemester] ?? '');
    photoPath.value = settings[SettingsKeys.studentPhoto] ?? '';
  }

  /// Fires whenever any field changes (used to show or hide Save).
  Listenable get changes => Listenable.merge([
    name,
    university,
    degree,
    program,
    regNo,
    semester,
    photoPath,
  ]);

  /// The values to save, trimmed.
  Map<String, String> toSettings() {
    final int? semesterNumber = semester.value;
    return {
      SettingsKeys.studentName: name.text.trim(),
      SettingsKeys.studentUniversity: university.text.trim(),
      SettingsKeys.studentDegree: degree.text.trim(),
      SettingsKeys.studentSemester: semesterNumber == null
          ? ''
          : '$semesterNumber',
      SettingsKeys.studentProgram: program.text.trim(),
      SettingsKeys.studentRegNo: regNo.text.trim(),
      SettingsKeys.studentPhoto: photoPath.value,
    };
  }

  void dispose() {
    name.dispose();
    university.dispose();
    degree.dispose();
    program.dispose();
    regNo.dispose();
    semester.dispose();
    photoPath.dispose();
  }
}

/// The profile form fields. Put it inside a [Form]: the name is required.
class StudentProfileFields extends StatefulWidget {
  final StudentProfileControllers controllers;
  final ProfilePhotoService photoService;

  const StudentProfileFields({
    super.key,
    required this.controllers,
    this.photoService = const ProfilePhotoService(),
  });

  @override
  State<StudentProfileFields> createState() => _StudentProfileFieldsState();
}

class _StudentProfileFieldsState extends State<StudentProfileFields> {
  bool _pickingPhoto = false;

  Future<void> _pickPhoto() async {
    setState(() {
      _pickingPhoto = true;
    });
    try {
      final String? path = await widget.photoService.pickAndSavePhoto();
      if (path != null) {
        widget.controllers.photoPath.value = path;
      }
    } on FormatException catch (error) {
      _showMessage(error.message);
    } catch (error) {
      debugPrint('Could not add the photo: $error');
      _showMessage("Couldn't add that photo. Try another one.");
    }
    if (mounted) {
      setState(() {
        _pickingPhoto = false;
      });
    }
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final StudentProfileControllers controllers = widget.controllers;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildPhoto(controllers),
        const SizedBox(height: 16),
        TextFormField(
          key: const Key('profileName'),
          controller: controllers.name,
          decoration: const InputDecoration(
            labelText: 'Your name',
            hintText: 'e.g. Ahsan Fayyaz',
          ),
          textCapitalization: TextCapitalization.words,
          validator: (String? value) {
            if (value == null || value.trim().isEmpty) {
              return 'Enter your name.';
            }
            return null;
          },
        ),
        const SizedBox(height: 12),
        TextFormField(
          key: const Key('profileUniversity'),
          controller: controllers.university,
          decoration: const InputDecoration(labelText: 'University'),
        ),
        const SizedBox(height: 12),
        // A menu of common degrees; the student can also type their own.
        DropdownMenu<String>(
          key: const Key('profileDegree'),
          controller: controllers.degree,
          label: const Text('Degree'),
          hintText: 'e.g. BSCS',
          expandedInsets: EdgeInsets.zero,
          requestFocusOnTap: true,
          textInputAction: TextInputAction.next,
          dropdownMenuEntries: [
            for (final String degree in suggestedDegrees)
              DropdownMenuEntry<String>(value: degree, label: degree),
          ],
        ),
        const SizedBox(height: 16),
        Text('Current semester', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        ValueListenableBuilder<int?>(
          valueListenable: controllers.semester,
          builder: (BuildContext context, int? selected, Widget? child) {
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (int number = 1; number <= maxStudentSemester; number++)
                  ChoiceChip(
                    key: Key('profileSemester$number'),
                    label: Text('$number'),
                    selected: selected == number,
                    onSelected: (bool isSelected) {
                      controllers.semester.value = isSelected ? number : null;
                    },
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        TextFormField(
          key: const Key('profileProgram'),
          controller: controllers.program,
          decoration: const InputDecoration(
            labelText: 'Batch and section',
            hintText: 'e.g. BSCS F23 C',
          ),
          textCapitalization: TextCapitalization.characters,
        ),
        const SizedBox(height: 12),
        TextFormField(
          key: const Key('profileRegNo'),
          controller: controllers.regNo,
          decoration: const InputDecoration(
            labelText: 'Registration number (optional)',
            hintText: 'e.g. 5007-FOC/BSCS/F23',
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'UniYaar has no account: your photo and details stay on this phone '
          'and are only used to greet you.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  /// The round photo with Add / Change and Remove buttons under it.
  Widget _buildPhoto(StudentProfileControllers controllers) {
    return ListenableBuilder(
      listenable: Listenable.merge([controllers.photoPath, controllers.name]),
      builder: (BuildContext context, Widget? child) {
        final bool hasPhoto = controllers.photoPath.value.isNotEmpty;
        return Column(
          children: [
            ProfileAvatar(
              photoPath: controllers.photoPath.value,
              name: controllers.name.text,
              radius: 48,
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: _pickingPhoto ? null : _pickPhoto,
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(hasPhoto ? 'Change photo' : 'Add photo'),
                ),
                if (hasPhoto)
                  TextButton(
                    onPressed: () => controllers.photoPath.value = '',
                    child: const Text('Remove'),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}
