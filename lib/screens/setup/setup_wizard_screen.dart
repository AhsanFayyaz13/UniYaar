// First-run setup (US-1, SPEC §4): About you (photo, name, degree, current
// semester) first, then semester dates, attendance, university rules,
// timetable, Google Classroom and notifications.

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/profile.dart';
import '../../repositories/classroom_repo.dart';
import '../../repositories/course_repo.dart';
import '../../repositories/settings_repo.dart';
import '../../services/classroom_sync_coordinator.dart';
import '../../services/notification_service.dart';
import '../../services/profile_photo_service.dart';
import '../../utils/constants.dart';
import '../../utils/theme.dart';
import '../../widgets/app_logo.dart';
import '../../widgets/classroom_connection_card.dart';
import '../../widgets/student_profile_fields.dart';

class SetupFollowUp {
  final bool addManualCourses;
  final bool importTimetable;
  final bool importExams;

  const SetupFollowUp({
    required this.addManualCourses,
    required this.importTimetable,
    required this.importExams,
  });
}

class SetupWizardScreen extends StatefulWidget {
  final SettingsRepo settingsRepo;
  final NotificationService notificationService;
  final ValueChanged<SetupFollowUp> onComplete;
  final ProfilePhotoService photoService;

  const SetupWizardScreen({
    super.key,
    required this.settingsRepo,
    required this.notificationService,
    required this.onComplete,
    this.photoService = const ProfilePhotoService(),
  });

  @override
  State<SetupWizardScreen> createState() => _SetupWizardScreenState();
}

class _SetupWizardScreenState extends State<SetupWizardScreen> {
  // Steps: 0 About you, 1 Semester, 2 Attendance, 3 Rules, 4 Timetable,
  // 5 Classroom, 6 Notifications.
  static const int _lastStep = 6;

  final GlobalKey<FormState> _profileFormKey = GlobalKey<FormState>();
  final GlobalKey<FormState> _semesterFormKey = GlobalKey<FormState>();
  final TextEditingController _semesterNameController = TextEditingController();
  final TextEditingController _semesterStartController =
      TextEditingController();
  final TextEditingController _semesterEndController = TextEditingController();
  final StudentProfileControllers _profile = StudentProfileControllers();

  int _currentStep = 0;
  // The semester name UniYaar filled in, so it can be updated if the student
  // goes back and changes their semester, but not if they typed their own.
  String _suggestedSemesterName = '';
  double _attendanceRule = 0.75;
  bool _attendanceStrict = true;
  String _attendanceMode = attendanceModeAsk;
  String _rulesPreset = presetIiui;
  String _timetableChoice = 'skip';
  bool _importExams = false;
  Future<bool>? _permissionFuture;
  bool? _permissionGranted;
  Future<void>? _saveFuture;

  @override
  void dispose() {
    _semesterNameController.dispose();
    _semesterStartController.dispose();
    _semesterEndController.dispose();
    _profile.dispose();
    super.dispose();
  }

