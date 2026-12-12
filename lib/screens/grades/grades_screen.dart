// Grades tab: GPA and CGPA (US-15, SPEC §4 screen 12).
// Placeholder from Phase 0; the real screen is built in a later step (SPEC §17).

import 'package:material_ui/material_ui.dart';

import '../../widgets/empty_state.dart';

class GradesScreen extends StatelessWidget {
  const GradesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Grades')),
      body: const EmptyState(
        icon: Icons.grade_outlined,
        title: 'Grades',
        message: 'Your marks, GPA and CGPA will show here.',
      ),
    );
  }
}
