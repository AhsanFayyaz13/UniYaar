// Tasks tab: upcoming and done tasks (US-13, SPEC §4 screen 9).
// Placeholder from Phase 0; the real screen is built in a later step (SPEC §17).

import 'package:material_ui/material_ui.dart';

import '../../widgets/empty_state.dart';

class TasksScreen extends StatelessWidget {
  const TasksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tasks')),
      body: const EmptyState(
        icon: Icons.checklist,
        title: 'Tasks',
        message: 'Your tasks and deadlines will show here.',
      ),
    );
  }
}
