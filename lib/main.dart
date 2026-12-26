// App entry point: registers shared repositories and routes first launch
// through setup before showing the home shell (SPEC §8).

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'providers/theme_provider.dart';
import 'repositories/attendance_repo.dart';
import 'repositories/bus_route_repo.dart';
import 'repositories/classroom_repo.dart';
import 'repositories/course_repo.dart';
import 'repositories/focus_repo.dart';
import 'repositories/library_repo.dart';
import 'repositories/marks_repo.dart';
import 'repositories/task_repo.dart';
import 'repositories/timetable_editor_repo.dart';
import 'repositories/timetable_import_repo.dart';
import 'repositories/timetable_repo.dart';
import 'repositories/settings_repo.dart';
import 'services/bus_schedule_service.dart';
import 'services/classroom_service.dart';
import 'services/classroom_sync_coordinator.dart';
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
        Provider<FocusRepo>(create: (_) => FocusRepo()),
        Provider<LibraryRepo>(create: (_) => LibraryRepo()),
        Provider<MarksRepo>(create: (_) => MarksRepo()),
        Provider<ClassroomRepo>(create: (_) => ClassroomRepo()),
        Provider<TaskRepo>(create: (_) => TaskRepo()),
        Provider<BusRouteRepo>(create: (_) => BusRouteRepo()),
        Provider<TimetableEditorRepo>(create: (_) => TimetableEditorRepo()),
        Provider<TimetableImportRepo>(create: (_) => TimetableImportRepo()),
        Provider<TimetableRepo>(
          create: (BuildContext context) =>
              TimetableRepo(settingsRepo: context.read<SettingsRepo>()),
        ),
        Provider<ClassroomService>(
          create: (_) => ClassroomService(
            serverClientId: const String.fromEnvironment(
              'GOOGLE_SERVER_CLIENT_ID',
            ),
          ),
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
            taskRepo: context.read<TaskRepo>(),
          ),
        ),
        Provider<ClassroomSyncCoordinator>(
          create: (BuildContext context) => ClassroomSyncCoordinator(
            classroomService: context.read<ClassroomService>(),
            classroomRepo: context.read<ClassroomRepo>(),
            courseRepo: context.read<CourseRepo>(),
            settingsRepo: context.read<SettingsRepo>(),
            taskRepo: context.read<TaskRepo>(),
            notificationService: context.read<NotificationService>(),
          ),
        ),
        // Settings → Appearance: System, Light or Dark.
        ChangeNotifierProvider<ThemeProvider>(
          create: (BuildContext context) =>
              ThemeProvider(settingsRepo: context.read<SettingsRepo>())..load(),
        ),
      ],
      // Rebuilds the app with the new theme when the choice changes.
      child: Consumer<ThemeProvider>(
        builder: (BuildContext context, ThemeProvider themes, Widget? child) {
          return MaterialApp(
            title: appName,
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(),
            darkTheme: buildDarkAppTheme(),
            themeMode: themes.mode,
            home: const AppStartupGate(),
          );
        },
      ),
    );
  }
}
