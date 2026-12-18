// Google Classroom accounts (US-10, SPEC §6.9 v2): connect one or more
// Google accounts (e.g. university and personal), choose each account's
// courses for this semester, sync, reconnect or disconnect an account.
// Used by the Google Classroom screen, Settings and setup.

import 'package:material_ui/material_ui.dart';

import '../logic/classroom_mapper.dart';
import '../models/classroom_link.dart';
import '../models/course.dart';
import '../repositories/classroom_repo.dart';
import '../repositories/course_repo.dart';
import '../repositories/settings_repo.dart';
import '../screens/classroom/classroom_class_screen.dart';
import '../screens/classroom/classroom_course_picker_screen.dart';
import '../services/classroom_service.dart';
import '../services/classroom_sync_coordinator.dart';
import '../utils/constants.dart';

class ClassroomConnectionCard extends StatefulWidget {
  final ClassroomSyncCoordinator syncCoordinator;
  final ClassroomRepo classroomRepo;
  final CourseRepo courseRepo;
  final SettingsRepo settingsRepo;

  const ClassroomConnectionCard({
    super.key,
    required this.syncCoordinator,
    required this.classroomRepo,
    required this.courseRepo,
    required this.settingsRepo,
  });

  @override
  State<ClassroomConnectionCard> createState() =>
      _ClassroomConnectionCardState();
}

class _ClassroomConnectionCardState extends State<ClassroomConnectionCard> {
  Map<String, String> _settings = const {};
  List<String> _accounts = [];
  Set<String> _expired = {};
  List<ClassroomLink> _links = [];
  Map<int, String> _courseNames = {};
  Object? _actionError;
  String? _actionNote;
  bool _actionInProgress = false;
  Object? _loadError;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final Map<String, String> settings = await widget.settingsRepo.getAll();
      final List<String> accounts = splitAccounts(
        settings[SettingsKeys.classroomAccounts],
      );
      final Set<String> expired = splitAccounts(
        settings[SettingsKeys.classroomExpiredAccounts],
      ).toSet();
      final List<ClassroomLink> links = await widget.classroomRepo.getLinks();
      final List<Course> courses = await widget.courseRepo.getCourses();
      if (!mounted) {
        return;
      }
      setState(() {
        _settings = settings;
        _accounts = accounts;
        _expired = expired;
        _links = links;
        _courseNames = {
          for (final Course course in courses)
            if (course.id != null) course.id!: course.displayName,
        };
        _loading = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      debugPrint('Could not load Classroom data: $error');
      setState(() {
        _loadError = error;
        _loading = false;
      });
    }
  }

  /// Connect, or Add another account: Google shows its account picker, then
  /// the student ticks this semester's courses.
  Future<void> _connect() async {
    final String email = await widget.syncCoordinator.connectAccount();
    await _load();
    await _chooseCourses(email);
  }

  Future<void> _chooseCourses(String email) async {
    final List<ClassroomCourseChoice> choices = await widget.syncCoordinator
        .getCourseChoices(email);
    final List<Course> courses = await widget.courseRepo.getCourses();
    if (!mounted) {
      return;
    }
    final Map<String, int?>? chosen = await Navigator.of(context)
        .push<Map<String, int?>>(
          MaterialPageRoute<Map<String, int?>>(
            builder: (BuildContext context) => ClassroomCoursePickerScreen(
              email: email,
              choices: choices,
              courses: courses,
            ),
          ),
        );
    if (chosen == null) {
      return;
    }
    // Saved first, so the choices stay even if the sync fails.
    final ClassroomSyncReport report = await widget.syncCoordinator
        .saveCourseChoices(email, chosen);
    _showReport(report);
    await _load();
  }

  Future<void> _syncNow() async {
    final ClassroomSyncReport report = await widget.syncCoordinator.syncNow();
    _showReport(report);
    await _load();
  }

  Future<void> _reconnect(String email) async {
    final ClassroomSyncReport report = await widget.syncCoordinator
        .reconnectAccount(email);
    _showReport(report);
    await _load();
  }

