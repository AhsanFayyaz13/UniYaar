// Lists saved bus routes and opens the manual route form (US-16).

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../models/bus_departure.dart';
import '../../models/bus_route.dart';
import '../../repositories/bus_route_repo.dart';
import 'bus_import_screen.dart';
import 'bus_route_form_screen.dart';

class BusScreen extends StatefulWidget {
  const BusScreen({super.key});

  @override
  State<BusScreen> createState() => _BusScreenState();
}

class _BusScreenState extends State<BusScreen> {
  BusRouteRepo? _repo;
  Future<_BusData>? _dataFuture;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_dataFuture == null) {
      _repo = Provider.of<BusRouteRepo>(context, listen: false);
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
    return _BusData(routes: routes, departures: departures);
  }

  Future<void> _openForm({BusRoute? route}) async {
    final bool? saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => BusRouteFormScreen(route: route),
      ),
    );
    if (saved == true && mounted) {
      setState(() {
        _dataFuture = _loadRoutes();
      });
    }
  }

  Future<void> _openImport() async {
    final bool? imported = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => const BusImportScreen(),
      ),
    );
    if (imported == true && mounted) {
      setState(() {
        _dataFuture = _loadRoutes();
      });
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
        setState(() {
          _dataFuture = _loadRoutes();
        });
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
        setState(() {
          _dataFuture = _loadRoutes();
        });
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
          if (data.routes.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('No bus routes added.'),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 96),
            itemCount: data.routes.length,
            itemBuilder: (BuildContext context, int index) {
              final BusRoute route = data.routes[index];
              final int routeId = route.id!;
              final List<BusDeparture> departures =
                  data.departures[routeId] ?? [];
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: ExpansionTile(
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
                      onChanged: (bool value) =>
                          _toggleRoute(route, departures, value),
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
                      const ListTile(
                        dense: true,
                        title: Text('No departures added.'),
                      ),
                  ],
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add),
        label: const Text('Add route'),
      ),
    );
  }

  Widget _buildError(Object error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Bus routes could not be loaded.'),
            const SizedBox(height: 8),
            Text('$error', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                setState(() {
                  _dataFuture = _loadRoutes();
                });
              },
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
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

  const _BusData({required this.routes, required this.departures});
}
