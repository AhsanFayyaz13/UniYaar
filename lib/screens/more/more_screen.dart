// More tab: links to the weekly timetable and future features.

import 'package:material_ui/material_ui.dart';

import '../bus/bus_screen.dart';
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
          const Divider(),
          const ListTile(
            leading: Icon(Icons.more_horiz),
            title: Text('More features'),
            subtitle: Text('Google Classroom, Settings and Privacy are next.'),
          ),
        ],
      ),
    );
  }
}
