// More tab (SPEC §4 navigation): an app header, the student's profile card,
// then links grouped into "Your semester" (Timetable, Bus routes),
// "Connections" (Google Classroom) and "App" (Settings), and the Privacy
// note at the bottom.

import 'package:material_ui/material_ui.dart';

import '../../utils/constants.dart';
import '../../widgets/app_logo.dart';
import '../../widgets/profile_card.dart';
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
      appBar: AppBar(
        title: const Text('More'),
        actions: [
          IconButton(
            tooltip: 'Open settings',
            onPressed: () => _open(context, const SettingsScreen()),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          _buildAppHeader(theme),
          const SizedBox(height: 8),
          const ProfileCard(),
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

  /// The UniYaar logo and tagline at the top of More.
  Widget _buildAppHeader(ThemeData theme) {
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The logo already shows the name "UniYaar".
          const AppLogo.wordmark(height: 40),
          const SizedBox(height: 8),
          Text(
            appTagline,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onPrimaryContainer,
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
      leading: CircleAvatar(radius: 20, child: Icon(icon, size: 22)),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