  Future<void> _disconnect(String email) async {
    final bool? keepTasks = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text('Disconnect $email?'),
        content: const Text('Keep imported tasks?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Keep tasks'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Delete tasks'),
          ),
        ],
      ),
    );
    if (keepTasks == null) {
      return;
    }
    await widget.syncCoordinator.disconnectAccount(email, keepTasks: keepTasks);
    await _load();
  }

  /// Notes accounts that failed while others synced (e.g. a blocked
  /// university account next to a working Gmail).
  void _showReport(ClassroomSyncReport report) {
    if (report.accountErrors.isEmpty) {
      _actionNote = null;
      return;
    }
    final List<String> lines = [];
    for (final MapEntry<String, Object> entry in report.accountErrors.entries) {
      final String message = classroomProblemMessage(
        classroomProblemFor(entry.value),
      );
      lines.add('${entry.key}: $message');
    }
    _actionNote = lines.join('\n');
  }

  Future<void> _startOperation(Future<void> Function() operation) async {
    setState(() {
      _actionInProgress = true;
      _actionError = null;
      _actionNote = null;
    });
    try {
      await operation();
    } catch (error) {
      debugPrint('Google Classroom action failed: $error');
      if (mounted) {
        setState(() {
          _actionError = error;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _actionInProgress = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool configured = widget.syncCoordinator.isConfigured;
    final bool connected = _accounts.isNotEmpty;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Google Classroom',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            // SPEC §12 "Before connecting Classroom", word for word.
            const Text(
              "UniYaar will read your Google Classroom classes, coursework, materials, announcements, and whether you've turned work in and your returned grades. It can't post, submit or change anything. This data stays on your phone and is only used for your tasks, reminders and course pages.",
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else if (_loadError != null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Classroom data could not be loaded: $_loadError'),
                  TextButton(onPressed: _load, child: const Text('Try again')),
                ],
              )
            else ...[
              if (connected)
                Text(_lastSyncLabel(_settings[SettingsKeys.classroomLastSync])),
              for (final String email in _accounts) _buildAccount(email),
              if (!configured)
                Text(
                  classroomProblemMessage(ClassroomProblem.notConfigured),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              const SizedBox(height: 8),
              if (connected)
                FilledButton.icon(
                  onPressed: _actionInProgress
                      ? null
                      : () => _startOperation(_syncNow),
                  icon: const Icon(Icons.sync),
                  label: const Text('Sync now'),
                ),
              if (connected)
                OutlinedButton.icon(
                  onPressed: _actionInProgress || !configured
                      ? null
                      : () => _startOperation(_connect),
                  icon: const Icon(Icons.person_add_alt),
                  label: const Text('Add another account'),
                )
              else
                FilledButton.icon(
                  onPressed: _actionInProgress || !configured
                      ? null
                      : () => _startOperation(_connect),
                  icon: const Icon(Icons.link),
                  label: const Text('Connect Google Classroom'),
                ),
              _buildActionStatus(),
            ],
          ],
        ),
      ),
    );
  }

  /// One Google account: its email, its chosen courses and its actions.
  Widget _buildAccount(String email) {
    final ThemeData theme = Theme.of(context);
    final List<ClassroomLink> chosen = _links
        .where(
          (ClassroomLink link) => !link.ignored && link.accountEmail == email,
        )
        .toList();
    final bool expired = _expired.contains(email);

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.account_circle_outlined),
              const SizedBox(width: 8),
              Expanded(child: Text(email, style: theme.textTheme.titleSmall)),
            ],
          ),
          if (expired) ...[
            const SizedBox(height: 4),
            Text(
              classroomProblemMessage(ClassroomProblem.signInExpired),
              style: TextStyle(color: theme.colorScheme.error),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonal(
                onPressed: _actionInProgress
                    ? null
                    : () => _startOperation(() => _reconnect(email)),
                child: const Text('Reconnect Classroom'),
              ),
            ),
          ],
          if (chosen.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: Text('No courses chosen yet.'),
            ),
          for (final ClassroomLink link in chosen)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const Icon(Icons.class_outlined),
              title: Text(link.classroomName),
              subtitle: Text(_linkLabel(link)),
              trailing: const Icon(Icons.chevron_right),
              // Coursework status, materials and announcements.
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (BuildContext context) =>
                      ClassroomClassScreen(link: link),
                ),
              ),
            ),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: _actionInProgress
                    ? null
                    : () => _startOperation(() => _chooseCourses(email)),
                child: const Text('Choose courses'),
              ),
              TextButton(
                onPressed: _actionInProgress
                    ? null
                    : () => _startOperation(() => _disconnect(email)),
                child: const Text('Disconnect'),
              ),
            ],
          ),
          const Divider(),
        ],
      ),
    );
  }

  String _linkLabel(ClassroomLink link) {
    final int? courseId = link.courseId;
    final String? courseName = courseId == null ? null : _courseNames[courseId];
    if (courseName == null) {
      return 'Classroom only · work goes to Tasks';
    }
    return 'Linked to $courseName';
  }

  Widget _buildActionStatus() {
    if (_actionInProgress) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final Object? error = _actionError;
    String? message = _actionNote;
    if (error != null) {
      message = error is ClassroomReminderUpdateException
          ? 'Classroom tasks were synced, but their reminders could not be updated.'
          : classroomProblemMessage(classroomProblemFor(error));
    }
    if (message == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        message,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    );
  }

  String _lastSyncLabel(String? value) {
    if (value == null) {
      return 'Not synced yet.';
    }
    final DateTime? lastSync = DateTime.tryParse(value);
    if (lastSync == null) {
      return 'Last sync time is unavailable.';
    }
    final int minutes = DateTime.now().difference(lastSync).inMinutes;
    if (minutes < 1) {
      return 'Last synced just now.';
    }
    if (minutes < 60) {
      return 'Last synced $minutes min ago.';
    }
    final int hours = minutes ~/ 60;
    if (hours < 24) {
      return 'Last synced $hours h ago.';
    }
    return 'Last synced ${hours ~/ 24} d ago.';
  }
}
