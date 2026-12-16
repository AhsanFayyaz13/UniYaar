// Shows today's bus choices while the remaining Today sections are pending.

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/bus_schedule.dart';
import '../../services/bus_schedule_service.dart';
import '../../widgets/bus_schedule_card.dart';
import '../../widgets/empty_state.dart';

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  BusScheduleService? _scheduleService;
  Future<List<BusDayPlan>>? _weekFuture;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_weekFuture == null) {
      _scheduleService = context.read<BusScheduleService>();
      _weekFuture = _scheduleService!.loadWeek(DateTime.now());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Today')),
      body: FutureBuilder<List<BusDayPlan>>(
        future: _weekFuture,
        builder:
            (BuildContext context, AsyncSnapshot<List<BusDayPlan>> snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return _buildError(snapshot.error!);
              }
              final List<BusDayPlan>? week = snapshot.data;
              if (week == null) {
                return _buildError(StateError('Today could not be loaded.'));
              }
              final bool hasTodayTrips = week.any(
                (BusDayPlan day) =>
                    day.date.year == DateTime.now().year &&
                    day.date.month == DateTime.now().month &&
                    day.date.day == DateTime.now().day,
              );
              if (!hasTodayTrips) {
                return const EmptyState(
                  icon: Icons.today_outlined,
                  title: 'Today',
                  message:
                      'Your classes, tasks and bus for today will show here.',
                );
              }
              return ListView(
                children: [
                  BusScheduleCard(week: week, todayOnly: true),
                  const EmptyState(
                    icon: Icons.today_outlined,
                    title: 'Today',
                    message: 'Your classes and tasks for today will show here.',
                  ),
                ],
              );
            },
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
            const Text("Today's bus schedule could not be loaded."),
            const SizedBox(height: 8),
            Text('$error', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                setState(() {
                  _weekFuture = _scheduleService!.loadWeek(DateTime.now());
                });
              },
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}
