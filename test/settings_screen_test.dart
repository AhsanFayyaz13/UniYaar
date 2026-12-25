// Tests settings persistence, Auto-present date handling and erase confirmation.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:uniyaar/logic/schedule.dart';
import 'package:uniyaar/models/classroom_link.dart';
import 'package:uniyaar/models/course.dart';
import 'package:uniyaar/repositories/attendance_repo.dart';
import 'package:uniyaar/repositories/bus_route_repo.dart';
import 'package:uniyaar/repositories/classroom_repo.dart';
import 'package:uniyaar/repositories/course_repo.dart';
import 'package:uniyaar/repositories/settings_repo.dart';
import 'package:uniyaar/repositories/task_repo.dart';
import 'package:uniyaar/repositories/timetable_editor_repo.dart';
import 'package:uniyaar/repositories/timetable_repo.dart';
import 'package:uniyaar/screens/more/more_screen.dart';
import 'package:uniyaar/screens/settings/settings_screen.dart';
import 'package:uniyaar/providers/theme_provider.dart';
import 'package:uniyaar/services/bus_schedule_service.dart';
import 'package:uniyaar/services/classroom_service.dart';
import 'package:uniyaar/services/classroom_sync_coordinator.dart';
import 'package:uniyaar/services/notification_service.dart';
import 'package:uniyaar/utils/constants.dart';
import 'package:uniyaar/utils/theme.dart';

void main() {
  testWidgets(
    'Enabling Auto-present saves its start date and refreshes reminders',
    (WidgetTester tester) async {
      final _MemorySettingsRepo settingsRepo = _MemorySettingsRepo();
      final _FakeNotificationService notificationService =
          _FakeNotificationService(settingsRepo);
      await tester.pumpWidget(_settingsHost(settingsRepo, notificationService));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Auto-present'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Auto-present'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Save attendance settings'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save attendance settings'));
      await tester.pumpAndSettle();

      expect(
        settingsRepo.values[SettingsKeys.attendanceMode],
        attendanceModeAuto,
      );
      expect(
        settingsRepo.values[SettingsKeys.autoPresentSince],
        calendarDateKey(DateTime.now()),
      );
      expect(notificationService.rescheduleCount, 1);
    },
  );

  testWidgets('Settings shortcuts keep a semester draft', (tester) async {
    final repo = _MemorySettingsRepo();
    await tester.pumpWidget(
      _settingsHost(repo, _FakeNotificationService(repo)),
    );
    await tester.pumpAndSettle();
    Future<void> jump(String title) async {
      await tester.tap(find.byTooltip('Jump to section'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('Jump to $title')));
      await tester.pumpAndSettle();
      expect(find.text(title).hitTestable(), findsOneWidget);
    }

    await jump('Semester');
    await tester.enterText(find.byType(TextFormField).first, 'Draft term');
    await jump('Class reminders');
    await jump('Semester');
    expect(find.text('Draft term'), findsOneWidget);
  });

  testWidgets('Appearance switches to Dark at once and saves it', (
    WidgetTester tester,
  ) async {
    final _MemorySettingsRepo settingsRepo = _MemorySettingsRepo();
    final _FakeNotificationService notificationService =
        _FakeNotificationService(settingsRepo);
    await tester.pumpWidget(_settingsHost(settingsRepo, notificationService));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    final BuildContext context = tester.element(find.byType(SettingsScreen));
    expect(
      Provider.of<ThemeProvider>(context, listen: false).mode,
      ThemeMode.dark,
    );
    expect(settingsRepo.values[SettingsKeys.themeMode], 'dark');
  });

  test('Saved appearance text maps to a theme mode', () {
    expect(themeModeFromSetting('light'), ThemeMode.light);
    expect(themeModeFromSetting('dark'), ThemeMode.dark);
    // Nothing saved yet, or something unexpected, follows the phone.
    expect(themeModeFromSetting(null), ThemeMode.system);
    expect(themeModeFromSetting('purple'), ThemeMode.system);
    expect(themeModeToSetting(ThemeMode.dark), 'dark');
  });

  testWidgets('More opens the Settings screen', (WidgetTester tester) async {
    final _MemorySettingsRepo settingsRepo = _MemorySettingsRepo();
    final _FakeNotificationService notificationService =
        _FakeNotificationService(settingsRepo);
    await tester.pumpWidget(
      _settingsProviders(settingsRepo, notificationService, const MoreScreen()),
    );
    // The profile card sits above the links, so scroll down to Settings.
    await tester.scrollUntilVisible(find.text('Settings'), 200);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Semester'), findsOneWidget);
  });

  testWidgets('Erase confirmation requires the exact word ERASE', (
    WidgetTester tester,
  ) async {
    final _MemorySettingsRepo settingsRepo = _MemorySettingsRepo();
    final _FakeNotificationService notificationService =
        _FakeNotificationService(settingsRepo);
    await tester.pumpWidget(_settingsHost(settingsRepo, notificationService));
    await tester.pumpAndSettle();

    final Finder eraseCardButton = find.widgetWithText(
      OutlinedButton,
      'Erase all data',
    );
    await tester.scrollUntilVisible(
      eraseCardButton,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(eraseCardButton);
    await tester.pumpAndSettle();
    final Finder eraseButton = find.widgetWithText(
      TextButton,
      'Erase all data',
    );
    expect(tester.widget<TextButton>(eraseButton).onPressed, isNull);

    await tester.enterText(find.byType(TextField).last, 'erase');
    await tester.pumpAndSettle();
    expect(tester.widget<TextButton>(eraseButton).onPressed, isNull);

    await tester.enterText(find.byType(TextField).last, 'ERASE');
    await tester.pumpAndSettle();
    expect(tester.widget<TextButton>(eraseButton).onPressed, isNotNull);
    expect(notificationService.cancelCount, 0);
  });
}

