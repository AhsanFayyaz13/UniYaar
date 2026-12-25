// About you screen (Settings, More): edit the student profile and photo.
// Stored only on the phone (`settings` table and the app's own folder);
// there is no login or account.

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../repositories/settings_repo.dart';
import '../../services/profile_photo_service.dart';
import '../../widgets/student_profile_fields.dart';

class ProfileScreen extends StatefulWidget {
  final ProfilePhotoService photoService;

  const ProfileScreen({
    super.key,
    this.photoService = const ProfilePhotoService(),
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final StudentProfileControllers _controllers = StudentProfileControllers();
  SettingsRepo? _settingsRepo;
  bool _loading = true;
  bool _saving = false;

  /// The profile as saved; Save only appears when the fields differ from it.
  Map<String, String> _savedValues = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_settingsRepo == null) {
      _settingsRepo = Provider.of<SettingsRepo>(context, listen: false);
      _load();
    }
  }

  @override
  void dispose() {
    _controllers.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      _controllers.fill(await _settingsRepo!.getAll());
      _savedValues = _controllers.toSettings();
    } catch (error) {
      debugPrint('Could not load the profile: $error');
    }
    if (mounted) {
      setState(() {
        _loading = false;
      });
    }
  }

  /// True when any field differs from the saved profile.
  bool _hasChanges() {
    final Map<String, String> now = _controllers.toSettings();
    for (final String key in now.keys) {
      if (now[key] != (_savedValues[key] ?? '')) {
        return true;
      }
    }
    return false;
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    setState(() {
      _saving = true;
    });
    try {
      await _settingsRepo!.saveSettings(_controllers.toSettings());
      // The new photo is saved, so older copies can go.
      await widget.photoService.deleteOtherPhotos(_controllers.photoPath.value);
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      debugPrint('Could not save the profile: $error');
      if (mounted) {
        setState(() {
          _saving = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't save. Try again.")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('About you')),
      bottomNavigationBar: _loading
          ? null
          : SafeArea(
              child: // Rebuilds when a field changes, to show Save only then.
              ListenableBuilder(
                listenable: _controllers.changes,
                builder: (BuildContext context, Widget? child) {
                  if (!_hasChanges()) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Text(_saving ? 'Saving…' : 'Save'),
                    ),
                  );
                },
              ),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  StudentProfileFields(
                    controllers: _controllers,
                    photoService: widget.photoService,
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
    );
  }
}
