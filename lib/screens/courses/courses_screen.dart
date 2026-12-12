// Courses tab: list of courses (US-3, SPEC §4 screen 3).
// Placeholder from Phase 0; the real screen is built in a later step (SPEC §17).

import 'package:material_ui/material_ui.dart';

import '../../widgets/empty_state.dart';

class CoursesScreen extends StatelessWidget {
  const CoursesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Courses')),
      body: const EmptyState(
        icon: Icons.school_outlined,
        title: 'Courses',
        message: 'Your courses will show here.',
      ),
    );
  }
}
