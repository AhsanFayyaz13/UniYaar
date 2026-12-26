// Course detail (SPEC §4 screen 4): tabs Classes · Attendance · Marks · Tasks
// · Classroom · Library (US-3, US-9, US-13, US-15, SPEC §6.9 v2), plus Edit and Archive.

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/class_slot.dart';
import '../../models/course.dart';
import '../../repositories/course_repo.dart';
import '../../repositories/timetable_editor_repo.dart';
import '../../services/notification_service.dart';
import '../grades/marks_tab.dart';
import 'course_attendance_tab.dart';
import 'course_classroom_tab.dart';
import 'course_form_screen.dart';
import 'course_tasks_tab.dart';
import 'course_library_tab.dart';
import '../focus/focus_screen.dart';
import 'slot_form_sheet.dart';
import '../../widgets/error_state.dart';
import '../../widgets/source_badge.dart';

class CourseDetailScreen extends StatefulWidget {
  final Course course;

  /// The tab to open first: 0 Classes, 1 Attendance, 2 Marks, 3 Tasks,
  /// 4 Classroom, 5 Library.
  /// Grades opens the Marks tab, where What do I need? is.
  final int initialTab;

  static const int marksTab = 2;
  static const int libraryTab = 5;

  const CourseDetailScreen({
    super.key,
    required this.course,
    this.initialTab = 0,
  });

  @override
  State<CourseDetailScreen> createState() => _CourseDetailScreenState();
}

