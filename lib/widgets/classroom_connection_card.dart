// Connects Classroom, links classes and syncs assignments to local tasks
// (US-10, SPEC §6.9). Used by the Google Classroom screen, Settings and setup.

import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import '../models/classroom_link.dart';
import '../models/course.dart';
import '../repositories/classroom_repo.dart';
import '../repositories/course_repo.dart';
import '../repositories/settings_repo.dart';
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
  Map<String, String>? _settings;
  List<ClassroomLink> _links = [];
  List<Course> _courses = [];
  Object? _actionError;
  bool _actionInProgress = false;
  Object? _loadError;
  bool _loadingSettings = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    setState(() {
      _loadingSettings = true;
      _loadError = null;
    });
    try {
      final Map<String, String> settings = await widget.settingsRepo.getAll();
      final List<ClassroomLink> links = await widget.classroomRepo.getLinks();
      final List<Course> courses = await widget.courseRepo.getCourses();
      if (!mounted) {
        return;
      }
      setState(() {
        _settings = settings;
        _links = links;
        _courses = courses;
        _loadingSettings = false;
      });
    } on DatabaseException catch (error) {
      if (!mounted) {
        return;
      }
      debugPrint('Could not load Classroom data: $error');
      setState(() {
        _loadError = error;
        _loadingSettings = false;
      });
    }
  }

  Future<void> _connect() async {
    await widget.syncCoordinator.connect();
    await _loadSettings();
  }

  Future<void> _syncNow() async {
    await widget.syncCoordinator.syncNow();
    await _loadSettings();
  }

  Future<void> _disconnect() async {
    final bool? keepTasks = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Disconnect Google Classroom?'),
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
    await widget.syncCoordinator.disconnect(keepTasks: keepTasks);
    await _loadSettings();
  }

  Future<void> _linkCourse(ClassroomLink link, int? courseId) async {
    if (courseId == null) {
      return;
    }
    await widget.classroomRepo.linkCourse(link.classroomCourseId, courseId);
    await _loadSettings();
  }

  Future<void> _setIgnored(ClassroomLink link, bool ignored) async {
    await widget.classroomRepo.setIgnored(link.classroomCourseId, ignored);
    await _loadSettings();
  }

  Future<void> _createCourse(ClassroomLink link) async {
    final _CourseDraft? draft = await _showCreateCourseDialog(link);
    if (draft == null) {
      return;
    }
    final String name = draft.name.trim();
    final double? creditHours = double.tryParse(draft.creditHours.trim());
    if (name.isEmpty ||
        creditHours == null ||
        !creditHours.isFinite ||
        creditHours <= 0) {
      _showMessage('Enter a course name and credit hours greater than zero.');
      return;
    }

    final int courseId = await widget.courseRepo.saveCourse(
      Course(
        name: name,
        section: link.classroomSection,
        creditHours: creditHours,
        color: coursePalette.first,
      ),
    );
    await widget.classroomRepo.linkCourse(link.classroomCourseId, courseId);
    await _loadSettings();
  }

  Future<_CourseDraft?> _showCreateCourseDialog(ClassroomLink link) async {
    final TextEditingController nameController = TextEditingController(
      text: link.classroomName,
    );
    final TextEditingController creditHoursController = TextEditingController();
    try {
      return await showDialog<_CourseDraft>(
        context: context,
        builder: (BuildContext context) => AlertDialog(
          title: const Text('Create local course'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Course name'),
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: creditHoursController,
                decoration: const InputDecoration(labelText: 'Credit hours'),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(
                _CourseDraft(
                  name: nameController.text,
                  creditHours: creditHoursController.text,
                ),
              ),
              child: const Text('Create and link'),
            ),
          ],
        ),
      );
    } finally {
      nameController.dispose();
      creditHoursController.dispose();
    }
  }

  Future<void> _startOperation(Future<void> Function() operation) async {
    setState(() {
      _actionInProgress = true;
      _actionError = null;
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
    final bool connected = _settings?[SettingsKeys.classroomConnected] == '1';
    final bool needsReconnect =
        connected && _settings?[SettingsKeys.classroomNeedsReconnect] == '1';
    final bool configured = widget.syncCoordinator.isConfigured;
    final String email = _settings?[SettingsKeys.classroomEmail] ?? '';
    String buttonLabel = 'Connect Google Classroom';
    if (needsReconnect) {
      buttonLabel = 'Reconnect Classroom';
    } else if (connected) {
      buttonLabel = 'Sync now';
    }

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
              "UniYaar will read your Google Classroom classes, coursework due dates and whether you've turned work in. It can't post, submit or change anything. This data stays on your phone and is only used for your tasks and reminders.",
            ),
            const SizedBox(height: 12),
            if (_loadingSettings)
              const Center(child: CircularProgressIndicator())
            else if (_loadError != null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Classroom data could not be loaded: $_loadError'),
                  TextButton(
                    onPressed: _loadSettings,
                    child: const Text('Try again'),
                  ),
                ],
              )
            else ...[
              if (connected)
                Text(
                  email.isEmpty
                      ? 'Connected to Google Classroom.'
                      : 'Connected as $email',
                ),
              if (connected)
                Text(
                  _lastSyncLabel(_settings![SettingsKeys.classroomLastSync]),
                ),
              if (connected && _links.isNotEmpty) ...[
                const SizedBox(height: 8),
                for (final ClassroomLink link in _links) _buildLinkCard(link),
              ],
              if (connected && _links.isEmpty)
                const Text('No active Classroom courses were found.'),
              if (needsReconnect)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    classroomProblemMessage(ClassroomProblem.signInExpired),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (!configured)
                Text(
                  classroomProblemMessage(ClassroomProblem.notConfigured),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _actionInProgress || !configured
                    ? null
                    : () => _startOperation(connected ? _syncNow : _connect),
                icon: Icon(connected ? Icons.sync : Icons.link),
                label: Text(buttonLabel),
              ),
              if (connected)
                OutlinedButton(
                  onPressed: _actionInProgress
                      ? null
                      : () => _startOperation(_disconnect),
                  child: const Text('Disconnect'),
                ),
              _buildActionStatus(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLinkCard(ClassroomLink link) {
    final String section = link.classroomSection == null
        ? ''
        : ' · ${link.classroomSection}';
    if (link.ignored) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text('${link.classroomName}$section'),
        subtitle: const Text('Ignored'),
        trailing: TextButton(
          onPressed: _actionInProgress
              ? null
              : () => _startOperation(() => _setIgnored(link, false)),
          child: const Text('Undo'),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${link.classroomName}$section',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              isExpanded: true,
              initialValue: link.courseId,
              decoration: const InputDecoration(
                labelText: 'Link to UniYaar course',
              ),
              items: [
                for (final Course course in _courses)
                  if (course.id != null)
                    DropdownMenuItem<int>(
                      value: course.id,
                      child: Text(course.displayName),
                    ),
              ],
              onChanged: _actionInProgress
                  ? null
                  : (int? courseId) =>
                        _startOperation(() => _linkCourse(link, courseId)),
            ),
            const SizedBox(height: 12),
            if (link.courseId == null)
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: _actionInProgress
                        ? null
                        : () => _startOperation(() => _createCourse(link)),
                    child: const Text('Create new course'),
                  ),
                  TextButton(
                    onPressed: _actionInProgress
                        ? null
                        : () => _startOperation(() => _setIgnored(link, true)),
                    child: const Text('Ignore'),
                  ),
                ],
              )
            else
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _actionInProgress
                      ? null
                      : () => _startOperation(() => _setIgnored(link, true)),
                  child: const Text('Ignore'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionStatus() {
    if (_actionInProgress) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final Object? error = _actionError;
    if (error == null) {
      return const SizedBox.shrink();
    }
    final String message = error is ClassroomReminderUpdateException
        ? 'Classroom tasks were synced, but their reminders could not be updated.'
        : classroomProblemMessage(classroomProblemFor(error));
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

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _CourseDraft {
  final String name;
  final String creditHours;

  const _CourseDraft({required this.name, required this.creditHours});
}
