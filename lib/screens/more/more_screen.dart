// More tab (SPEC §4 navigation): links to Timetable, Bus, Google Classroom,
// Settings and Privacy.

import 'package:material_ui/material_ui.dart';

import '../bus/bus_screen.dart';
import '../classroom/classroom_screen.dart';
import '../settings/settings_screen.dart';
import '../timetable/timetable_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: const Text('Settings'),
            subtitle: const Text(
              'Semester, attendance and reminder preferences.',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (BuildContext context) => const SettingsScreen(),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.calendar_month_outlined),
            title: const Text('Timetable'),
            subtitle: const Text('Weekly class times and days off.'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (BuildContext context) => const TimetableScreen(),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.directions_bus_outlined),
            title: const Text('Bus routes'),
            subtitle: const Text('Manage bus stops and departure times.'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (BuildContext context) => const BusScreen(),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.class_outlined),
            title: const Text('Google Classroom'),
            subtitle: const Text('Connect, sync and link your courses.'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (BuildContext context) => const ClassroomScreen(),
                ),
              );
            },
          ),
          const Divider(),
          const ListTile(
            leading: Icon(Icons.lock_outline),
            title: Text('Privacy'),
            subtitle: Text(
              'UniYaar has no account and no server. Everything stays on this '
              'phone. Google Classroom is read-only, and its data is only '
              'used for your tasks and reminders.',
            ),
          ),
        ],
      ),
    );
  }
}
