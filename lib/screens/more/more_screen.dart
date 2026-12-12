// More tab: links to Timetable, Bus, Classroom, Settings, Privacy (SPEC §4 navigation).
// Placeholder from Phase 0; the real screen is built in a later step (SPEC §17).

import 'package:material_ui/material_ui.dart';

import '../../widgets/empty_state.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: const EmptyState(
        icon: Icons.more_horiz,
        title: 'More',
        message: 'Timetable, Bus, Google Classroom, Settings and Privacy will show here.',
      ),
    );
  }
}
