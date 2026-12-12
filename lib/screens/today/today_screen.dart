// Today tab: the day at a glance (US-6, SPEC §4 screen 2).
// Placeholder from Phase 0; the real screen is built in a later step (SPEC §17).

import 'package:material_ui/material_ui.dart';

import '../../widgets/empty_state.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Today')),
      body: const EmptyState(
        icon: Icons.today_outlined,
        title: 'Today',
        message: 'Your classes, tasks and bus for today will show here.',
      ),
    );
  }
}
