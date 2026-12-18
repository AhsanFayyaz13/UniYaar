// Lists and edits the holiday dates that suspend all scheduled classes (US-5).

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../logic/timetable.dart';
import '../../models/day_off.dart';
import '../../repositories/timetable_editor_repo.dart';

class DaysOffScreen extends StatefulWidget {
  const DaysOffScreen({super.key});

  @override
  State<DaysOffScreen> createState() => _DaysOffScreenState();
}

class _DaysOffScreenState extends State<DaysOffScreen> {
  /// Shows "2026-12-25" as "Fri, 25 Dec 2026".
  String _formatDate(String isoDate) {
    final DateTime? date = DateTime.tryParse(isoDate);
    if (date == null) {
      return isoDate;
    }
    return DateFormat('EEE, d MMM yyyy').format(date);
  }

  TimetableEditorRepo? _timetableRepo;
  Future<List<DayOff>>? _daysOffFuture;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_daysOffFuture == null) {
      _timetableRepo = Provider.of<TimetableEditorRepo>(context, listen: false);
      _daysOffFuture = _timetableRepo!.getDaysOff();
    }
  }

  Future<void> _addDayOff() async {
    final DateTime? date = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) {
      return;
    }
    final TextEditingController reasonController = TextEditingController();
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Add day off'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(DateFormat('EEE, d MMM yyyy').format(date)),
              TextField(
                controller: reasonController,
                decoration: const InputDecoration(
                  labelText: 'Reason (optional)',
                ),
                textCapitalization: TextCapitalization.sentences,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Save day off'),
            ),
          ],
        );
      },
    );
    final String reason = reasonController.text.trim();
    reasonController.dispose();
    if (confirmed != true) {
      return;
    }

    try {
      await _timetableRepo!.saveDayOff(
        DayOff(
          date: localDateToIso(date),
          reason: reason.isEmpty ? null : reason,
        ),
      );
      if (mounted) {
        setState(() {
          _daysOffFuture = _timetableRepo!.getDaysOff();
        });
      }
    } on DatabaseException catch (error) {
      debugPrint('Saving day off failed: $error');
      _showMessage("Couldn't save the day off. Try again.");
    } on PlatformException catch (error) {
      debugPrint('Saving day off failed: $error');
      _showMessage("Couldn't save the day off. Try again.");
    }
  }

  Future<void> _deleteDayOff(DayOff dayOff) async {
    try {
      await _timetableRepo!.deleteDayOff(dayOff.date);
      if (mounted) {
        setState(() {
          _daysOffFuture = _timetableRepo!.getDaysOff();
        });
      }
    } on DatabaseException catch (error) {
      debugPrint('Removing day off failed: $error');
      _showMessage("Couldn't remove the day off. Try again.");
    } on PlatformException catch (error) {
      debugPrint('Removing day off failed: $error');
      _showMessage("Couldn't remove the day off. Try again.");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Days off')),
      body: FutureBuilder<List<DayOff>>(
        future: _daysOffFuture,
        builder: (BuildContext context, AsyncSnapshot<List<DayOff>> snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _buildError(snapshot.error!);
          }
          final List<DayOff>? daysOff = snapshot.data;
          if (daysOff == null) {
            return _buildError(StateError('Days off could not be loaded.'));
          }
          if (daysOff.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('No days off added.'),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.only(top: 8, bottom: 96),
            itemCount: daysOff.length,
            itemBuilder: (BuildContext context, int index) {
              final DayOff dayOff = daysOff[index];
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: ListTile(
                  leading: const Icon(Icons.event_busy),
                  title: Text(_formatDate(dayOff.date)),
                  subtitle: dayOff.reason == null ? null : Text(dayOff.reason!),
                  trailing: IconButton(
                    tooltip: 'Remove day off',
                    onPressed: () => _deleteDayOff(dayOff),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: // The button grows at most 1.3× with large text, so it stays
          // narrower than the screen.
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: FloatingActionButton.extended(
              onPressed: _addDayOff,
              icon: const Icon(Icons.add),
              label: const Text('Add day off'),
            ),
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
            const Text('Days off could not be loaded.'),
            const SizedBox(height: 8),
            Text('$error', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                setState(() {
                  _daysOffFuture = _timetableRepo!.getDaysOff();
                });
              },
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
