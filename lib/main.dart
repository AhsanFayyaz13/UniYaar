// App entry point: registers shared repositories and routes first launch
// through setup before showing the home shell (SPEC §8).

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'repositories/attendance_repo.dart';
import 'repositories/timetable_repo.dart';
import 'repositories/settings_repo.dart';
import 'services/notification_service.dart';
import 'screens/setup/app_startup_gate.dart';
import 'utils/constants.dart';
import 'utils/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const UniYaarApp());
}

class UniYaarApp extends StatelessWidget {
  const UniYaarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        // Repositories are shared; ChangeNotifier providers are added per feature.
        Provider<SettingsRepo>(create: (_) => SettingsRepo()),
        Provider<TimetableRepo>(
          create: (BuildContext context) =>
              TimetableRepo(settingsRepo: context.read<SettingsRepo>()),
        ),
        Provider<AttendanceRepo>(
          create: (BuildContext context) =>
              AttendanceRepo(settingsRepo: context.read<SettingsRepo>()),
        ),
        Provider<NotificationService>(
          create: (BuildContext context) => NotificationService(
            settingsRepo: context.read<SettingsRepo>(),
            timetableRepo: context.read<TimetableRepo>(),
            attendanceRepo: context.read<AttendanceRepo>(),
          ),
        ),
      ],
      child: MaterialApp(
        title: appName,
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: const AppStartupGate(),
      ),
    );
  }
}