  Future<void> _pickDate(TextEditingController controller) async {
    final DateTime? currentValue = DateTime.tryParse(controller.text);
    final DateTime now = DateTime.now();
    final DateTime? selected = await showDatePicker(
      context: context,
      initialDate: currentValue ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (selected != null) {
      setState(() {
        controller.text = DateFormat('yyyy-MM-dd').format(selected);
      });
    }
  }

  void _continue() {
    if (_currentStep == 0 &&
        !(_profileFormKey.currentState?.validate() ?? false)) {
      return;
    }
    if (_currentStep == 1 &&
        !(_semesterFormKey.currentState?.validate() ?? false)) {
      return;
    }
    if (_currentStep == 0) {
      _suggestSemesterName();
    }
    if (_currentStep < _lastStep) {
      setState(() {
        _currentStep++;
      });
      return;
    }
    setState(() {
      _saveFuture = _saveSetup();
    });
  }

  /// Fills the semester name, e.g. "Fall 2026 · Semester 7", unless the
  /// student has typed their own.
  void _suggestSemesterName() {
    final String current = _semesterNameController.text.trim();
    if (current.isNotEmpty && current != _suggestedSemesterName) {
      return;
    }
    _suggestedSemesterName = suggestedSemesterName(
      DateTime.now(),
      _profile.semester.value,
    );
    _semesterNameController.text = _suggestedSemesterName;
  }

  Future<void> _saveSetup() async {
    final List<GradePresetRow>? scale = switch (_rulesPreset) {
      presetIiui => iiuiGradeScale,
      presetHec => hecGradeScale,
      _ => null,
    };
    final String? autoPresentSince = _attendanceMode == attendanceModeAuto
        ? DateFormat('yyyy-MM-dd').format(DateTime.now())
        : null;

    await widget.settingsRepo.saveInitialSetup(
      semesterName: _semesterNameController.text.trim(),
      semesterStart: _semesterStartController.text,
      semesterEnd: _semesterEndController.text,
      attendanceRule: _attendanceRule,
      attendanceMode: _attendanceMode,
      attendanceStrict: _attendanceStrict,
      rulesPreset: _rulesPreset,
      gradeScale: scale,
      autoPresentSince: autoPresentSince,
    );
    // The profile (no account; it stays on this phone).
    await widget.settingsRepo.saveSettings(_profile.toSettings());
    // Only the chosen photo is kept; others picked before are removed.
    await widget.photoService.deleteOtherPhotos(_profile.photoPath.value);
  }

  void _back() {
    if (_currentStep > 0) {
      setState(() {
        _currentStep--;
      });
    }
  }

  Future<bool> _requestNotifications() async {
    await widget.notificationService.initialize();
    final bool granted = await widget.notificationService
        .requestNotificationPermission();
    if (mounted) {
      setState(() {
        _permissionGranted = granted;
      });
    }
    return granted;
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> steps = [
      _buildProfileStep(),
      _buildSemesterStep(),
      _buildAttendanceStep(),
      _buildRulesStep(),
      _buildTimetableStep(),
      _buildClassroomStep(),
      _buildNotificationsStep(),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Set up UniYaar')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LinearProgressIndicator(value: (_currentStep + 1) / steps.length),
              const SizedBox(height: 12),
              Text(
                'Step ${_currentStep + 1} of ${steps.length}',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              Expanded(
                child: SingleChildScrollView(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 150),
                    child: KeyedSubtree(
                      key: ValueKey<int>(_currentStep),
                      child: steps[_currentStep],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _buildControls(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileStep() {
    return Form(
      key: _profileFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The UniYaar mascot welcomes the student on the first page.
          const Center(child: AppLogo.mascot(height: 120)),
          const SizedBox(height: 16),
          Text(
            'Welcome to UniYaar',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          const Text(
            "Let's start with you: your name, degree and which semester "
            "you're in.",
          ),
          const SizedBox(height: 20),
          StudentProfileFields(
            controllers: _profile,
            photoService: widget.photoService,
          ),
        ],
      ),
    );
  }

  Widget _buildSemesterStep() {
    return Form(
      key: _semesterFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Semester details',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          const Text(
            'Set the semester dates so UniYaar can show the correct week and schedule.',
          ),
          const SizedBox(height: 20),
          TextFormField(
            controller: _semesterNameController,
            decoration: const InputDecoration(labelText: 'Semester name'),
            textCapitalization: TextCapitalization.words,
            validator: (String? value) {
              if (value == null || value.trim().isEmpty) {
                return 'Enter a semester name.';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _semesterStartController,
            readOnly: true,
            decoration: const InputDecoration(
              labelText: 'Semester start',
              hintText: 'Choose a date',
              suffixIcon: Icon(Icons.calendar_today),
            ),
            onTap: () => _pickDate(_semesterStartController),
            validator: (String? value) {
              if (value == null || DateTime.tryParse(value) == null) {
                return 'Choose the semester start date.';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _semesterEndController,
            readOnly: true,
            decoration: const InputDecoration(
              labelText: 'Semester end',
              hintText: 'Choose a date',
              suffixIcon: Icon(Icons.calendar_today),
            ),
            onTap: () => _pickDate(_semesterEndController),
            validator: (String? value) {
              final DateTime? start = DateTime.tryParse(
                _semesterStartController.text,
              );
              final DateTime? end = value == null
                  ? null
                  : DateTime.tryParse(value);
              if (end == null) {
                return 'Choose the semester end date.';
              }
              if (start != null && !end.isAfter(start)) {
                return 'The end date must be after the start date.';
              }
              return null;
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAttendanceStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Attendance', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text(
          'Choose the attendance threshold and how you want to record classes.',
        ),
        const SizedBox(height: 20),
        Text('Attendance rule: ${(_attendanceRule * 100).round()}%'),
        Slider(
          value: _attendanceRule,
          min: minAttendanceRule,
          max: maxAttendanceRule,
          divisions: 45,
          label: '${(_attendanceRule * 100).round()}%',
          onChanged: (double value) => setState(() => _attendanceRule = value),
        ),
        const SizedBox(height: 12),
        _selectionCard(
          title: 'Ask me after each class',
          detail: 'Get a reminder after class to mark Present, Absent or Cancelled.',
          selected: _attendanceMode == attendanceModeAsk,
          onTap: () => setState(() => _attendanceMode = attendanceModeAsk),
        ),
        _selectionCard(
          title: 'Auto-present',
          detail:
              'Every class counts as attended unless you mark it otherwise.',
          selected: _attendanceMode == attendanceModeAuto,
          onTap: () => setState(() => _attendanceMode = attendanceModeAuto),
        ),
        const SizedBox(height: 8),
        const Text(
          "Ask me: after each class you'll get a notification with Present / Absent / Cancelled buttons. "
          'Auto-present: every class counts as attended unless you mark it otherwise. '
          'Only use this if you rarely miss classes.',
        ),
      ],
    );
  }

  Widget _buildRulesStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'University rules',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        const Text(
          'Choose a starting preset. You can edit the grading scale later.',
        ),
        const SizedBox(height: 16),
        _selectionCard(
          title: iiuiPresetName,
          detail: 'Grade table, pass marks 50%, attendance more than 75%, marks split 25/25/50.',
          selected: _rulesPreset == presetIiui,
          onTap: () {
            setState(() {
              _rulesPreset = presetIiui;
              _attendanceStrict = true;
              _attendanceRule = 0.75;
            });
          },
        ),
        _selectionCard(
          title: hecPresetName,
          detail: 'HEC Uniform Semester System grading and attendance preset.',
          selected: _rulesPreset == presetHec,
          onTap: () {
            setState(() {
              _rulesPreset = presetHec;
              _attendanceStrict = false;
              _attendanceRule = 0.75;
            });
          },
        ),
        _selectionCard(
          title: 'Custom',
          detail: 'Keep the current editable grading scale and attendance settings.',
          selected: _rulesPreset == presetCustom,
          onTap: () => setState(() => _rulesPreset = presetCustom),
        ),
      ],
    );
  }

  Widget _buildTimetableStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Timetable', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text(
          'Choose how you plan to add classes. You can change this later.',
        ),
        const SizedBox(height: 16),
        _selectionCard(
          title: 'Import from Excel/CSV',
          detail:
              'Choose your timetable file and review the classes to import.',
          selected: _timetableChoice == 'import',
          onTap: () => setState(() => _timetableChoice = 'import'),
        ),
        _selectionCard(
          title: 'Add manually',
          detail: 'Add courses and class times from the Courses tab.',
          selected: _timetableChoice == 'manual',
          onTap: () => setState(() => _timetableChoice = 'manual'),
        ),
        _selectionCard(
          title: 'Skip for now',
          detail: 'Continue setup without adding classes.',
          selected: _timetableChoice == 'skip',
          onTap: () => setState(() => _timetableChoice = 'skip'),
        ),
        const SizedBox(height: 12),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('I also plan to import an exam date sheet'),
          value: _importExams,
          onChanged: (bool? value) =>
              setState(() => _importExams = value ?? false),
        ),
      ],
    );
  }

  Widget _buildClassroomStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Google Classroom',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        ClassroomConnectionCard(
          syncCoordinator: context.read<ClassroomSyncCoordinator>(),
          classroomRepo: context.read<ClassroomRepo>(),
          courseRepo: context.read<CourseRepo>(),
          settingsRepo: widget.settingsRepo,
        ),
        OutlinedButton(onPressed: _continue, child: const Text('Skip')),
      ],
    );
  }

  Widget _buildNotificationsStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Notifications', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        const Text(
          'UniYaar reminds you before classes, buses and deadlines, and asks after each class whether you attended. '
          'Allow notifications so this works.',
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () {
            setState(() {
              _permissionFuture = _requestNotifications();
              _permissionGranted = null;
            });
          },
          child: const Text('Allow'),
        ),
        OutlinedButton(
          onPressed: () => setState(() {
            _permissionFuture = null;
            _permissionGranted = false;
          }),
          child: const Text('Not now'),
        ),
        if (_permissionFuture != null)
          FutureBuilder<bool>(
            future: _permissionFuture,
            builder: (BuildContext context, AsyncSnapshot<bool> snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError) {
                return Text(
                  'Could not request notification permission: ${snapshot.error}',
                );
              }
              return Text(
                snapshot.data == true ? 'Notifications are allowed.' : 'Notifications are off. You can enable them later in Android settings.',
              );
            },
          )
        else if (_permissionGranted == false)
          const Text(
            'Notifications are off. You can enable them later in Android settings.',
          ),
      ],
    );
  }

  Widget _selectionCard({
    required String title,
    required String detail,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final Color color = selected
        ? Theme.of(context).colorScheme.primary
        : Colors.transparent;
    return Card(
      shape: RoundedRectangleBorder(
        side: BorderSide(color: color, width: selected ? 2 : 1),
        borderRadius: BorderRadius.circular(appCornerRadius),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(appCornerRadius),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(detail),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildControls() {
    if (_currentStep == _lastStep && _saveFuture != null) {
      return FutureBuilder<void>(
        future: _saveFuture,
        builder: (BuildContext context, AsyncSnapshot<void> snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            debugPrint('Could not save setup: ${snapshot.error}');
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Could not save your setup. Nothing was lost. Please try '
                  'again.',
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () => setState(() => _saveFuture = _saveSetup()),
                  child: const Text('Retry'),
                ),
              ],
            );
          }
          return FilledButton(
            onPressed: () => widget.onComplete(
              SetupFollowUp(
                addManualCourses: _timetableChoice == 'manual',
                importTimetable: _timetableChoice == 'import',
                importExams: _importExams,
              ),
            ),
            child: const Text('Open UniYaar'),
          );
        },
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        if (_currentStep > 0)
          TextButton(onPressed: _back, child: const Text('Back'))
        else
          const SizedBox.shrink(),
        FilledButton(
          onPressed: _continue,
          child: Text(_currentStep == _lastStep ? 'Finish setup' : 'Continue'),
        ),
      ],
    );
  }
}
