// Courses tab (SPEC §4 screen 3): lists courses, opens Course detail and the
// course form, and can show archived courses so they can be brought back.
// Pull down to reload.

import 'package:material_ui/material_ui.dart';

import '../../widgets/local_search_field.dart';

import 'package:provider/provider.dart';

import '../../models/course.dart';
import '../../repositories/course_repo.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_state.dart';
import '../../widgets/source_badge.dart';
import 'course_detail_screen.dart';
import 'course_form_screen.dart';

class CoursesScreen extends StatefulWidget {
  const CoursesScreen({super.key});

  @override
  State<CoursesScreen> createState() => _CoursesScreenState();
}

class _CoursesScreenState extends State<CoursesScreen> {
  CourseRepo? _courseRepo;
  Future<List<Course>>? _coursesFuture;
  bool _showArchived = false;
  final _search = TextEditingController();
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_coursesFuture == null) {
      _courseRepo = Provider.of<CourseRepo>(context, listen: false);
      _coursesFuture = _loadCourses();
    }
  }

  Future<List<Course>> _loadCourses() {
    return _showArchived
        ? _courseRepo!.getArchivedCourses()
        : _courseRepo!.getCourses();
  }

  Future<void> _addCourse() async {
    final bool? saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => const CourseFormScreen(),
      ),
    );
    if (saved == true && mounted) {
      setState(() {
        _coursesFuture = _loadCourses();
      });
    }
  }

  Future<void> _openCourse(Course course) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => CourseDetailScreen(course: course),
      ),
    );
    if (mounted) {
      setState(() {
        _coursesFuture = _loadCourses();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_showArchived ? 'Archived courses' : 'Courses'),
        actions: [
          IconButton(
            tooltip: _showArchived ? 'Show courses' : 'Show archived courses',
            onPressed: () {
              setState(() {
                _search.clear();
                _showArchived = !_showArchived;
                _coursesFuture = _loadCourses();
              });
            },
            icon: Icon(
              _showArchived ? Icons.school_outlined : Icons.archive_outlined,
            ),
          ),
        ],
      ),
      body: FutureBuilder<List<Course>>(
        future: _coursesFuture,
        builder: (BuildContext context, AsyncSnapshot<List<Course>> snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final List<Course>? courses = snapshot.data;
          if (snapshot.hasError || courses == null) {
            debugPrint('Courses could not be loaded: ${snapshot.error}');
            return ErrorState(
              title: 'Courses could not be loaded.',
              onRetry: _reload,
            );
          }
          final query = _search.text.trim().toLowerCase();
          final matches = courses.where(
            (course) => [
              course.name,
              course.shortName,
              course.code,
              course.instructor,
              course.room,
              course.section,
            ].any((field) => field?.toLowerCase().contains(query) ?? false),
          );
          return RefreshIndicator(
            onRefresh: _reload,
            child: courses.isEmpty
                ? _buildEmpty()
                : ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    children: [
                      LocalSearchField(
                        label: 'Search courses',
                        controller: _search,
                        onChanged: () => setState(() {}),
                      ),
                      const SizedBox(height: 12),
                      if (matches.isEmpty)
                        const ListTile(
                          title: Text('No matching courses'),
                          subtitle: Text('Try a code, teacher or room.'),
                        ),
                      for (final course in matches) _buildCourseCard(course),
                    ],
                  ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _addCourse,
        tooltip: 'Add course',
        child: const Icon(Icons.add),
      ),
    );
  }

  /// Reloads the list. Returns when done, so pull-to-refresh can stop.
  Future<void> _reload() async {
    final Future<List<Course>> next = _loadCourses();
    setState(() {
      _coursesFuture = next;
    });
    try {
      await next;
    } catch (_) {
      // The FutureBuilder shows the error.
    }
  }

  /// The empty list, inside a ListView so pull-to-refresh still works.
  Widget _buildEmpty() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 80),
        EmptyState(
          title: _showArchived ? 'No archived courses' : 'No courses yet',
          message: _showArchived
              ? 'Courses you archive will show here.'
              : 'Tap + to add a course, or import your timetable from '
                    'More → Timetable.',
        ),
      ],
    );
  }

  Widget _buildCourseCard(Course course) {
    final String initial = course.displayName.isEmpty
        ? '?'
        : course.displayName[0].toUpperCase();
    final String code = course.code ?? 'No code';
    final SourceBadge? badge = SourceBadge.forSource(course.source);
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.only(left: 16, right: 8),
        leading: CircleAvatar(
          backgroundColor: Color(course.color),
          child: Text(initial, style: const TextStyle(color: Colors.white)),
        ),
        title: Text(course.displayName),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$code · ${course.creditHours} credits'),
            if (course.instructor?.isNotEmpty ?? false)
              Text(course.instructor!),
            ?badge,
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _openCourse(course),
      ),
    );
  }
}
