// Look ahead at personal gaps and check the faculty room timetable.
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/study_breaks.dart';
import '../focus/focus_screen.dart';
import '../../repositories/task_repo.dart';
import '../../repositories/timetable_repo.dart';
import '../../repositories/settings_repo.dart';
import '../../services/timetable_import_service.dart';
import '../../widgets/local_search_field.dart';

String periodLabel(Period p) {
  final time = DateFormat('HH:mm');
  return '${time.format(p.start)} – ${time.format(p.end)}';
}

class StudyBreaksScreen extends StatefulWidget {
  const StudyBreaksScreen({super.key});
  @override
  State<StudyBreaksScreen> createState() => _StudyBreaksState();
}

class _StudyBreaksState extends State<StudyBreaksScreen> {
  int minimum = 30;
  late final Future<List<Period>> gaps = _load();
  Future<List<Period>> _load() async {
    final timetable = context.read<TimetableRepo>();
    final tasks = context.read<TaskRepo>();
    final today = DateUtils.dateOnly(DateTime.now());
    final classes = await timetable.getOccurrences(
      rangeStart: today,
      rangeEnd: today.add(const Duration(days: 6)),
    );
    final exams = await tasks.getExamTasks();
    final end = today.add(const Duration(days: 7));
    return freePeriods(
      [for (final c in classes) Period(c.startsAt, c.endsAt)],
      exams,
    ).where((p) => !p.start.isBefore(today) && p.start.isBefore(end)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Free periods')),
      body: FutureBuilder(
        future: gaps,
        builder: (context, snapshot) {
          final now = DateTime.now();
          final results = <Period>[];
          for (final p in snapshot.data ?? <Period>[]) {
            final start = now.isAfter(p.start) ? now : p.start;
            if (p.end.difference(start).inMinutes >= minimum) {
              results.add(Period(start, p.end));
            }
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                color: theme.colorScheme.primaryContainer,
                child: ListTile(
                  leading: const Icon(Icons.meeting_room_outlined),
                  title: const Text('Room finder'),
                  subtitle: const Text(
                    'Check any time in the faculty timetable',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const RoomFinderScreen()),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text('Next seven days', style: theme.textTheme.titleLarge),
              const Text('Time between scheduled classes, events and exams.'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  for (final n in [1, 30, 60, 90])
                    ChoiceChip(
                      label: Text(n == 1 ? 'All' : '$n+ min'),
                      selected: minimum == n,
                      onSelected: (_) => setState(() => minimum = n),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (snapshot.hasError)
                const Text(
                  'Could not load your schedule. Reopen this page to retry.',
                )
              else if (!snapshot.hasData)
                const LinearProgressIndicator()
              else if (results.isEmpty)
                const Text(
                  'No matching gaps this week. Try a shorter duration.',
                )
              else
                for (final p in results)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            DateFormat('EEEE, d MMM').format(p.start),
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          Text(
                            periodLabel(p),
                            style: theme.textTheme.titleLarge,
                          ),
                          Text('${p.minutes} minutes free'),
                          TextButton.icon(
                            icon: const Icon(Icons.timer_outlined),
                            label: const Text('Start studying'),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const FocusScreen(),
                              ),
                            ),
                          ),
                          TextButton.icon(
                            icon: const Icon(Icons.meeting_room_outlined),
                            label: const Text('Find a room'),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => RoomFinderScreen(gap: p),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class RoomFinderScreen extends StatefulWidget {
  final Period? gap;
  const RoomFinderScreen({super.key, this.gap});
  @override
  State<RoomFinderScreen> createState() => _RoomFinderState();
}

class _RoomFinderState extends State<RoomFinderScreen> {
  late DateTime start;
  late int minutes;
  RoomGrid? grid;
  final search = TextEditingController();
  bool labs = false, busy = false, loading = true;
  @override
  void initState() {
    super.initState();
    start = widget.gap?.start ?? DateTime.now();
    minutes = widget.gap?.minutes ?? 30;
    _restore();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    try {
      final raw = await context.read<SettingsRepo>().getString(RoomGrid.key);
      if (raw != null) grid = RoomGrid.decode(raw);
    } catch (_) {
      _message('Could not read saved rooms. Choose the workbook again.');
    }
    if (mounted) setState(() => loading = false);
  }

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _choose() async {
    final repo = context.read<SettingsRepo>();
    setState(() => loading = true);
    try {
      const service = TimetableImportService();
      final file = await service.pickFile();
      if (file == null || !mounted) return;
      final sheets = service.parseTimetableFile(
        fileName: file.name,
        bytes: file.bytes,
      );
      final sheet = sheets.length == 1
          ? sheets.first
          : await showDialog<ParsedTimetableSheet>(
              context: context,
              builder: (context) => SimpleDialog(
                title: const Text('Choose faculty sheet'),
                children: [
                  for (final s in sheets)
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(context, s),
                      child: Text(
                        '${s.name} · ${s.result.batches.length} batches',
                      ),
                    ),
                ],
              ),
            );
      if (sheet == null) return;
      final next = RoomGrid.fromSheet(sheet.result, sheet.name, DateTime.now());
      await repo.setString(RoomGrid.key, next.encode());
      grid = next;
    } catch (_) {
      _message(
        'Choose a faculty timetable with room numbers. Saved rooms were kept.',
      );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = grid;
    final period = Period(start, start.add(Duration(minutes: minutes)));
    final names =
        data?.bookings.keys
            .where(
              (name) =>
                  (labs || !name.startsWith('Lab ')) &&
                  name.toLowerCase().contains(
                    search.text.trim().toLowerCase(),
                  ) &&
                  data.busy(name, period) == busy,
            )
            .toList() ??
        [];
    names.sort();
    return Scaffold(
      appBar: AppBar(title: const Text('Room finder')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (loading) const LinearProgressIndicator(),
          if (data == null && !loading)
            const Text(
              'Choose the full Excel timetable. Your personal classes will stay unchanged.',
            ),
          if (data != null)
            Text(
              '${data.sheet} · ${data.batches} batches · Saved ${DateFormat("d MMM yyyy").format(data.saved)}',
            ),
          OutlinedButton.icon(
            onPressed: loading ? null : _choose,
            icon: const Icon(Icons.upload_file),
            label: Text(data == null ? 'Choose timetable' : 'Change workbook'),
          ),
          if (data != null) ...[
            const Text(
              'Weekly bookings only. Confirm access at the room. Exams, changes and unlisted bookings may be missing.',
            ),
            if (data.missing > 0)
              Text('${data.missing} entries unresolved or missing rooms.'),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (int day = 1; day <= 7; day++)
                  ChoiceChip(
                    label: Text(
                      DateFormat('EEE').format(DateTime(2024, 1, day)),
                    ),
                    selected: start.weekday == day,
                    onSelected: (_) => setState(
                      () => start = start.add(
                        Duration(days: day - start.weekday),
                      ),
                    ),
                  ),
              ],
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.schedule),
              label: Text(periodLabel(period)),
              onPressed: () async {
                final t = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay.fromDateTime(start),
                );
                if (t != null && mounted) {
                  setState(
                    () => start = DateTime(
                      start.year,
                      start.month,
                      start.day,
                      t.hour,
                      t.minute,
                    ),
                  );
                }
              },
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final n in {
                  15,
                  30,
                  60,
                  90,
                  if (widget.gap != null) widget.gap!.minutes,
                })
                  ChoiceChip(
                    label: Text('$n min'),
                    selected: n == minutes,
                    onSelected: (_) => setState(() => minutes = n),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            LocalSearchField(
              label: 'Room number',
              controller: search,
              onChanged: () => setState(() {}),
            ),
            Wrap(
              spacing: 8,
              children: [
                FilterChip(
                  label: const Text('Include labs'),
                  selected: labs,
                  onSelected: (v) => setState(() => labs = v),
                ),
                FilterChip(
                  label: const Text('Booked only'),
                  selected: busy,
                  onSelected: (v) => setState(() => busy = v),
                ),
              ],
            ),
            if (period.end.day != start.day)
              const Text('Choose a period that ends before midnight.')
            else if (!data.bookings.values.any(
              (list) => list.any((b) => b[0] == start.weekday),
            ))
              const Text('No timetable coverage for this day.')
            else ...[
              Text(
                '${busy ? "Booked" : "No listed booking"} · ${names.length}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final name in names)
                    Chip(
                      avatar: Icon(
                        busy ? Icons.event_busy : Icons.meeting_room_outlined,
                      ),
                      label: Text(name),
                    ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}
