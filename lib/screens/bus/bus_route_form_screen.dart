// Adds or edits a bus route and its scheduled departures (US-16).

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../logic/timetable.dart';
import '../../models/bus_departure.dart';
import '../../models/bus_route.dart';
import '../../repositories/bus_route_repo.dart';

class BusRouteFormScreen extends StatefulWidget {
  final BusRoute? route;

  const BusRouteFormScreen({super.key, this.route});

  @override
  State<BusRouteFormScreen> createState() => _BusRouteFormScreenState();
}

class _BusRouteFormScreenState extends State<BusRouteFormScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _myStopController;
  late final TextEditingController _travelMinutesController;
  late final TextEditingController _reminderMinutesController;
  final List<_DepartureDraft> _departures = [];
  BusRouteRepo? _repo;
  Future<void>? _loadFuture;
  bool _enabled = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final BusRoute? route = widget.route;
    _nameController = TextEditingController(text: route?.name ?? '');
    _myStopController = TextEditingController(text: route?.myStop ?? '');
    _travelMinutesController = TextEditingController(
      text: route?.travelMinutes.toString() ?? '45',
    );
    _reminderMinutesController = TextEditingController(
      text: route?.reminderMinutes.toString() ?? '15',
    );
    _enabled = route?.enabled ?? true;
    if (route == null) {
      _departures.add(_DepartureDraft(stop: ''));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loadFuture == null) {
      _repo = Provider.of<BusRouteRepo>(context, listen: false);
      final int? routeId = widget.route?.id;
      _loadFuture = routeId == null
          ? Future<void>.value()
          : _loadDepartures(routeId);
    }
  }

  Future<void> _loadDepartures(int routeId) async {
    final List<BusDeparture> departures = await _repo!.getDepartures(routeId);
    _departures.addAll(
      departures.map(
        (BusDeparture departure) => _DepartureDraft(
          stop: departure.stop,
          time: departure.time,
          direction: departure.direction,
          weekdays: departure.weekdayList.toSet(),
        ),
      ),
    );
  }

  void _addDeparture() {
    setState(() {
      _departures.add(_DepartureDraft(stop: _myStopController.text.trim()));
    });
  }

  void _removeDeparture(int index) {
    setState(() {
      _departures.removeAt(index).dispose();
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _myStopController.dispose();
    _travelMinutesController.dispose();
    _reminderMinutesController.dispose();
    for (final _DepartureDraft departure in _departures) {
      departure.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.route == null ? 'Add bus route' : 'Edit bus route'),
      ),
      body: FutureBuilder<void>(
        future: _loadFuture,
        builder: (BuildContext context, AsyncSnapshot<void> snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  "Departures couldn't be loaded. Your saved data is safe; "
                  'go back and try again.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return _buildForm();
        },
      ),
    );
  }

  Widget _buildForm() {
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          TextFormField(
            textInputAction: TextInputAction.next,
            controller: _nameController,
            decoration: const InputDecoration(labelText: 'Route name'),
            textCapitalization: TextCapitalization.words,
            validator: (String? value) => value == null || value.trim().isEmpty
                ? 'Enter a route name.'
                : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            textInputAction: TextInputAction.next,
            controller: _myStopController,
            decoration: const InputDecoration(labelText: 'My stop'),
            textCapitalization: TextCapitalization.words,
            validator: (String? value) => value == null || value.trim().isEmpty
                ? 'Enter your stop.'
                : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            textInputAction: TextInputAction.next,
            controller: _travelMinutesController,
            decoration: const InputDecoration(
              labelText: 'Travel time to campus (minutes)',
            ),
            keyboardType: TextInputType.number,
            validator: (String? value) =>
                _validateInteger(value, 'Travel time', 0, 240),
          ),
          const SizedBox(height: 12),
          TextFormField(
            textInputAction: TextInputAction.next,
            controller: _reminderMinutesController,
            decoration: const InputDecoration(
              labelText: 'Bus reminder minutes before',
            ),
            keyboardType: TextInputType.number,
            validator: (String? value) =>
                _validateInteger(value, 'Reminder minutes', 0, 120),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Route reminders enabled'),
            value: _enabled,
            onChanged: (bool value) {
              setState(() {
                _enabled = value;
              });
            },
          ),
          const SizedBox(height: 8),
          Text('Departures', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (int index = 0; index < _departures.length; index++)
            _buildDepartureForm(index),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _saving ? null : _addDeparture,
              icon: const Icon(Icons.add),
              label: const Text('Add departure'),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _saving ? null : _saveRoute,
            child: Text(_saving ? 'Saving…' : 'Save route'),
          ),
        ],
      ),
    );
  }

  Widget _buildDepartureForm(int index) {
    final _DepartureDraft departure = _departures[index];
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Departure ${index + 1}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Remove departure',
                  onPressed: _saving || _departures.length == 1
                      ? null
                      : () => _removeDeparture(index),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: departure.direction,
              decoration: const InputDecoration(labelText: 'Direction'),
              items: const [
                DropdownMenuItem(value: 'to_campus', child: Text('To campus')),
                DropdownMenuItem(
                  value: 'from_campus',
                  child: Text('From campus'),
                ),
              ],
              onChanged: _saving
                  ? null
                  : (String? value) {
                      if (value != null) {
                        setState(() {
                          departure.direction = value;
                        });
                      }
                    },
            ),
            const SizedBox(height: 12),
            TextFormField(
              textInputAction: TextInputAction.next,
              controller: departure.stopController,
              decoration: const InputDecoration(labelText: 'Departure stop'),
              textCapitalization: TextCapitalization.words,
              validator: (String? value) =>
                  value == null || value.trim().isEmpty
                  ? 'Enter the stop for this departure.'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: departure.timeController,
              decoration: const InputDecoration(
                labelText: 'Time (24-hour HH:mm)',
              ),
              keyboardType: TextInputType.datetime,
              validator: _validateTime,
            ),
            const SizedBox(height: 12),
            Text('Days', style: Theme.of(context).textTheme.titleSmall),
            Wrap(
              spacing: 4,
              children: [
                for (int day = DateTime.monday; day <= DateTime.sunday; day++)
                  FilterChip(
                    label: Text(_weekdayName(day)),
                    selected: departure.weekdays.contains(day),
                    onSelected: _saving
                        ? null
                        : (bool selected) {
                            setState(() {
                              if (selected) {
                                departure.weekdays.add(day);
                              } else {
                                departure.weekdays.remove(day);
                              }
                            });
                          },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String? _validateInteger(
    String? value,
    String label,
    int minimum,
    int maximum,
  ) {
    final int? parsed = int.tryParse(value?.trim() ?? '');
    if (parsed == null || parsed < minimum || parsed > maximum) {
      return '$label must be from $minimum to $maximum.';
    }
    return null;
  }

  String? _validateTime(String? value) {
    try {
      timeToMinutes(value?.trim() ?? '');
      return null;
    } on FormatException {
      return 'Enter a time in HH:mm format.';
    }
  }

  Future<void> _saveRoute() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    if (_departures.isEmpty) {
      _showMessage('Add at least one departure.');
      return;
    }
    if (_departures.any((_DepartureDraft item) => item.weekdays.isEmpty)) {
      _showMessage('Choose at least one day for each departure.');
      return;
    }
    final BusRoute? existing = widget.route;
    final BusRoute route = BusRoute(
      id: existing?.id,
      name: _nameController.text.trim(),
      myStop: _myStopController.text.trim(),
      reminderMinutes: int.parse(_reminderMinutesController.text.trim()),
      travelMinutes: int.parse(_travelMinutesController.text.trim()),
      enabled: _enabled,
    );
    final List<BusDeparture> departures = [
      for (final _DepartureDraft item in _departures)
        BusDeparture(
          routeId: existing?.id ?? 0,
          direction: item.direction,
          stop: item.stopController.text.trim(),
          time: item.timeController.text.trim(),
          weekdays: (item.weekdays.toList()..sort()).join(','),
        ),
    ];

    setState(() {
      _saving = true;
    });
    try {
      await _repo!.saveRoute(route, departures);
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } on DatabaseException catch (error) {
      debugPrint('Saving bus route failed: $error');
      _showMessage("Couldn't save the bus route. Try again.");
    } on PlatformException catch (error) {
      debugPrint('Saving bus route failed: $error');
      _showMessage("Couldn't save the bus route. Try again.");
    } on FormatException catch (error) {
      debugPrint('Saving bus route failed: $error');
      _showMessage('Enter departure times using HH:mm.');
    } on ArgumentError catch (error) {
      debugPrint('Saving bus route failed: $error');
      _showMessage(error.message?.toString() ?? "Couldn't save the bus route.");
    } on StateError catch (error) {
      debugPrint('Saving bus route failed: $error');
      _showMessage(error.message);
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  String _weekdayName(int weekday) {
    const List<String> names = [
      'Mon',
      'Tue',
      'Wed',
      'Thu',
      'Fri',
      'Sat',
      'Sun',
    ];
    return names[weekday - 1];
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _DepartureDraft {
  final TextEditingController stopController;
  final TextEditingController timeController;
  String direction;
  final Set<int> weekdays;

  _DepartureDraft({
    String stop = '',
    String time = '',
    this.direction = 'to_campus',
    Set<int>? weekdays,
  }) : stopController = TextEditingController(text: stop),
       timeController = TextEditingController(text: time),
       weekdays =
           weekdays ??
           {
             DateTime.monday,
             DateTime.tuesday,
             DateTime.wednesday,
             DateTime.thursday,
             DateTime.friday,
           };

  void dispose() {
    stopController.dispose();
    timeController.dispose();
  }
}
