// Reviews and imports Route · Direction · Stop · Time · Days bus lists.

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../logic/bus_import_mapper.dart';
import '../../logic/bus_import_parser.dart';
import '../../models/bus_route.dart';
import '../../models/bus_route_schedule.dart';
import '../../repositories/bus_route_repo.dart';
import '../../services/timetable_import_service.dart';

class BusImportScreen extends StatefulWidget {
  const BusImportScreen({super.key});

  @override
  State<BusImportScreen> createState() => _BusImportScreenState();
}

class _BusImportScreenState extends State<BusImportScreen> {
  final TimetableImportService _service = const TimetableImportService();
  BusRouteRepo? _repo;
  List<ParsedBusSheet> _sheets = [];
  List<BusRoute> _savedRoutes = [];
  ParsedBusSheet? _sheet;
  final Set<int> _selectedRows = {};
  Map<String, _RouteImportDraft> _drafts = {};
  bool _loading = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _repo ??= Provider.of<BusRouteRepo>(context, listen: false);
  }

  @override
  void dispose() {
    _disposeDrafts(_drafts);
    super.dispose();
  }

  Future<void> _pickFile() async {
    setState(() {
      _loading = true;
    });
    try {
      final PickedImportFile? file = await _service.pickFile();
      if (file == null) {
        if (mounted) {
          setState(() {
            _loading = false;
          });
        }
        return;
      }
      final List<ParsedBusSheet> sheets = _service.parseBusFile(
        fileName: file.name,
        bytes: file.bytes,
      );
      final List<BusRoute> savedRoutes = await _repo!.getRoutes();
      if (!mounted) {
        return;
      }
      setState(() {
        _sheets = sheets;
        _savedRoutes = savedRoutes;
        _loading = false;
      });
      _selectSheet(sheets.first);
    } on FormatException catch (error) {
      _showMessage("We couldn't read this bus list. ${error.message}");
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    } on DatabaseException catch (error) {
      debugPrint('Preparing bus import failed: $error');
      _showMessage("Couldn't load saved routes. Try again.");
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    } on PlatformException catch (error) {
      debugPrint('Preparing bus import failed: $error');
      _showMessage("Couldn't open this file. Try again.");
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  void _selectSheet(ParsedBusSheet sheet) {
    final Map<String, _RouteImportDraft> nextDrafts = {};
    final Map<String, List<ParsedBusDeparture>> groups =
        groupBusDeparturesByRoute(sheet.result.departures);
    for (final MapEntry<String, List<ParsedBusDeparture>> entry
        in groups.entries) {
      final ParsedBusDeparture first = entry.value.first;
      final BusRoute? saved = _savedRoute(first.route);
      final List<String> stops =
          entry.value.map((ParsedBusDeparture row) => row.stop).toSet().toList()
            ..sort();
      final String? savedStop = saved?.myStop;
      nextDrafts[entry.key] = _RouteImportDraft(
        routeName: saved?.name ?? first.route,
        existing: saved,
        stops: stops,
        myStop: savedStop != null && stops.contains(savedStop)
            ? savedStop
            : stops.first,
      );
    }
    final Map<String, _RouteImportDraft> oldDrafts = _drafts;
    setState(() {
      _sheet = sheet;
      _selectedRows
        ..clear()
        ..addAll(
          List<int>.generate(sheet.result.departures.length, (int i) => i),
        );
      _drafts = nextDrafts;
    });
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      _disposeDrafts(oldDrafts);
    });
  }

  BusRoute? _savedRoute(String name) {
    final String key = normalizeBusRouteName(name);
    for (final BusRoute route in _savedRoutes) {
      if (normalizeBusRouteName(route.name) == key) {
        return route;
      }
    }
    return null;
  }

  void _toggleRow(int index, bool selected) {
    final ParsedBusSheet? sheet = _sheet;
    if (sheet == null) {
      return;
    }
    setState(() {
      if (selected) {
        _selectedRows.add(index);
      } else {
        _selectedRows.remove(index);
      }
      _updateRouteStops(sheet);
    });
  }

  void _updateRouteStops(ParsedBusSheet sheet) {
    for (final MapEntry<String, _RouteImportDraft> entry in _drafts.entries) {
      final Set<String> uniqueStops = {};
      for (final int index in _selectedRows) {
        final ParsedBusDeparture departure = sheet.result.departures[index];
        if (normalizeBusRouteName(departure.route) == entry.key) {
          uniqueStops.add(departure.stop);
        }
      }
      final List<String> stops = uniqueStops.toList()..sort();
      entry.value.stops = stops;
      if (stops.isNotEmpty && !stops.contains(entry.value.myStop)) {
        entry.value.myStop = stops.first;
      }
    }
  }

  Future<void> _saveImport() async {
    final ParsedBusSheet? sheet = _sheet;
    if (sheet == null) {
      return;
    }
    if (_selectedRows.isEmpty) {
      _showMessage('Select at least one departure before importing.');
      return;
    }

    final List<ParsedBusDeparture> selectedDepartures = [
      for (final int index in _selectedRows) sheet.result.departures[index],
    ];
    final Map<String, List<ParsedBusDeparture>> selectedByRoute =
        groupBusDeparturesByRoute(selectedDepartures);

    final List<BusRouteSchedule> schedules = [];
    for (final MapEntry<String, List<ParsedBusDeparture>> entry
        in selectedByRoute.entries) {
      final _RouteImportDraft? draft = _drafts[entry.key];
      if (draft == null || draft.myStop == null) {
        _showMessage('Choose your stop for each selected route.');
        return;
      }
      final int? travelMinutes = int.tryParse(
        draft.travelMinutesController.text.trim(),
      );
      final int? reminderMinutes = int.tryParse(
        draft.reminderMinutesController.text.trim(),
      );
      if (travelMinutes == null || travelMinutes < 0 || travelMinutes > 240) {
        _showMessage('Travel time must be from 0 to 240 minutes.');
        return;
      }
      if (reminderMinutes == null ||
          reminderMinutes < 0 ||
          reminderMinutes > 120) {
        _showMessage('Reminder minutes must be from 0 to 120.');
        return;
      }

      schedules.add(
        mapImportedBusRoute(
          departures: entry.value,
          myStop: draft.myStop!,
          travelMinutes: travelMinutes,
          reminderMinutes: reminderMinutes,
          existing: draft.existing,
        ),
      );
    }

    setState(() {
      _loading = true;
    });
    try {
      await _repo!.saveSchedules(schedules);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Bus departures imported.')),
        );
        Navigator.of(context).pop(true);
      }
    } on DatabaseException catch (error) {
      debugPrint('Saving bus import failed: $error');
      _showMessage('Bus import failed. Saved routes were not changed.');
    } on PlatformException catch (error) {
      debugPrint('Saving bus import failed: $error');
      _showMessage('Bus import failed. Saved routes were not changed.');
    } on ArgumentError catch (error) {
      debugPrint('Saving bus import failed: $error');
      _showMessage(error.message?.toString() ?? 'Bus import failed.');
    } on StateError catch (error) {
      debugPrint('Saving bus import failed: $error');
      _showMessage(error.message);
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Import bus list'),
        actions: [
          if (_sheet != null)
            IconButton(
              tooltip: 'Choose another file',
              onPressed: _loading ? null : _pickFile,
              icon: const Icon(Icons.file_upload_outlined),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _sheet == null
          ? _buildStart()
          : _buildReview(),
    );
  }

  Widget _buildStart() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.directions_bus_outlined, size: 48),
            const SizedBox(height: 12),
            const Text(
              'Choose a bus list with Route, Direction, Stop, Time, and Days columns.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _pickFile,
              icon: const Icon(Icons.file_open_outlined),
              label: const Text('Choose file'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReview() {
    final ParsedBusSheet sheet = _sheet!;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 6,
            children: const [
              Chip(label: Text('File')),
              Chip(label: Text('Layout')),
              Chip(label: Text('Review')),
            ],
          ),
        ),
        if (_sheets.length > 1)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButtonFormField<String>(
              isExpanded: true,
              key: ValueKey<String>('sheet:${sheet.name}'),
              initialValue: sheet.name,
              decoration: const InputDecoration(labelText: 'Sheet'),
              items: [
                for (final ParsedBusSheet candidate in _sheets)
                  DropdownMenuItem(
                    value: candidate.name,
                    child: Text(candidate.name),
                  ),
              ],
              onChanged: (String? value) {
                if (value == null) {
                  return;
                }
                _selectSheet(
                  _sheets.firstWhere(
                    (ParsedBusSheet candidate) => candidate.name == value,
                  ),
                );
              },
            ),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Review departures',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (sheet.result.problems.isNotEmpty)
                _buildProblems(sheet.result.problems),
              for (
                int index = 0;
                index < sheet.result.departures.length;
                index++
              )
                _buildDepartureTile(index, sheet.result.departures[index]),
              const SizedBox(height: 16),
              Text(
                'Route settings',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final MapEntry<String, _RouteImportDraft> entry
                  in _drafts.entries)
                if (_routeIsSelected(entry.key))
                  _buildRouteSettings(entry.value),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _loading ? null : _saveImport,
                child: const Text('Import departures'),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDepartureTile(int index, ParsedBusDeparture departure) {
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      value: _selectedRows.contains(index),
      title: Text('${departure.route} · ${departure.time}'),
      subtitle: Text(
        '${departure.direction == 'to_campus' ? 'To campus' : 'From campus'}'
        ' · ${departure.stop} · ${_formatDays(departure.weekdays)}',
      ),
      onChanged: (bool? value) => _toggleRow(index, value == true),
    );
  }

  Widget _buildRouteSettings(_RouteImportDraft draft) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              draft.routeName,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (draft.stops.isEmpty)
              const Text('Select at least one departure for this route.')
            else
              DropdownButtonFormField<String>(
                isExpanded: true,
                key: ValueKey<String>(
                  'my-stop:${draft.routeName}:${draft.myStop ?? ''}',
                ),
                initialValue: draft.myStop,
                decoration: const InputDecoration(labelText: 'My stop'),
                items: [
                  for (final String stop in draft.stops)
                    DropdownMenuItem(value: stop, child: Text(stop)),
                ],
                onChanged: (String? value) {
                  setState(() {
                    draft.myStop = value;
                  });
                },
              ),
            TextFormField(
              controller: draft.travelMinutesController,
              decoration: const InputDecoration(
                labelText: 'Travel time to campus (minutes)',
              ),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: draft.reminderMinutesController,
              decoration: const InputDecoration(
                labelText: 'Bus reminder minutes before',
              ),
              keyboardType: TextInputType.number,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProblems(List<BusImportProblem> problems) {
    return Card(
      color: Theme.of(context).colorScheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("We couldn't read ${problems.length} rows."),
            for (final BusImportProblem problem in problems)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Row ${problem.row}: ${problem.reason}'),
              ),
          ],
        ),
      ),
    );
  }

  bool _routeIsSelected(String routeKey) {
    final ParsedBusSheet? sheet = _sheet;
    if (sheet == null) {
      return false;
    }
    return _selectedRows.any(
      (int index) =>
          normalizeBusRouteName(sheet.result.departures[index].route) ==
          routeKey,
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
    return weekdays.map((int day) => names[day - 1]).join(', ');
  }

  void _disposeDrafts(Map<String, _RouteImportDraft> drafts) {
    for (final _RouteImportDraft draft in drafts.values) {
      draft.dispose();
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

class _RouteImportDraft {
  final String routeName;
  final BusRoute? existing;
  List<String> stops;
  String? myStop;
  final TextEditingController travelMinutesController;
  final TextEditingController reminderMinutesController;

  _RouteImportDraft({
    required this.routeName,
    required this.existing,
    required this.stops,
    required this.myStop,
  }) : travelMinutesController = TextEditingController(
         text: existing?.travelMinutes.toString() ?? '45',
       ),
       reminderMinutesController = TextEditingController(
         text: existing?.reminderMinutes.toString() ?? '15',
       );

  void dispose() {
    travelMinutesController.dispose();
    reminderMinutesController.dispose();
  }
}