class _CourseDetailScreenState extends State<CourseDetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late Course _course;
  CourseRepo? _courseRepo;
  TimetableEditorRepo? _timetableRepo;
  Future<List<ClassSlot>>? _slotsFuture;

  @override
  void initState() {
    super.initState();
    _course = widget.course;
    _tabController = TabController(
      length: 6,
      vsync: this,
      initialIndex: widget.initialTab,
    );
    // Rebuild when the tab changes so the "Add class time" button only shows
    // on the Classes tab.
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_slotsFuture == null) {
      _courseRepo = Provider.of<CourseRepo>(context, listen: false);
      _timetableRepo = Provider.of<TimetableEditorRepo>(context, listen: false);
      _slotsFuture = _loadSlots();
    }
  }

  Future<List<ClassSlot>> _loadSlots() {
    final int? courseId = _course.id;
    if (courseId == null) {
      throw StateError('A saved course is missing its database ID.');
    }
    return _timetableRepo!.getClassSlots(courseId: courseId);
  }

  Future<void> _editCourse() async {
    final bool? saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => CourseFormScreen(course: _course),
      ),
    );
    if (saved != true || !mounted) {
      return;
    }
    final int? id = _course.id;
    if (id == null) {
      throw StateError('A saved course is missing its database ID.');
    }
    final Course? updated = await _courseRepo!.getCourse(id);
    if (updated != null && mounted) {
      setState(() {
        _course = updated;
      });
    }
  }

  /// Archives the course (or brings it back). Its attendance, marks and tasks
  /// are kept; an archived course leaves Today, the timetable and reminders.
  Future<void> _toggleArchived() async {
    final bool archive = !_course.archived;
    if (archive) {
      final bool? confirmed = await showDialog<bool>(
        context: context,
        builder: (BuildContext context) => AlertDialog(
          scrollable: true,
          title: Text('Archive ${_course.displayName}?'),
          content: const Text(
            'It leaves Today, the timetable and reminders. Its attendance, '
            'marks and tasks are kept, and you can bring it back from Courses.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Archive'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) {
        return;
      }
    }
    try {
      await _courseRepo!.setArchived(_course.id!, archive);
    } catch (error) {
      debugPrint('Could not archive the course: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't save. Try again.")),
        );
      }
      return;
    }
    if (!mounted) {
      return;
    }
    try {
      await context.read<NotificationService>().rescheduleAll();
    } catch (error) {
      debugPrint('Could not update reminders after archiving: $error');
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _addSlot() async {
    final int? courseId = _course.id;
    if (courseId == null) {
      throw StateError('A saved course is missing its database ID.');
    }
    final bool? saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) => SlotFormSheet(courseId: courseId),
    );
    if (saved == true && mounted) {
      await _afterSlotChange();
    }
  }

  /// After a class time is added, edited or deleted: reload the list and
  /// update the class reminders, so a deleted class doesn't still remind.
  Future<void> _afterSlotChange() async {
    setState(() {
      _slotsFuture = _loadSlots();
    });
    try {
      await context.read<NotificationService>().rescheduleAll();
    } catch (error) {
      debugPrint(
        'Could not update reminders after a class time change: $error',
      );
    }
  }

  Future<void> _editSlot(ClassSlot slot) async {
    final int? courseId = _course.id;
    if (courseId == null) {
      throw StateError('A saved course is missing its database ID.');
    }
    final bool? saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) =>
          SlotFormSheet(courseId: courseId, slot: slot),
    );
    if (saved == true && mounted) {
      await _afterSlotChange();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_course.displayName),
        actions: [
          IconButton(
            tooltip: 'Edit course',
            onPressed: _editCourse,
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: _course.archived ? 'Unarchive course' : 'Archive course',
            onPressed: _toggleArchived,
            icon: Icon(
              _course.archived
                  ? Icons.unarchive_outlined
                  : Icons.archive_outlined,
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          // Scrollable, so the labels are never cut off with large text.
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: const [
            Tab(text: 'Classes'),
            Tab(text: 'Attendance'),
            Tab(text: 'Marks'),
            Tab(text: 'Tasks'),
            Tab(text: 'Classroom'),
            Tab(text: 'Library'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildClassesTab(),
          CourseAttendanceTab(courseId: _course.id!),
          MarksTab(courseId: _course.id!, courseName: _course.displayName),
          CourseTasksTab(courseId: _course.id!),
          CourseClassroomTab(courseId: _course.id!),
          CourseLibraryTab(courseId: _course.id!),
        ],
      ),
      floatingActionButton: _tabController.index == 0
          ? // The button grows at most 1.3× with large text, so it stays
            // narrower than the screen.
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: FloatingActionButton.extended(
                onPressed: _addSlot,
                icon: const Icon(Icons.add),
                label: const Text('Add class time'),
              ),
            )
          : null,
    );
  }

  Widget _buildClassesTab() {
    return FutureBuilder<List<ClassSlot>>(
      future: _slotsFuture,
      builder: (BuildContext context, AsyncSnapshot<List<ClassSlot>> snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return _buildError(snapshot.error!);
        }
        final List<ClassSlot>? slots = snapshot.data;
        if (slots == null) {
          return _buildError(StateError('Class times could not be loaded.'));
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          children: [
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Color(_course.color),
                  child: const Icon(Icons.school, color: Colors.white),
                ),
                title: Text(_course.name),
                subtitle: Text(
                  [
                    if (_course.code != null) _course.code!,
                    '${_course.creditHours} credits',
                    if (_course.instructor != null) _course.instructor!,
                  ].join(' · '),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () =>
                      _tabController.animateTo(CourseDetailScreen.libraryTab),
                  icon: const Icon(Icons.folder_outlined),
                  label: const Text('Course library'),
                ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => FocusScreen(courseId: _course.id),
                    ),
                  ),
                  icon: const Icon(Icons.timer_outlined),
                  label: const Text('Focus'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Weekly class times',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (slots.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No class times added.'),
                ),
              ),
            for (final ClassSlot slot in slots) _buildSlotCard(slot),
          ],
        );
      },
    );
  }

  Widget _buildSlotCard(ClassSlot slot) {
    final String room = slot.room == null ? '' : ' · ${slot.room}';
    final String teacher = slot.teacher == null ? '' : ' · ${slot.teacher}';
    final SourceBadge? badge = SourceBadge.forSource(slot.source);
    return Card(
      child: ListTile(
        leading: Icon(
          slot.kind == 'lab' ? Icons.science_outlined : Icons.schedule,
        ),
        title: Text('${_weekdayName(slot.weekday)} · ${slot.kind}'),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${slot.startTime}–${slot.endTime}$room$teacher'),
            if (badge != null) ...[const SizedBox(height: 6), badge],
          ],
        ),
        trailing: IconButton(
          tooltip: 'Edit class time',
          onPressed: () => _editSlot(slot),
          icon: const Icon(Icons.edit_outlined),
        ),
      ),
    );
  }

  Widget _buildError(Object error) {
    debugPrint('Class times could not be loaded: $error');
    return ErrorState(
      title: 'Class times could not be loaded.',
      onRetry: () {
        setState(() {
          _slotsFuture = _loadSlots();
        });
      },
    );
  }

  String _weekdayName(int weekday) {
    final DateTime date = DateTime(2026, 1, 5 + weekday - 1);
    return DateFormat('EEEE').format(date);
  }
}
