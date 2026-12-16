// App entry point: registers shared repositories and routes first launch
// through setup before showing the home shell (SPEC §8).

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'repositories/attendance_repo.dart';
import 'repositories/bus_route_repo.dart';
import 'repositories/course_repo.dart';
import 'repositories/timetable_editor_repo.dart';
import 'repositories/timetable_import_repo.dart';
import 'repositories/timetable_repo.dart';
import 'repositories/settings_repo.dart';
import 'services/bus_schedule_service.dart';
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
        Provider<CourseRepo>(create: (_) => CourseRepo()),
        Provider<BusRouteRepo>(create: (_) => BusRouteRepo()),
        Provider<TimetableEditorRepo>(create: (_) => TimetableEditorRepo()),
        Provider<TimetableImportRepo>(create: (_) => TimetableImportRepo()),
        Provider<TimetableRepo>(
          create: (BuildContext context) =>
              TimetableRepo(settingsRepo: context.read<SettingsRepo>()),
        ),
        Provider<AttendanceRepo>(
          create: (BuildContext context) =>
              AttendanceRepo(settingsRepo: context.read<SettingsRepo>()),
        ),
        Provider<BusScheduleService>(
          create: (BuildContext context) => BusScheduleService(
            busRouteRepo: context.read<BusRouteRepo>(),
            timetableRepo: context.read<TimetableEditorRepo>(),
            attendanceRepo: context.read<AttendanceRepo>(),
          ),
        ),
        Provider<NotificationService>(
          create: (BuildContext context) => NotificationService(
            settingsRepo: context.read<SettingsRepo>(),
            timetableRepo: context.read<TimetableRepo>(),
            attendanceRepo: context.read<AttendanceRepo>(),
            busScheduleService: context.read<BusScheduleService>(),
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
