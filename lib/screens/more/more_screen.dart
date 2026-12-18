// More tab (SPEC §4 navigation): an app header, then links grouped into
// "Your semester" (Timetable, Bus routes), "Connections" (Google Classroom)
// and "App" (Settings), and the Privacy note at the bottom.

import 'package:material_ui/material_ui.dart';

import '../../utils/constants.dart';
import '../../widgets/section_header.dart';
import '../bus/bus_screen.dart';
import '../classroom/classroom_screen.dart';
import '../settings/settings_screen.dart';
import '../timetable/timetable_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  void _open(BuildContext context, Widget screen) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (BuildContext context) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          _buildAppHeader(theme),
          const SectionHeader(title: 'Your semester'),
          Card(
            child: Column(
              children: [
                _buildLink(
                  icon: Icons.calendar_month_outlined,
                  title: 'Timetable',
                  subtitle: 'Weekly class times and days off.',
                  onTap: () => _open(context, const TimetableScreen()),
                ),
                const Divider(indent: 56),
                _buildLink(
                  icon: Icons.directions_bus_outlined,
                  title: 'Bus routes',
                  subtitle: 'Manage bus stops and departure times.',
                  onTap: () => _open(context, const BusScreen()),
                ),
              ],
            ),
          ),
          const SectionHeader(title: 'Connections'),
          Card(
            child: _buildLink(
              icon: Icons.class_outlined,
              title: 'Google Classroom',
              subtitle: 'Connect, sync and link your courses.',
              onTap: () => _open(context, const ClassroomScreen()),
            ),
          ),
          const SectionHeader(title: 'App'),
          Card(
            child: _buildLink(
              icon: Icons.settings_outlined,
              title: 'Settings',
              subtitle: 'Semester, attendance and reminder preferences.',
              onTap: () => _open(context, const SettingsScreen()),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            color: theme.colorScheme.surfaceContainerLow,
            child: const ListTile(
              leading: Icon(Icons.lock_outline),
              title: Text('Privacy'),
              subtitle: Text(
                'UniYaar has no account and no server. Everything stays on this '
                'phone. Google Classroom is read-only, and its data is only '
                'used for your tasks and reminders.',
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// App name and tagline at the top of More.
  Widget _buildAppHeader(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: theme.colorScheme.primaryContainer,
            child: Icon(
              Icons.school,
              color: theme.colorScheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(appName, style: theme.textTheme.titleLarge),
                Text(
                  appTagline,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLink({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