Widget _settingsHost(
  SettingsRepo settingsRepo,
  NotificationService notificationService,
) {
  return _settingsProviders(
    settingsRepo,
    notificationService,
    const SettingsScreen(),
  );
}

Widget _settingsProviders(
  SettingsRepo settingsRepo,
  NotificationService notificationService,
  Widget home,
) {
  final ClassroomRepo classroomRepo = _EmptyClassroomRepo();
  final CourseRepo courseRepo = _EmptyCourseRepo();
  final TaskRepo taskRepo = TaskRepo();
  final ClassroomSyncCoordinator syncCoordinator =
      _FakeClassroomSyncCoordinator(
        settingsRepo: settingsRepo,
        classroomRepo: classroomRepo,
        courseRepo: courseRepo,
        taskRepo: taskRepo,
        notificationService: notificationService,
      );
  return MultiProvider(
    providers: [
      Provider<SettingsRepo>.value(value: settingsRepo),
      Provider<ClassroomService>.value(value: ClassroomService()),
      Provider<ClassroomRepo>.value(value: classroomRepo),
      Provider<CourseRepo>.value(value: courseRepo),
      Provider<TaskRepo>.value(value: taskRepo),
      Provider<ClassroomSyncCoordinator>.value(value: syncCoordinator),
      Provider<NotificationService>.value(value: notificationService),
      ChangeNotifierProvider<ThemeProvider>(
        create: (_) => ThemeProvider(settingsRepo: settingsRepo),
      ),
    ],
    child: MaterialApp(theme: buildAppTheme(), home: home),
  );
}

class _EmptyClassroomRepo extends ClassroomRepo {
  @override
  Future<List<ClassroomLink>> getLinks() async => [];
}

class _EmptyCourseRepo extends CourseRepo {
  @override
  Future<List<Course>> getCourses() async => [];
}

class _FakeClassroomSyncCoordinator extends ClassroomSyncCoordinator {
  _FakeClassroomSyncCoordinator({
    required super.settingsRepo,
    required super.classroomRepo,
    required super.courseRepo,
    required super.taskRepo,
    required super.notificationService,
  }) : super(classroomService: ClassroomService());
}

class _MemorySettingsRepo extends SettingsRepo {
  final Map<String, String> values = {
    SettingsKeys.semesterName: 'Fall 2026',
    SettingsKeys.semesterStart: '2026-09-14',
    SettingsKeys.semesterEnd: '2027-01-22',
    SettingsKeys.attendanceRule: '0.75',
    SettingsKeys.attendanceStrict: '1',
    SettingsKeys.attendanceMode: attendanceModeAsk,
    SettingsKeys.reminderMinutes: '10',
    SettingsKeys.preciseReminders: '0',
  };

  _MemorySettingsRepo() : super();

  @override
  Future<Map<String, String>> getAll() async => Map.of(values);

  @override
  Future<void> saveSettings(Map<String, String> updates) async {
    values.addAll(updates);
  }

  @override
  Future<void> setString(String key, String value) async {
    values[key] = value;
  }
}

class _FakeNotificationService extends NotificationService {
  int rescheduleCount = 0;
  int cancelCount = 0;

  _FakeNotificationService(SettingsRepo settingsRepo)
    : super(
        settingsRepo: settingsRepo,
        timetableRepo: TimetableRepo(settingsRepo: settingsRepo),
        attendanceRepo: AttendanceRepo(settingsRepo: settingsRepo),
        taskRepo: TaskRepo(),
        busScheduleService: BusScheduleService(
          busRouteRepo: BusRouteRepo(),
          timetableRepo: TimetableEditorRepo(),
          attendanceRepo: AttendanceRepo(settingsRepo: settingsRepo),
        ),
      );

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> requestPreciseReminderPermission() async => true;

  @override
  Future<void> rescheduleAll({DateTime? now}) async {
    rescheduleCount++;
  }

  @override
  Future<void> cancelAll() async {
    cancelCount++;
  }
}
