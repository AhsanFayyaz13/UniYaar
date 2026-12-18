// Opens local storage and routes first launch to setup before the home shell.

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../db/app_database.dart';
import '../../repositories/settings_repo.dart';
import '../../services/notification_service.dart';
import '../../utils/constants.dart';
import '../courses/courses_screen.dart';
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

  void _completeSetup(SetupFollowUp followUp) {
    setState(() {
      _setupStatus = Future<bool>.value(true);
    });
    unawaited(_openSelectedSetupFlows(followUp));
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
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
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
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('UniYaar could not open its local database.'),
                    const SizedBox(height: 8),
                    Text('Details: ${snapshot.error}'),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _retry,
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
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
