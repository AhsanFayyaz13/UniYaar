// Smoke-tests bus route navigation and the manual departure form.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:uniyaar/models/bus_departure.dart';
import 'package:uniyaar/models/bus_route.dart';
import 'package:uniyaar/repositories/bus_route_repo.dart';
import 'package:uniyaar/screens/bus/bus_screen.dart';
import 'package:uniyaar/utils/theme.dart';

void main() {
  testWidgets('Opens the manual route form from an empty bus screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      Provider<BusRouteRepo>.value(
        value: _FakeBusRouteRepo(),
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
      Provider<BusRouteRepo>.value(
        value: repo,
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
      Provider<BusRouteRepo>.value(
        value: _FakeBusRouteRepo(),
        child: MaterialApp(theme: buildAppTheme(), home: const BusScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Import bus list'));
    await tester.pumpAndSettle();

    expect(find.text('Import bus list'), findsOneWidget);
    expect(find.text('Choose file'), findsOneWidget);
  });
}

class _FakeBusRouteRepo extends BusRouteRepo {
  BusRoute? savedRoute;
  List<BusDeparture> savedDepartures = [];

  @override
  Future<List<BusRoute>> getRoutes() async => [];

  @override
  Future<int> saveRoute(BusRoute route, List<BusDeparture> departures) async {
    savedRoute = route;
    savedDepartures = departures;
    return 1;
  }
}
