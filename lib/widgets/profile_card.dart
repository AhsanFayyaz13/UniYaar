// Profile card (top of More and Settings): the student's photo, name and
// "BSCS · Semester 7 · BSCS F23 C". Tapping it opens About you.

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../logic/profile.dart';
import '../repositories/settings_repo.dart';
import '../screens/settings/profile_screen.dart';
import '../utils/constants.dart';
import 'profile_avatar.dart';

class ProfileCard extends StatefulWidget {
  const ProfileCard({super.key});

  @override
  State<ProfileCard> createState() => _ProfileCardState();
}

class _ProfileCardState extends State<ProfileCard> {
  Map<String, String> _settings = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final Map<String, String> settings = await context
          .read<SettingsRepo>()
          .getAll();
      if (mounted) {
        setState(() {
          _settings = settings;
        });
      }
    } catch (error) {
      // The card then shows "Set up your profile", which still works.
      debugPrint('Could not load the profile card: $error');
    }
  }

  Future<void> _openProfile() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => const ProfileScreen(),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final String name = (_settings[SettingsKeys.studentName] ?? '').trim();
    String batch = _settings[SettingsKeys.studentProgram] ?? '';
    if (batch.trim().isEmpty) {
      batch = _settings[SettingsKeys.myBatch] ?? '';
    }
    final String summary = profileSummary(
      degree: _settings[SettingsKeys.studentDegree] ?? '',
      semester: _settings[SettingsKeys.studentSemester] ?? '',
      batch: batch,
    );

    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: ProfileAvatar(
          photoPath: _settings[SettingsKeys.studentPhoto] ?? '',
          name: name,
          radius: 28,
        ),
        title: Text(name.isEmpty ? 'Set up your profile' : name),
        subtitle: Text(
          summary.isEmpty ? 'Add your photo, degree and semester.' : summary,
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: _openProfile,
      ),
    );
  }
}
