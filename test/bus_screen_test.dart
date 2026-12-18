// Smoke-tests bus route navigation and the manual departure form.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:uniyaar/models/bus_departure.dart';
import 'package:uniyaar/models/bus_route.dart';
import 'package:uniyaar/logic/bus_schedule.dart';
import 'package:uniyaar/repositories/attendance_repo.dart';
import 'package:uniyaar/repositories/bus_route_repo.dart';
import 'package:uniyaar/repositories/settings_repo.dart';
import 'package:uniyaar/repositories/task_repo.dart';
import 'package:uniyaar/repositories/timetable_editor_repo.dart';
import 'package:uniyaar/repositories/timetable_repo.dart';
import 'package:uniyaar/screens/bus/bus_screen.dart';
import 'package:uniyaar/services/bus_schedule_service.dart';
import 'package:uniyaar/services/notification_service.dart';
import 'package:uniyaar/utils/theme.dart';

void main() {
  testWidgets('Opens the manual route form from an empty bus screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _withBusProviders(
        _FakeBusRouteRepo(),
        child: MaterialApp(theme: buildAppTheme(), home: const BusScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No bus routes added.'), findsOneWidget);
    await tester.tap(find.text('Add route'));
    await tester.pumpAndSettle();

    expect(find.text('Add bus route'), findsOneWidget);
    expect(find.text('Departure 1'), findsOneWidget);
    expect(find.text('To campus'), findsOneWidget);
    expect(find.text('Time (24-hour HH:mm)'), findsOneWidget);
  });

  testWidgets('Saves a route with its selected departure and weekdays', (
    WidgetTester tester,
  ) async {
    final _FakeBusRouteRepo repo = _FakeBusRouteRepo();
    await tester.pumpWidget(
      _withBusProviders(
        repo,
        child: MaterialApp(theme: buildAppTheme(), home: const BusScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add route'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'Campus bus');
    await tester.enterText(find.byType(TextFormField).at(1), 'Saddar');
    await tester.enterText(find.byType(TextFormField).at(2), '45');
    await tester.enterText(find.byType(TextFormField).at(3), '15');
    await tester.enterText(find.byType(TextFormField).at(4), 'Saddar');
    await tester.enterText(find.byType(TextFormField).at(5), '12:30');
    await tester.dragUntilVisible(
      find.text('Save route'),
      find.byType(ListView),
      const Offset(0, -400),
    );
    await tester.tap(find.text('Save route'));
    await tester.pumpAndSettle();

    expect(repo.savedRoute?.name, 'Campus bus');
    expect(repo.savedRoute?.myStop, 'Saddar');
    expect(repo.savedRoute?.travelMinutes, 45);
    expect(repo.savedDepartures.single.direction, 'to_campus');
    expect(repo.savedDepartures.single.time, '12:30');
    expect(repo.savedDepartures.single.weekdays, '1,2,3,4,5');
  });

  testWidgets('Opens bus-list import from the route screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _withBusProviders(
        _FakeBusRouteRepo(),
        child: MaterialApp(theme: buildAppTheme(), home: const BusScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Import bus list'));
    await tester.pumpAndSettle();

    expect(find.text('Import bus list'), findsOneWidget);
    expect(find.text('Choose file'), findsOneWidget);
  });

  testWidgets('Explains notification use before requesting permission', (
    WidgetTester tester,
  ) async {
    final _FakeBusRouteRepo repo = _FakeBusRouteRepo(
      routes: [const BusRoute(id: 1, name: 'Campus bus', myStop: 'Saddar')],
    );
    final _FakeBusScheduleService scheduleService = _FakeBusScheduleService();
    final _FakeNotificationService notificationService =
        _FakeNotificationService(scheduleService);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<BusRouteRepo>.value(value: repo),
          Provider<BusScheduleService>.value(value: scheduleService),
          Provider<NotificationService>.value(value: notificationService),
        ],
        child: MaterialApp(theme: buildAppTheme(), home: const BusScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Enable'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'UniYaar reminds you before classes, buses and deadlines, and asks after each class whether you attended. Allow notifications so this works.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();

    expect(notificationService.permissionRequested, isTrue);
    expect(find.text('Bus reminders are turned off'), findsNothing);
  });
}

class _FakeBusRouteRepo extends BusRouteRepo {
  final List<BusRoute> routes;
  BusRoute? savedRoute;
  List<BusDeparture> savedDepartures = [];

  _FakeBusRouteRepo({this.routes = const []});

  @override
  Future<List<BusRoute>> getRoutes() async => routes;

  @override
  Future<List<BusDeparture>> getDepartures(int routeId) async => [];

  @override
  Future<int> saveRoute(BusRoute route, List<BusDeparture> departures) async {
    savedRoute = route;
    savedDepartures = departures;
    return 1;
  }
}

Widget _withBusProviders(_FakeBusRouteRepo routeRepo, {required Widget child}) {
  final _FakeBusScheduleService scheduleService = _FakeBusScheduleService();
  return MultiProvider(
    providers: [
      Provider<BusRouteRepo>.value(value: routeRepo),
      Provider<BusScheduleService>.value(value: scheduleService),
      Provider<NotificationService>.value(
        value: _FakeNotificationService(scheduleService),
      ),
    ],
    child: child,
  );
}

class _FakeBusScheduleService extends BusScheduleService {
  _FakeBusScheduleService()
    : super(
        busRouteRepo: _FakeBusRouteRepo(),
        timetableRepo: TimetableEditorRepo(),
        attendanceRepo: AttendanceRepo(settingsRepo: SettingsRepo()),
      );

  @override
  Future<List<BusDayPlan>> loadWeek(DateTime now) async => [];
}

class _FakeNotificationService extends NotificationService {
  _FakeNotificationService(BusScheduleService scheduleService)
    : super(
        busScheduleService: scheduleService,
        settingsRepo: SettingsRepo(),
        timetableRepo: TimetableRepo(settingsRepo: SettingsRepo()),
        attendanceRepo: AttendanceRepo(settingsRepo: SettingsRepo()),
        taskRepo: TaskRepo(),
      );

  bool permissionRequested = false;
  bool _notificationsEnabled = false;

  @override
  Future<bool> notificationsEnabled() async => _notificationsEnabled;

  @override
  Future<bool> requestNotificationPermission() async {
    permissionRequested = true;
    _notificationsEnabled = true;
    return true;
  }

  @override
  Future<void> rescheduleAll({DateTime? now}) async {}
}
