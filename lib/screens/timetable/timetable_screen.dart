// Shows saved weekly class slots and links to holiday management (US-3, US-5).

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../models/class_slot.dart';
import '../../models/course.dart';
import '../../repositories/course_repo.dart';
import '../../repositories/timetable_editor_repo.dart';
import '../../services/notification_service.dart';
import '../../utils/constants.dart';
import '../courses/course_detail_screen.dart';
import 'days_off_screen.dart';
import 'study_breaks_screen.dart';
import 'timetable_import_screen.dart';
import '../../widgets/source_badge.dart';
import '../../widgets/error_state.dart';

class TimetableScreen extends StatefulWidget {
  const TimetableScreen({super.key});

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  CourseRepo? _courseRepo;
  TimetableEditorRepo? _timetableRepo;
  Future<_TimetableData>? _dataFuture;
  int _weekday = DateTime.now().weekday;
  bool _week = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_dataFuture == null) {
      _courseRepo = Provider.of<CourseRepo>(context, listen: false);
      _timetableRepo = Provider.of<TimetableEditorRepo>(context, listen: false);
      _dataFuture = _loadTimetable();
    }
  }

  Future<_TimetableData> _loadTimetable() async {
    final List<Course> courses = await _courseRepo!.getCourses();
    final List<ClassSlot> slots = await _timetableRepo!.getClassSlots();
    final Map<int, Course> coursesById = {};
    for (final Course course in courses) {
      final int? id = course.id;
      if (id == null) {
        throw StateError('A saved course is missing its database ID.');
      }
      coursesById[id] = course;
    }
    return _TimetableData(coursesById: coursesById, slots: slots);
  }

  Future<void> _openCourse(Course course) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => CourseDetailScreen(course: course),
      ),
    );
    await _rescheduleBusReminders();
    if (mounted) {
      setState(() {
        _dataFuture = _loadTimetable();
      });
    }
  }

  Future<void> _openDaysOff() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => const DaysOffScreen(),
      ),
    );
    await _rescheduleBusReminders();
  }

  Future<void> _openImport() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => const TimetableImportScreen(),
      ),
    );
    await _rescheduleBusReminders();
    if (mounted) {
      setState(() {
        _dataFuture = _loadTimetable();
      });
    }
  }

  Future<void> _rescheduleBusReminders() async {
    try {
      await context.read<NotificationService>().rescheduleAll();
    } on DatabaseException catch (error) {
      debugPrint('Refreshing bus reminders failed: $error');
      _showMessage('Bus reminders could not be updated.');
    } on PlatformException catch (error) {
      debugPrint('Refreshing bus reminders failed: $error');
      _showMessage('Bus reminders could not be updated.');
    } on StateError catch (error) {
      debugPrint('Refreshing bus reminders failed: $error');
      _showMessage('Bus reminders could not be updated.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Timetable'),
        actions: [
          IconButton(
            tooltip: 'Free periods and rooms',
            icon: const Icon(Icons.free_breakfast_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const StudyBreaksScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Import timetable or exams',
            onPressed: _openImport,
            icon: const Icon(Icons.file_upload_outlined),
          ),
          IconButton(
            tooltip: 'Manage days off',
            onPressed: _openDaysOff,
            icon: const Icon(Icons.event_busy_outlined),
          ),
        ],
      ),
      body: FutureBuilder<_TimetableData>(
        future: _dataFuture,
        builder:
            (BuildContext context, AsyncSnapshot<_TimetableData> snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return _buildError(snapshot.error!);
              }
              final _TimetableData? data = snapshot.data;
              if (data == null) {
                return _buildError(
                  StateError('Timetable could not be loaded.'),
                );
              }
              return _buildTimetable(data);
            },
      ),
    );
  }

  Widget _buildTimetable(_TimetableData data) {
    final List<ClassSlot> slots =
        data.slots
            .where((ClassSlot slot) => _week || slot.weekday == _weekday)
            .toList()
          ..sort((a, b) {
            final day = a.weekday.compareTo(b.weekday);
            return day == 0 ? a.startTime.compareTo(b.startTime) : day;
          });
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('Week'),
                selected: _week,
                onSelected: (value) => setState(() => _week = value),
              ),
              for (int day = DateTime.monday; day <= DateTime.sunday; day++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: ChoiceChip(
                    label: Text(_weekdayShortName(day)),
                    selected: !_week && _weekday == day,
                    onSelected: (bool selected) {
                      if (selected) {
                        setState(() {
                          _week = false;
                          _weekday = day;
                        });
                      }
                    },
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: slots.isEmpty
              ? Center(
                  child: Text(
                    _week
                        ? 'No classes scheduled this week.'
                        : 'No classes scheduled for ${_weekdayName(_weekday)}.',
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                  itemCount: slots.length,
                  itemBuilder: (BuildContext context, int index) {
                    final ClassSlot slot = slots[index];
                    final Course? course = data.coursesById[slot.courseId];
                    if (course == null) {
                      return const ListTile(title: Text('Course unavailable'));
                    }
                    final String room = slot.room ?? course.room ?? '';
                    final String roomSuffix = room.isEmpty ? '' : ' · $room';
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_week &&
                            (index == 0 ||
                                slots[index - 1].weekday != slot.weekday))
                          Padding(
                            padding: const EdgeInsets.only(top: 12, bottom: 4),
                            child: Text(
                              _weekdayName(slot.weekday),
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary,
                                  ),
                            ),
                          ),
                        Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: Color(course.color),
                              child: const Icon(
                                Icons.schedule,
                                color: Colors.white,
                              ),
                            ),
                            title: Text(
                              slot.kind == slotKindEvent
                                  ? slot.teacher ?? course.displayName
                                  : course.displayName,
                            ),
                            // The source badge sits under the time, so the
                            // course name keeps the full width.
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${slot.startTime}–${slot.endTime}'
                                  '$roomSuffix'
                                  ' · ${slot.kind}',
                                ),
                                if (slot.source == sourceImport) ...[
                                  const SizedBox(height: 6),
                                  const SourceBadge(label: 'imported'),
                                ],
                              ],
                            ),
                            onTap: () => _openCourse(course),
                          ),
                        ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildError(Object error) {
    debugPrint('Timetable could not be loaded. $error');
    return ErrorState(
      title: 'Timetable could not be loaded.',
      onRetry: () {
        setState(() {
          _dataFuture = _loadTimetable();
        });
      },
    );
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String _weekdayName(int day) {
    const List<String> names = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return names[day - 1];
  }

  String _weekdayShortName(int day) {
    const List<String> names = [
      'Mon',
      'Tue',
      'Wed',
      'Thu',
      'Fri',
      'Sat',
      'Sun',
    ];
    return names[day - 1];
  }
}

class _TimetableData {
  final Map<int, Course> coursesById;
  final List<ClassSlot> slots;

  const _TimetableData({required this.coursesById, required this.slots});
}
