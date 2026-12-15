// More tab: links to Settings while the other features are being built.

import 'package:material_ui/material_ui.dart';

import '../settings/settings_screen.dart';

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
          const Divider(),
          const ListTile(
            leading: Icon(Icons.more_horiz),
            title: Text('More features'),
            subtitle: Text(
              'Timetable, Bus and Google Classroom will be available when those features are built.',
            ),
          ),
        ],
      ),
    );
  }
}
