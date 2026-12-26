// Course focus timer, restored on return with totals per course (US-21).
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/study_stats.dart';
import '../../repositories/course_repo.dart';
import '../../repositories/focus_repo.dart';
import '../../services/notification_service.dart';

class FocusScreen extends StatefulWidget {
  final int? courseId;
  const FocusScreen({super.key, this.courseId});
  @override
  State<FocusScreen> createState() => _FocusState();
}

class _FocusState extends State<FocusScreen> {
  late final repo = context.read<FocusRepo>();
  late final notifications = context.read<NotificationService>();
  Timer? ticker;
  FocusRun? run;
  int minutes = 25;
  int? course;
  Map<int, String> names = {};
  Map<int?, int> totals = {};
  bool loading = true, saving = false, failed = false;
  String? notice;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    ticker?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final courses = await context.read<CourseRepo>().getCourses();
      if (!mounted) return;
      names = {for (final c in courses) c.id!: c.displayName};
      run = await repo.current();
      course = run == null ? widget.courseId : run!.courseId;
      if (course != null) {
        names.putIfAbsent(course!, () => 'Archived course');
      }
      minutes = run?.minutes ?? 25;
      totals = await repo.totals();
      if (!mounted) return;
      ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
      _tick();
      failed = false;
    } catch (_) {
      failed = true;
    }
    if (mounted) setState(() => loading = false);
  }

  void _tick() {
    if (saving || run?.end == null) return;
    if (run!.left(DateTime.now()) == 0) {
      _update(null);
    } else {
      setState(() {});
    }
  }

  Future<void> _update(FocusRun? next) async {
    if (saving) return;
    setState(() {
      saving = true;
      notice = null;
    });
    final now = DateTime.now();
    final alarm = notifications;
    final completed = next == null && run!.left(now) == 0;
    try {
      if (next == null) {
        final previous = run!;
        await repo.finish(previous, now);
        run = null;
        notice = previous.left(now) == 0
            ? 'Session complete · ${previous.minutes} min'
            : 'Stopped · ${previous.studied(now)} min recorded';
        totals = await repo.totals();
      } else {
        await repo.save(next);
        run = next;
      }
      try {
        if (!completed) {
          await alarm.setFocusAlarm(next?.end);
        }
      } catch (_) {
        notice = 'Timer saved. The notification could not be updated.';
      }
    } catch (_) {
      notice = 'Unable to save your session. Try again.';
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = run;
    final seconds = active?.left(DateTime.now()) ?? minutes * 60;
    final paused = active != null && active.end == null;
    return Scaffold(
      appBar: AppBar(title: const Text('Focus timer')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : failed
          ? Center(
              child: TextButton(
                onPressed: _load,
                child: const Text('Retry loading timer'),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  color: theme.colorScheme.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        Text(
                          names[course] ?? 'Independent study',
                          style: theme.textTheme.titleMedium,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        SizedBox.square(
                          dimension: 190,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Positioned.fill(
                                child: CircularProgressIndicator(
                                  value: seconds / (minutes * 60),
                                  strokeWidth: 8,
                                  backgroundColor: theme.colorScheme.surface,
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(18),
                                child: FittedBox(
                                  child: Text(
                                    '${(seconds ~/ 60).toString().padLeft(2, "0")}:${(seconds % 60).toString().padLeft(2, "0")}',
                                    style: theme.textTheme.displayMedium,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          icon: Icon(
                            active == null || paused
                                ? Icons.play_arrow
                                : Icons.pause,
                          ),
                          label: Text(
                            active == null
                                ? 'Start focus'
                                : paused
                                ? 'Resume'
                                : 'Pause',
                          ),
                          onPressed: saving
                              ? null
                              : () => _update(
                                  active == null
                                      ? FocusRun.start(
                                          course,
                                          minutes,
                                          DateTime.now(),
                                        )
                                      : active.toggle(DateTime.now()),
                                ),
                        ),
                        if (active != null)
                          TextButton(
                            onPressed: saving ? null : () => _update(null),
                            child: const Text('End session'),
                          ),
                      ],
                    ),
                  ),
                ),
                if (notice != null)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(notice!),
                  ),
                if (active == null) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: course ?? -1,
                    decoration: const InputDecoration(labelText: 'Course'),
                    items: [
                      const DropdownMenuItem(
                        value: -1,
                        child: Text('Independent study'),
                      ),
                      for (final c in names.entries)
                        DropdownMenuItem(
                          value: c.key,
                          child: Text(c.value, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (id) =>
                        setState(() => course = id == -1 ? null : id),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final n in [5, 15, 25, 45, 60])
                        ChoiceChip(
                          label: Text('$n min'),
                          selected: minutes == n,
                          onSelected: (_) => setState(() => minutes = n),
                        ),
                    ],
                  ),
                ] else
                  const Text(
                    'You can leave this screen. Reopen Focus timer to check your session.',
                  ),
                const SizedBox(height: 20),
                Text(
                  'Study time · all sessions',
                  style: theme.textTheme.titleMedium,
                ),
                if (totals.isEmpty)
                  const Text('Full minutes appear here after each session.'),
                for (final t in totals.entries)
                  Card(
                    child: ListTile(
                      title: Text(
                        t.key == null
                            ? 'Independent study'
                            : names[t.key] ?? 'Archived course',
                      ),
                      subtitle: Text('${t.value} minutes'),
                    ),
                  ),
              ],
            ),
    );
  }
}
