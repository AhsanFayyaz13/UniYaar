// Checks the first-run setup wizard starts with its first of six steps.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:uniyaar/repositories/attendance_repo.dart';
import 'package:uniyaar/repositories/bus_route_repo.dart';
import 'package:uniyaar/repositories/settings_repo.dart';
import 'package:uniyaar/repositories/timetable_editor_repo.dart';
import 'package:uniyaar/repositories/timetable_repo.dart';
import 'package:uniyaar/screens/setup/setup_wizard_screen.dart';
import 'package:uniyaar/services/bus_schedule_service.dart';
import 'package:uniyaar/services/notification_service.dart';
import 'package:uniyaar/utils/theme.dart';

void main() {
  testWidgets('Setup wizard opens on semester details with six-step progress', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: SetupWizardScreen(
          settingsRepo: SettingsRepo(),
          notificationService: _FakeNotificationService(),
          onComplete: () {},
        ),
      ),
    );

    expect(find.text('Step 1 of 6'), findsOneWidget);
    expect(find.text('Semester details'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });

  testWidgets('Setup rejects a semester that ends on its start date', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: SetupWizardScreen(
          settingsRepo: SettingsRepo(),
          notificationService: _FakeNotificationService(),
          onComplete: () {},
        ),
      ),
    );

    await tester.enterText(find.byType(TextFormField).first, 'Fall 2026');
    await tester.tap(find.byType(TextFormField).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TextFormField).at(2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(
      find.text('The end date must be after the start date.'),
      findsOneWidget,
    );
  });
}

class _FakeNotificationService extends NotificationService {
  _FakeNotificationService()
    : super(
        settingsRepo: SettingsRepo(),
        timetableRepo: TimetableRepo(settingsRepo: SettingsRepo()),
        attendanceRepo: AttendanceRepo(settingsRepo: SettingsRepo()),
        busScheduleService: BusScheduleService(
          busRouteRepo: BusRouteRepo(),
          timetableRepo: TimetableEditorRepo(),
          attendanceRepo: AttendanceRepo(settingsRepo: SettingsRepo()),
        ),
      );

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> requestNotificationPermission() async => true;
}
