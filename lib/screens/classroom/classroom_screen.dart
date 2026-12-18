// Google Classroom screen (SPEC §4 screen 11, US-10): connect, status, sync,
// link courses and disconnect. Opened from More and from the Reconnect banner.

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../repositories/classroom_repo.dart';
import '../../repositories/course_repo.dart';
import '../../repositories/settings_repo.dart';
import '../../services/classroom_sync_coordinator.dart';
import '../../widgets/classroom_connection_card.dart';

class ClassroomScreen extends StatelessWidget {
  const ClassroomScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Google Classroom')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ClassroomConnectionCard(
            syncCoordinator: context.read<ClassroomSyncCoordinator>(),
            classroomRepo: context.read<ClassroomRepo>(),
            courseRepo: context.read<CourseRepo>(),
            settingsRepo: context.read<SettingsRepo>(),
          ),
        ],
      ),
    );
  }
}
