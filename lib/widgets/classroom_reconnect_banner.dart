// "Reconnect Classroom" banner (SPEC §6.9 errors): shown on Today and Tasks
// when the Google sign-in has expired. Tapping it opens the Classroom screen.

import 'package:material_ui/material_ui.dart';

import '../screens/classroom/classroom_screen.dart';
import '../services/classroom_service.dart';

class ClassroomReconnectBanner extends StatelessWidget {
  /// Called after the student comes back from the Classroom screen,
  /// so the parent can reload.
  final VoidCallback onReturn;

  const ClassroomReconnectBanner({super.key, required this.onReturn});

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Card(
      color: colors.errorContainer,
      child: ListTile(
        leading: Icon(Icons.sync_problem, color: colors.error),
        title: const Text('Reconnect Classroom'),
        subtitle: Text(classroomProblemMessage(ClassroomProblem.signInExpired)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (BuildContext context) => const ClassroomScreen(),
            ),
          );
          onReturn();
        },
      ),
    );
  }
}
