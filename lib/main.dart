// App entry point: opens the database, registers providers and shows the
// home shell with the bottom NavigationBar (SPEC §8).
// Later phases add here: timezone + notifications init (with the background
// handler) and the "setup done?" check that opens the setup wizard.

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'db/app_database.dart';
import 'repositories/course_repo.dart';
import 'repositories/bus_route_repo.dart';
import 'repositories/settings_repo.dart';
import 'repositories/timetable_editor_repo.dart';
import 'repositories/timetable_import_repo.dart';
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
