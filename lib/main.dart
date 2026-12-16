// App entry point: opens the database, registers providers and shows the
// home shell with the bottom NavigationBar (SPEC §8).
// Later phases add here: timezone + notifications init (with the background
// handler) and the "setup done?" check that opens the setup wizard.

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';

import 'db/app_database.dart';
import 'repositories/attendance_repo.dart';
import 'repositories/course_repo.dart';
import 'repositories/bus_route_repo.dart';
import 'repositories/settings_repo.dart';
import 'repositories/timetable_editor_repo.dart';
import 'repositories/timetable_import_repo.dart';
import 'services/bus_schedule_service.dart';
import 'services/notification_service.dart';
import 'screens/home_shell.dart';
import 'utils/constants.dart';
import 'utils/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Open the database once at start, so the tables exist before any screen loads.
  // A failure here must not crash the app (SPEC §13 reliability).
  try {
    await AppDatabase.instance();
  } catch (error) {
    debugPrint('Could not open the database: $error');
  }

  final SettingsRepo settingsRepo = SettingsRepo();
  final CourseRepo courseRepo = CourseRepo();
  final BusRouteRepo busRouteRepo = BusRouteRepo();
  final TimetableEditorRepo timetableRepo = TimetableEditorRepo();
  final TimetableImportRepo timetableImportRepo = TimetableImportRepo();
  final AttendanceRepo attendanceRepo = AttendanceRepo();
  final BusScheduleService busScheduleService = BusScheduleService(
    busRouteRepo: busRouteRepo,
    timetableRepo: timetableRepo,
    attendanceRepo: attendanceRepo,
  );
  final NotificationService notificationService = NotificationService(
    busScheduleService: busScheduleService,
    settingsRepo: settingsRepo,
  );
  try {
    await notificationService.initialize();
  } on PlatformException catch (error) {
    debugPrint('Could not initialize notifications: $error');
  } on StateError catch (error) {
    debugPrint('Could not initialize notifications: $error');
  }

  runApp(
    UniYaarApp(
      settingsRepo: settingsRepo,
      courseRepo: courseRepo,
      busRouteRepo: busRouteRepo,
      timetableRepo: timetableRepo,
      timetableImportRepo: timetableImportRepo,
      attendanceRepo: attendanceRepo,
      busScheduleService: busScheduleService,
      notificationService: notificationService,
    ),
  );
  try {
    await notificationService.rescheduleAll();
  } on DatabaseException catch (error) {
    debugPrint('Could not refresh bus reminders: $error');
  } on PlatformException catch (error) {
    debugPrint('Could not refresh bus reminders: $error');
  } on StateError catch (error) {
    debugPrint('Could not refresh bus reminders: $error');
  }
}

class UniYaarApp extends StatelessWidget {
  final SettingsRepo settingsRepo;
  final CourseRepo courseRepo;
  final BusRouteRepo busRouteRepo;
  final TimetableEditorRepo timetableRepo;
  final TimetableImportRepo timetableImportRepo;
  final AttendanceRepo attendanceRepo;
  final BusScheduleService busScheduleService;
  final NotificationService notificationService;

  const UniYaarApp({
    super.key,
    required this.settingsRepo,
    required this.courseRepo,
    required this.busRouteRepo,
    required this.timetableRepo,
    required this.timetableImportRepo,
    required this.attendanceRepo,
    required this.busScheduleService,
    required this.notificationService,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        // Repositories are shared; ChangeNotifier providers are added per feature.
        Provider<SettingsRepo>.value(value: settingsRepo),
        Provider<CourseRepo>.value(value: courseRepo),
        Provider<BusRouteRepo>.value(value: busRouteRepo),
        Provider<TimetableEditorRepo>.value(value: timetableRepo),
        Provider<TimetableImportRepo>.value(value: timetableImportRepo),
        Provider<AttendanceRepo>.value(value: attendanceRepo),
        Provider<BusScheduleService>.value(value: busScheduleService),
        Provider<NotificationService>.value(value: notificationService),
      ],
      child: MaterialApp(
        title: appName,
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: const HomeShell(),
      ),
    );
  }
}
