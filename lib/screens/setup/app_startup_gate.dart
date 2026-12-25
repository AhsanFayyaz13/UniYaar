// Opens local storage and routes first launch to setup before the home shell.

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../db/app_database.dart';
import '../../repositories/settings_repo.dart';
import '../../services/notification_service.dart';
import '../../utils/constants.dart';
import '../courses/courses_screen.dart';
import '../../widgets/error_state.dart';
import '../home_shell.dart';
import '../timetable/timetable_import_screen.dart';
import 'setup_wizard_screen.dart';

class AppStartupGate extends StatefulWidget {
  const AppStartupGate({super.key});

  @override
  State<AppStartupGate> createState() => _AppStartupGateState();
}

class _AppStartupGateState extends State<AppStartupGate> {
  Future<bool>? _setupStatus;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _setupStatus ??= _loadSetupStatus(
      Provider.of<SettingsRepo>(context, listen: false),
    );
  }

  Future<bool> _loadSetupStatus(SettingsRepo settingsRepo) async {
    await AppDatabase.instance();
    return settingsRepo.getBool(SettingsKeys.setupDone);
  }

  void _retry() {
    final SettingsRepo settingsRepo = Provider.of<SettingsRepo>(
      context,
      listen: false,
    );
    setState(() {
      _setupStatus = _loadSetupStatus(settingsRepo);
    });
  }

  bool _opening = false;

  Future<void> _completeSetup(SetupFollowUp followUp) async {
    if (_opening) return;
    _opening = true;
    // Today reads the schedule when it first mounts.
    await _openSelectedSetupFlows(followUp);
    if (!mounted) return;
    setState(() {
      _setupStatus = Future<bool>.value(true);
    });
  }

  Future<void> _openSelectedSetupFlows(SetupFollowUp followUp) async {
    if (followUp.addManualCourses) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => const CoursesScreen(),
        ),
      );
    }
    if (!mounted) {
      return;
    }
    if (followUp.importTimetable) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => const TimetableImportScreen(
            initialMode: TimetableImportMode.timetable,
          ),
        ),
      );
    }
    if (!mounted) {
      return;
    }
    if (followUp.importExams) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => const TimetableImportScreen(
            initialMode: TimetableImportMode.exams,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final Future<bool>? setupStatus = _setupStatus;
    if (setupStatus == null) {
      return const _StartupProgress();
    }

    final SettingsRepo settingsRepo = Provider.of<SettingsRepo>(
      context,
      listen: false,
    );
    final NotificationService notificationService =
        Provider.of<NotificationService>(context, listen: false);
    return FutureBuilder<bool>(
      future: setupStatus,
      builder: (BuildContext context, AsyncSnapshot<bool> snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _StartupProgress();
        }
        if (snapshot.hasError) {
          // Technical details go to the debug log, not the screen.
          debugPrint('Could not open the local database: ${snapshot.error}');
          return Scaffold(
            body: ErrorState(
              title: 'UniYaar could not open its local database.',
              onRetry: _retry,
            ),
          );
        }
        if (snapshot.data == true) {
          return const HomeShell();
        }
        return SetupWizardScreen(
          settingsRepo: settingsRepo,
          notificationService: notificationService,
          onComplete: _completeSetup,
        );
      },
    );
  }
}

class _StartupProgress extends StatelessWidget {
  const _StartupProgress();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.school_rounded,
              size: 56,
              color: theme.colorScheme.primary,
            ),
            Text('UniYaar', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 20),
            const SizedBox(width: 120, child: LinearProgressIndicator()),
          ],
        ),
      ),
    );
  }
}
