// Lists saved bus routes and opens the manual route form (US-16).

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../models/bus_departure.dart';
import '../../models/bus_route.dart';
import '../../repositories/bus_route_repo.dart';
import '../../services/bus_schedule_service.dart';
import '../../services/notification_service.dart';
import '../../logic/bus_schedule.dart';
import '../../widgets/bus_schedule_card.dart';
import 'bus_import_screen.dart';
import 'bus_route_form_screen.dart';
import '../../widgets/error_state.dart';

class BusScreen extends StatefulWidget {
  const BusScreen({super.key});

  @override
  State<BusScreen> createState() => _BusScreenState();
}

class _BusScreenState extends State<BusScreen> {
  bool _todayOnly = false;
  BusRouteRepo? _repo;
  BusScheduleService? _scheduleService;
  NotificationService? _notificationService;
  Future<_BusData>? _dataFuture;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_dataFuture == null) {
      _repo = Provider.of<BusRouteRepo>(context, listen: false);
      _scheduleService = Provider.of<BusScheduleService>(
        context,
        listen: false,
      );
      _notificationService = Provider.of<NotificationService>(
        context,
        listen: false,
      );
      _dataFuture = _loadRoutes();
    }
  }

  Future<_BusData> _loadRoutes() async {
    final List<BusRoute> routes = await _repo!.getRoutes();
    final Map<int, List<BusDeparture>> departures = {};
    for (final BusRoute route in routes) {
      final int? id = route.id;
      if (id == null) {
        throw StateError('A saved bus route is missing its database ID.');
      }
      departures[id] = await _repo!.getDepartures(id);
    }
    final List<BusDayPlan> week = await _scheduleService!.loadWeek(
      DateTime.now(),
    );
    final bool notificationsEnabled = await _notificationService!
        .notificationsEnabled();
    return _BusData(
      routes: routes,
      departures: departures,
      week: week,
      notificationsEnabled: notificationsEnabled,
    );
  }

  Future<void> _openForm({BusRoute? route}) async {
    final bool? saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => BusRouteFormScreen(route: route),
      ),
    );
    if (saved == true && mounted) {
      await _refreshBusData();
    }
  }

  Future<void> _openImport() async {
    final bool? imported = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => const BusImportScreen(),
      ),
    );
    if (imported == true && mounted) {
      await _refreshBusData();
    }
  }

  Future<void> _refreshBusData() async {
    if (!mounted) {
      return;
    }
    setState(() {
      _dataFuture = _loadRoutes();
    });
    await _rescheduleAfterChange();
  }

  Future<void> _rescheduleAfterChange() async {
    try {
      await _notificationService!.rescheduleAll();
    } on DatabaseException catch (error) {
      debugPrint('Refreshing bus reminders failed: $error');
      _showMessage('Bus data was saved, but reminders could not be updated.');
    } on PlatformException catch (error) {
      debugPrint('Refreshing bus reminders failed: $error');
      _showMessage('Bus data was saved, but reminders could not be updated.');
    } on StateError catch (error) {
      debugPrint('Refreshing bus reminders failed: $error');
      _showMessage('Bus data was saved, but reminders could not be updated.');
    }
  }

  Future<void> _toggleRoute(
    BusRoute route,
    List<BusDeparture> departures,
    bool enabled,
  ) async {
    try {
      await _repo!.saveRoute(
        BusRoute(
          id: route.id,
          name: route.name,
          myStop: route.myStop,
          reminderMinutes: route.reminderMinutes,
          travelMinutes: route.travelMinutes,
          enabled: enabled,
        ),
        departures,
      );
      if (mounted) {
        await _refreshBusData();
      }
    } on DatabaseException catch (error) {
      debugPrint('Updating bus route failed: $error');
      _showMessage("Couldn't update the bus route. Try again.");
    } on ArgumentError catch (error) {
      debugPrint('Updating bus route failed: $error');
      _showMessage("Couldn't update the bus route. Try again.");
    } on PlatformException catch (error) {
      debugPrint('Updating bus route failed: $error');
      _showMessage("Couldn't update the bus route. Try again.");
    } on StateError catch (error) {
      debugPrint('Updating bus route failed: $error');
      _showMessage(error.message);
    }
  }

  Future<void> _deleteRoute(BusRoute route) async {
    final int? id = route.id;
    if (id == null) {
      return;
    }
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Remove bus route?'),
        content: Text('Remove ${route.name} and its departures?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    try {
      await _repo!.deleteRoute(id);
      if (mounted) {
        await _refreshBusData();
      }
    } on DatabaseException catch (error) {
      debugPrint('Removing bus route failed: $error');
      _showMessage("Couldn't remove the bus route. Try again.");
    } on PlatformException catch (error) {
      debugPrint('Removing bus route failed: $error');
      _showMessage("Couldn't remove the bus route. Try again.");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bus routes'),
        actions: [
          IconButton(
            tooltip: 'Import bus list',
            onPressed: _openImport,
            icon: const Icon(Icons.file_upload_outlined),
          ),
        ],
      ),
      body: FutureBuilder<_BusData>(
        future: _dataFuture,
        builder: (BuildContext context, AsyncSnapshot<_BusData> snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _buildError(snapshot.error!);
          }
          final _BusData? data = snapshot.data;
          if (data == null) {
            return _buildError(StateError('Bus routes could not be loaded.'));
          }
          final bool hasEnabledRoute = data.routes.any(
            (BusRoute route) => route.enabled,
          );
          return ListView(
            padding: const EdgeInsets.only(top: 8, bottom: 96),
            children: [
              if (data.week.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Today'),
                        selected: _todayOnly,
                        onSelected: (_) => setState(() => _todayOnly = true),
                      ),
                      ChoiceChip(
                        label: const Text('Week'),
                        selected: !_todayOnly,
                        onSelected: (_) => setState(() => _todayOnly = false),
                      ),
                    ],
                  ),
                ),
              BusScheduleCard(week: data.week, todayOnly: _todayOnly),
              if (hasEnabledRoute && !data.notificationsEnabled)
                _buildNotificationPermissionCard(),
              if (data.routes.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('No bus routes added.')),
                ),
              for (final BusRoute route in data.routes)
                _buildRouteCard(data, route),
            ],
          );
        },
      ),
      floatingActionButton: // The button grows at most 1.3× with large text, so it stays
          // narrower than the screen.
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: FloatingActionButton.extended(
              onPressed: () => _openForm(),
              icon: const Icon(Icons.add),
              label: const Text('Add route'),
            ),
          ),
    );
  }

  Widget _buildRouteCard(_BusData data, BusRoute route) {
    final int routeId = route.id!;
    final List<BusDeparture> departures = data.departures[routeId] ?? [];
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ExpansionTile(
        key: PageStorageKey<int>(routeId),
        leading: const Icon(Icons.directions_bus_outlined),
        title: Text(route.name),
        subtitle: Text(
          '${route.myStop ?? 'No stop selected'} · '
          '${route.travelMinutes} min to campus · '
          '${departures.length} departures',
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PopupMenuButton<String>(
              tooltip: 'Route actions',
              onSelected: (String action) {
                if (action == 'edit') {
                  _openForm(route: route);
                } else {
                  _deleteRoute(route);
                }
              },
              itemBuilder: (BuildContext context) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'delete', child: Text('Remove')),
              ],
              icon: const Icon(Icons.more_vert),
            ),
            const Icon(Icons.expand_more),
          ],
        ),
        children: [
          SwitchListTile(
            title: const Text('Route reminders enabled'),
            value: route.enabled,
            onChanged: (bool value) => _toggleRoute(route, departures, value),
          ),
          for (final BusDeparture departure in departures)
            ListTile(
              dense: true,
              title: Text(
                '${departure.direction == 'to_campus' ? 'To campus' : 'From campus'}'
                ' · ${departure.time}',
              ),
              subtitle: Text(
                '${departure.stop} · ${_formatDays(departure.weekdayList)}',
              ),
            ),
          if (departures.isEmpty)
            const ListTile(dense: true, title: Text('No departures added.')),
        ],
      ),
    );
  }

  Widget _buildNotificationPermissionCard() {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        leading: const Icon(Icons.notifications_off_outlined),
        title: const Text('Bus reminders are turned off'),
        trailing: TextButton(
          onPressed: _requestNotificationPermission,
          child: const Text('Enable'),
        ),
      ),
    );
  }

  Future<void> _requestNotificationPermission() async {
    final bool? explained = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Allow notifications?'),
        content: const Text(
          'UniYaar reminds you before classes, buses and deadlines, and asks after each class whether you attended. Allow notifications so this works.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Allow'),
          ),
        ],
      ),
    );
    if (explained != true) {
      return;
    }
    try {
      final bool granted = await _notificationService!
          .requestNotificationPermission();
      if (!granted) {
        _showMessage('Notifications are still turned off.');
        return;
      }
      await _refreshBusData();
    } on PlatformException catch (error) {
      debugPrint('Requesting notification permission failed: $error');
      _showMessage('Could not enable notifications. Try again.');
    } on StateError catch (error) {
      debugPrint('Requesting notification permission failed: $error');
      _showMessage('Could not enable notifications. Try again.');
    }
  }

  Widget _buildError(Object error) {
    debugPrint('Bus routes could not be loaded. $error');
    return ErrorState(
      title: 'Bus routes could not be loaded.',
      onRetry: () {
        setState(() {
          _dataFuture = _loadRoutes();
        });
      },
    );
  }

  String _formatDays(List<int> weekdays) {
    const List<String> names = [
      'Mon',
      'Tue',
      'Wed',
      'Thu',
      'Fri',
      'Sat',
      'Sun',
    ];
    if (weekdays.any((int day) => day < 1 || day > names.length)) {
      return 'Invalid days';
    }
    return weekdays.map((int day) => names[day - 1]).join(', ');
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _BusData {
  final List<BusRoute> routes;
  final Map<int, List<BusDeparture>> departures;
  final List<BusDayPlan> week;
  final bool notificationsEnabled;

  const _BusData({
    required this.routes,
    required this.departures,
    required this.week,
    required this.notificationsEnabled,
  });
}
