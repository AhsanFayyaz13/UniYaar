// Settings tab screen for semester, attendance, reminders, privacy and data.

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../db/app_database.dart';
import '../../logic/schedule.dart';
import '../../providers/theme_provider.dart';
import '../../repositories/settings_repo.dart';
import '../../repositories/classroom_repo.dart';
import '../../repositories/course_repo.dart';
import '../../services/classroom_sync_coordinator.dart';
import '../../services/notification_service.dart';
import '../../utils/constants.dart';
import '../../widgets/classroom_connection_card.dart';
import '../bus/bus_screen.dart';
import '../setup/app_startup_gate.dart';
import 'grading_scale_screen.dart';
import '../../widgets/profile_card.dart';
import '../../widgets/error_state.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const _sections = {
    'Appearance': Icons.palette_outlined,
    'Semester': Icons.calendar_today_outlined,
    'Attendance': Icons.fact_check_outlined,
    'Class reminders': Icons.notifications_outlined,
    'More settings': Icons.tune,
    'Privacy': Icons.lock_outline,
    'Erase all data': Icons.delete_outline,
  };
  final _anchors = {for (final name in _sections.keys) name: GlobalKey()};

  void _jump(String name) {
    FocusManager.instance.primaryFocus?.unfocus();
    final target = _anchors[name]?.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  final GlobalKey<FormState> _semesterFormKey = GlobalKey<FormState>();
  final TextEditingController _semesterNameController = TextEditingController();
  Future<Map<String, String>>? _settingsFuture;
  SettingsRepo? _settingsRepo;
  NotificationService? _notificationService;
  DateTime? _semesterStart;
  DateTime? _semesterEnd;
  double _attendanceRule = 0.75;
  bool _attendanceStrict = true;
  String _attendanceMode = attendanceModeAsk;
  String _savedAttendanceMode = attendanceModeAsk;
  int _reminderMinutes = 10;
  bool _preciseReminders = false;
  String _notificationSound = soundDefault;
  bool _saving = false;

  // The values as last saved. A section's Save button only appears when
  // what's on screen differs from these.
  Map<String, String> _savedSemester = {};
  Map<String, String> _savedAttendance = {};
  Map<String, String> _savedReminders = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_settingsFuture == null) {
      _settingsRepo = Provider.of<SettingsRepo>(context, listen: false);
      _notificationService = Provider.of<NotificationService>(
        context,
        listen: false,
      );
      _settingsFuture = _loadSettings();
      // Typing a new semester name shows the Save button.
      _semesterNameController.addListener(_onSemesterNameChanged);
    }
  }

  void _onSemesterNameChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _semesterNameController.dispose();
    super.dispose();
  }

  Future<Map<String, String>> _loadSettings() async {
    final Map<String, String> values = await _settingsRepo!.getAll();
    _semesterNameController.text = values[SettingsKeys.semesterName] ?? '';
    _semesterStart = _parseSettingDate(values[SettingsKeys.semesterStart]);
    _semesterEnd = _parseSettingDate(values[SettingsKeys.semesterEnd]);

    final double? attendanceRule = double.tryParse(
      values[SettingsKeys.attendanceRule] ?? '',
    );
    if (attendanceRule == null ||
        attendanceRule < minAttendanceRule ||
        attendanceRule > maxAttendanceRule) {
      throw StateError('The attendance rule is missing or invalid.');
    }
    _attendanceRule = attendanceRule;

    final String? strictValue = values[SettingsKeys.attendanceStrict];
    if (strictValue != '0' && strictValue != '1') {
      throw StateError(
        'The attendance strictness setting is missing or invalid.',
      );
    }
    _attendanceStrict = strictValue == '1';

    final String? attendanceMode = values[SettingsKeys.attendanceMode];
    if (attendanceMode != attendanceModeAsk &&
        attendanceMode != attendanceModeAuto) {
      throw StateError('The attendance mode setting is missing or invalid.');
    }
    _attendanceMode = attendanceMode!;
    _savedAttendanceMode = attendanceMode;

    final int? reminderMinutes = int.tryParse(
      values[SettingsKeys.reminderMinutes] ?? '',
    );
    if (reminderMinutes == null ||
        reminderMinutes < minReminderMinutes ||
        reminderMinutes > maxReminderMinutes) {
      throw StateError('The reminder setting is missing or invalid.');
    }
    _reminderMinutes = reminderMinutes;

    final String? preciseValue = values[SettingsKeys.preciseReminders];
    if (preciseValue != '0' && preciseValue != '1') {
      throw StateError('The precise reminders setting is missing or invalid.');
    }
    _preciseReminders = preciseValue == '1';

    final String? sound = values[SettingsKeys.notificationSound];
    _notificationSound = notificationSounds.containsKey(sound)
        ? sound!
        : soundDefault;

    _savedSemester = _semesterValues();
    _savedAttendance = _attendanceValues();
    _savedReminders = _reminderValues();
    return values;
  }

  /// What the Semester section shows now, as text.
  Map<String, String> _semesterValues() {
    final DateTime? start = _semesterStart;
    final DateTime? end = _semesterEnd;
    return {
      'name': _semesterNameController.text.trim(),
      'start': start == null ? '' : calendarDateKey(start),
      'end': end == null ? '' : calendarDateKey(end),
    };
  }

  /// What the Attendance section shows now, as text.
  Map<String, String> _attendanceValues() {
    return {
      'rule': (_attendanceRule * 100).round().toString(),
      'strict': _attendanceStrict ? '1' : '0',
      'mode': _attendanceMode,
    };
  }

  /// What the reminders section shows now, as text.
  Map<String, String> _reminderValues() {
    return {
      'minutes': _reminderMinutes.toString(),
      'precise': _preciseReminders ? '1' : '0',
      'sound': _notificationSound,
    };
  }

  /// True when any value differs from the saved one.
  /// Example: saved {minutes: 10}, now {minutes: 15} → true.
  bool _hasChanges(Map<String, String> now, Map<String, String> saved) {
    for (final String key in now.keys) {
      if (now[key] != saved[key]) {
        return true;
      }
    }
    return false;
  }

  DateTime? _parseSettingDate(String? value) {
    if (value == null) {
      return null;
    }
    return DateTime.tryParse(value);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Jump to section',
            icon: const Icon(Icons.format_list_bulleted),
            onSelected: _jump,
            itemBuilder: (_) => [
              for (final name in _sections.keys)
                PopupMenuItem(
                  value: name,
                  key: ValueKey('Jump to $name'),
                  child: Text(name),
                ),
            ],
          ),
        ],
      ),
      body: FutureBuilder<Map<String, String>>(
        future: _settingsFuture,
        builder:
            (
              BuildContext context,
              AsyncSnapshot<Map<String, String>> snapshot,
            ) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return _buildLoadError(snapshot.error!);
              }
              if (snapshot.data == null) {
                return _buildLoadError(
                  StateError('Settings could not be loaded.'),
                );
              }
              return _buildSettings();
            },
      ),
    );
  }

  Widget _buildLoadError(Object error) {
    debugPrint('Settings could not be loaded: $error');
    return ErrorState(
      title: 'Settings could not be loaded.',
      onRetry: () {
        setState(() {
          _settingsFuture = _loadSettings();
        });
      },
    );
  }

  Widget _buildSettings() {
    // Keep the seven section anchors mounted, including those off screen.
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Photo, name and semester; tap to edit About you.
          const ProfileCard(),
          const SizedBox(height: 12),
          _buildAppearance(),
          _section('Semester', [
            Form(
              key: _semesterFormKey,
              child: TextFormField(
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
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _saving
                  ? null
                  : () => _pickSemesterDate(isStart: true),
              icon: const Icon(Icons.calendar_today),
              label: Text(
                _dateLabel('Starts', _semesterStart, 'Choose start date'),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _saving
                  ? null
                  : () => _pickSemesterDate(isStart: false),
              icon: const Icon(Icons.event),
              label: Text(_dateLabel('Ends', _semesterEnd, 'Choose end date')),
            ),
            const SizedBox(height: 12),
            _saveButton(
              label: 'Save semester',
              onPressed: _saveSemester,
              visible: _hasChanges(_semesterValues(), _savedSemester),
            ),
          ]),
          _section('Attendance', [
            Text('Attendance rule: ${(_attendanceRule * 100).round()}%'),
            Slider(
              value: _attendanceRule,
              min: minAttendanceRule,
              max: maxAttendanceRule,
              divisions: 45,
              label: '${(_attendanceRule * 100).round()}%',
              onChanged: _saving
                  ? null
                  : (double value) {
                      setState(() {
                        _attendanceRule = value;
                      });
                    },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Strict attendance rule'),
              value: _attendanceStrict,
              onChanged: _saving
                  ? null
                  : (bool value) {
                      setState(() {
                        _attendanceStrict = value;
                      });
                    },
            ),
            const Text(
              'IIUI needs more than 75% attendance to sit the final exam, so exactly 75% is shown as short. Switch this off if your university accepts 75%.',
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment<String>(
                  value: attendanceModeAsk,
                  label: Text('Ask me'),
                ),
                ButtonSegment<String>(
                  value: attendanceModeAuto,
                  label: Text('Auto-present'),
                ),
              ],
              selected: {_attendanceMode},
              onSelectionChanged: _saving
                  ? null
                  : (Set<String> selection) {
                      setState(() {
                        _attendanceMode = selection.single;
                      });
                    },
            ),
            const SizedBox(height: 8),
            const Text(
              "Ask me: after each class you'll get a notification with Present / Absent / Cancelled buttons. Auto-present: every class counts as attended unless you mark it otherwise. Only use this if you rarely miss classes.",
            ),
            _saveButton(
              label: 'Save attendance settings',
              onPressed: _saveAttendanceSettings,
              visible: _hasChanges(_attendanceValues(), _savedAttendance),
            ),
          ]),
          _section('Class reminders', [
            Text(
              _reminderMinutes == 0
                  ? 'Class reminders are off'
                  : 'Remind me $_reminderMinutes minutes before class',
            ),
            Slider(
              value: _reminderMinutes.toDouble(),
              min: minReminderMinutes.toDouble(),
              max: maxReminderMinutes.toDouble(),
              divisions: maxReminderMinutes - minReminderMinutes,
              label: '$_reminderMinutes min',
              onChanged: _saving
                  ? null
                  : (double value) {
                      setState(() {
                        _reminderMinutes = value.round();
                      });
                    },
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final int minutes in reminderQuickChips)
                  ChoiceChip(
                    label: Text('$minutes min'),
                    selected: _reminderMinutes == minutes,
                    onSelected: _saving
                        ? null
                        : (bool selected) {
                            if (selected) {
                              setState(() {
                                _reminderMinutes = minutes;
                              });
                            }
                          },
                  ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Precise reminders'),
              value: _preciseReminders,
              onChanged: _saving ? null : _setPreciseReminders,
            ),
            const Text(
              "Android may deliver reminders a few minutes late to save battery. Turn this on to allow exact timing. You'll be asked to allow 'Alarms & reminders'.",
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              isExpanded: true,
              isDense: false,
              itemHeight: null,
              initialValue: _notificationSound,
              decoration: const InputDecoration(
                labelText: 'Notification sound',
                helperMaxLines: 6,
                helperText: 'Used for all UniYaar reminders.',
              ),
              items: [
                for (final MapEntry<String, String> option
                    in notificationSounds.entries)
                  DropdownMenuItem<String>(
                    value: option.key,
                    child: Text(option.value),
                  ),
              ],
              onChanged: _saving
                  ? null
                  : (String? value) {
                      if (value != null) {
                        setState(() {
                          _notificationSound = value;
                        });
                      }
                    },
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _saving ? null : _playTestSound,
                icon: const Icon(Icons.volume_up_outlined),
                label: const Text('Test sound'),
              ),
            ),
            _saveButton(
              label: 'Save reminder settings',
              onPressed: _saveReminderSettings,
              visible: _hasChanges(_reminderValues(), _savedReminders),
            ),
          ]),
          _section('More settings', [
            ClassroomConnectionCard(
              syncCoordinator: context.read<ClassroomSyncCoordinator>(),
              classroomRepo: context.read<ClassroomRepo>(),
              courseRepo: context.read<CourseRepo>(),
              settingsRepo: _settingsRepo!,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.directions_bus_outlined),
              title: const Text('Bus routes'),
              subtitle: const Text('Your stop, departures and bus reminders.'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (BuildContext context) => const BusScreen(),
                  ),
                );
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.grade_outlined),
              title: const Text('Grading scale'),
              subtitle: const Text('Letters, minimum % and grade points.'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (BuildContext context) =>
                        const GradingScaleScreen(),
                  ),
                );
              },
            ),
          ]),
          _section('Privacy', const [
            Text(
              'UniYaar stores your data on this phone. Google Classroom is read-only; its data stays on this phone and is only used for your tasks and reminders.',
            ),
          ]),
          _section('Erase all data', [
            const Text(
              'Delete your local UniYaar data and return to setup. This cannot be undone.',
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              onPressed: _saving ? null : _confirmEraseAllData,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Erase all data'),
            ),
          ]),
        ],
      ),
    );
  }

  /// System / Light / Dark. The app switches as soon as one is tapped.
  Widget _buildAppearance() {
    final ThemeProvider themes = context.watch<ThemeProvider>();
    return _section('Appearance', [
      SegmentedButton<ThemeMode>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment<ThemeMode>(
            value: ThemeMode.system,
            icon: Icon(Icons.brightness_auto_outlined),
            label: Text('System'),
          ),
          ButtonSegment<ThemeMode>(
            value: ThemeMode.light,
            icon: Icon(Icons.light_mode_outlined),
            label: Text('Light'),
          ),
          ButtonSegment<ThemeMode>(
            value: ThemeMode.dark,
            icon: Icon(Icons.dark_mode_outlined),
            label: Text('Dark'),
          ),
        ],
        selected: {themes.mode},
        onSelectionChanged: (Set<ThemeMode> selection) =>
            _changeThemeMode(themes, selection.first),
      ),
      const SizedBox(height: 8),
      const Text('System follows your phone\'s dark mode setting.'),
    ]);
  }

  Future<void> _changeThemeMode(ThemeProvider themes, ThemeMode mode) async {
    try {
      await themes.setMode(mode);
    } catch (error) {
      // The app still switches; only remembering it failed.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Couldn't save the appearance. Try again."),
          ),
        );
      }
    }
  }

  Widget _section(String title, List<Widget> children) {
    final colors = Theme.of(context).colorScheme;
    final accent = title == 'Erase all data' ? colors.error : colors.primary;
    return Card(
      key: _anchors[title],
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(_sections[title], color: accent, size: 21),
                const SizedBox(width: 10),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(color: accent),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Divider(),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }

  /// The section's Save button, shown only when [visible] (something in
  /// that section was changed and not saved yet).
  Widget _saveButton({
    required String label,
    required Future<void> Function() onPressed,
    required bool visible,
  }) {
    if (!visible) {
      return const SizedBox.shrink();
    }
    return Align(
      alignment: Alignment.centerRight,
      child: FilledButton(
        onPressed: _saving ? null : onPressed,
        child: Text(_saving ? 'Saving…' : label),
      ),
    );
  }

  Future<void> _pickSemesterDate({required bool isStart}) async {
    final DateTime current = isStart
        ? _semesterStart ?? DateTime.now()
        : _semesterEnd ?? DateTime.now();
    final DateTime? selected = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (selected == null || !mounted) {
      return;
    }
    setState(() {
      if (isStart) {
        _semesterStart = selected;
      } else {
        _semesterEnd = selected;
      }
    });
  }

  /// For example "Starts Mon, 14 Sep 2026".
  String _dateLabel(String prefix, DateTime? date, String emptyLabel) {
    if (date == null) {
      return emptyLabel;
    }
    return '$prefix ${DateFormat('EEE, d MMM yyyy').format(date)}';
  }

  Future<void> _saveSemester() async {
    if (!(_semesterFormKey.currentState?.validate() ?? false)) {
      return;
    }
    final DateTime? start = _semesterStart;
    final DateTime? end = _semesterEnd;
    if (start == null || end == null) {
      _showMessage('Choose both semester dates.');
      return;
    }
    if (!end.isAfter(start)) {
      _showMessage('The end date must be after the start date.');
      return;
    }
    final bool saved = await _saveValues({
      SettingsKeys.semesterName: _semesterNameController.text.trim(),
      SettingsKeys.semesterStart: calendarDateKey(start),
      SettingsKeys.semesterEnd: calendarDateKey(end),
    }, successMessage: 'Semester settings saved.');
    if (saved && mounted) {
      setState(() {
        _savedSemester = _semesterValues();
      });
    }
  }

  Future<void> _saveAttendanceSettings() async {
    final Map<String, String> values = {
      SettingsKeys.attendanceRule: _attendanceRule.toString(),
      SettingsKeys.attendanceStrict: _attendanceStrict ? '1' : '0',
      SettingsKeys.attendanceMode: _attendanceMode,
    };
    if (_savedAttendanceMode != attendanceModeAuto &&
        _attendanceMode == attendanceModeAuto) {
      values[SettingsKeys.autoPresentSince] = calendarDateKey(DateTime.now());
    }
    final bool saved = await _saveValues(
      values,
      successMessage: 'Attendance settings saved.',
    );
    if (saved && mounted) {
      setState(() {
        _savedAttendanceMode = _attendanceMode;
        _savedAttendance = _attendanceValues();
      });
    }
  }

  Future<void> _saveReminderSettings() async {
    final bool saved = await _saveValues({
      SettingsKeys.reminderMinutes: _reminderMinutes.toString(),
      SettingsKeys.preciseReminders: _preciseReminders ? '1' : '0',
      SettingsKeys.notificationSound: _notificationSound,
    }, successMessage: 'Reminder settings saved.');
    if (saved && mounted) {
      setState(() {
        _savedReminders = _reminderValues();
      });
    }
  }

  /// Plays the chosen sound now with a test notification (not saved yet).
  Future<void> _playTestSound() async {
    try {
      await _notificationService!.showTestNotification(_notificationSound);
    } catch (error) {
      debugPrint('Test notification failed: $error');
      _showMessage(
        "Couldn't play the test sound. Check that notifications are allowed.",
      );
    }
  }

  Future<bool> _saveValues(
    Map<String, String> values, {
    required String successMessage,
  }) async {
    setState(() {
      _saving = true;
    });
    bool saved = false;
    bool remindersUpdated = false;
    try {
      await _settingsRepo!.saveSettings(values);
      saved = true;
      remindersUpdated = await _refreshNotifications();
    } on DatabaseException catch (error) {
      debugPrint('Settings save failed: $error');
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
    if (!mounted) {
      return saved;
    }
    if (!saved) {
      _showMessage("Couldn't save settings. Try again.");
      return false;
    }
    _showMessage(
      remindersUpdated
          ? successMessage
          : 'Settings saved, but reminders could not be refreshed.',
    );
    return true;
  }

  Future<bool> _refreshNotifications() async {
    try {
      await _notificationService!.rescheduleAll();
      return true;
    } on DatabaseException catch (error) {
      debugPrint('Reminder refresh failed: $error');
      return false;
    } on PlatformException catch (error) {
      debugPrint('Reminder refresh failed: $error');
      return false;
    } on StateError catch (error) {
      debugPrint('Reminder refresh failed: $error');
      return false;
    }
  }

  Future<void> _setPreciseReminders(bool enabled) async {
    if (!enabled) {
      setState(() {
        _preciseReminders = false;
      });
      return;
    }
    try {
      await _notificationService!.initialize();
      final bool granted = await _notificationService!
          .requestPreciseReminderPermission();
      if (!mounted) {
        return;
      }
      setState(() {
        _preciseReminders = granted;
      });
      if (!granted) {
        _showMessage('Precise reminders were not enabled.');
      }
    } on PlatformException catch (error) {
      debugPrint('Precise reminder permission request failed: $error');
      _showMessage('Could not request precise reminder permission.');
    } on StateError catch (error) {
      debugPrint('Precise reminder permission request failed: $error');
      _showMessage('Could not request precise reminder permission.');
    }
  }

  Future<void> _confirmEraseAllData() async {
    final TextEditingController confirmationController =
        TextEditingController();
    final bool confirmed =
        await showDialog<bool>(
          context: context,
          builder: (BuildContext dialogContext) {
            return StatefulBuilder(
              builder: (BuildContext context, StateSetter setDialogState) {
                return AlertDialog(
                  scrollable: true,
                  title: const Text('Erase all data?'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        "This deletes all courses, attendance, marks, tasks and bus routes from this phone, and disconnects Google Classroom. It can't be undone. Type ERASE to confirm.",
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: confirmationController,
                        decoration: const InputDecoration(
                          labelText: 'Type ERASE',
                        ),
                        onChanged: (_) => setDialogState(() {}),
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed: confirmationController.text == 'ERASE'
                          ? () => Navigator.of(dialogContext).pop(true)
                          : null,
                      child: const Text('Erase all data'),
                    ),
                  ],
                );
              },
            );
          },
        ) ??
        false;
    confirmationController.dispose();
    if (confirmed) {
      await _eraseAllData();
    }
  }

  Future<void> _eraseAllData() async {
    setState(() {
      _saving = true;
    });
    bool erased = false;
    try {
      await _notificationService!.cancelAll();
      await AppDatabase.eraseAllData();
      erased = true;
    } on DatabaseException catch (error) {
      debugPrint('Erasing local data failed: $error');
      _showMessage("Couldn't erase data. Try again.");
    } on PlatformException catch (error) {
      debugPrint('Erasing local data failed: $error');
      _showMessage("Couldn't erase data. Try again.");
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
    if (erased && mounted) {
      Navigator.of(context).pushAndRemoveUntil<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => const AppStartupGate(),
        ),
        (Route<void> route) => false,
      );
    }
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
