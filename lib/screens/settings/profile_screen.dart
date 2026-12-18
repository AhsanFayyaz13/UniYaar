// About you screen (Settings): edit the optional student profile.
// Stored only in the phone's `settings` table; there is no login or account.

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../repositories/settings_repo.dart';
import '../../widgets/student_profile_fields.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final StudentProfileControllers _controllers = StudentProfileControllers();
  SettingsRepo? _settingsRepo;
  bool _loading = true;
  bool _saving = false;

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
    } catch (error) {
      debugPrint('Could not load the profile: $error');
    }
    if (mounted) {
      setState(() {
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
    });
    try {
      await _settingsRepo!.saveSettings(_controllers.toSettings());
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
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                StudentProfileFields(controllers: _controllers),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Saving…' : 'Save'),
                ),
              ],
            ),
    );
  }
}
