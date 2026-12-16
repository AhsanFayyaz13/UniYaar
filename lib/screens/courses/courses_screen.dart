// Courses tab: lists the student's saved courses and opens manual course forms.

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/course.dart';
import '../../repositories/course_repo.dart';
import '../../utils/constants.dart';
import '../../widgets/empty_state.dart';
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_coursesFuture == null) {
      _courseRepo = Provider.of<CourseRepo>(context, listen: false);
      _coursesFuture = _courseRepo!.getCourses();
    }
  }

  Future<void> _addCourse() async {
    final bool? saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext context) => const CourseFormScreen(),
      ),
    );
    if (saved == true && mounted) {
      setState(() {
        _coursesFuture = _courseRepo!.getCourses();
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
        _coursesFuture = _courseRepo!.getCourses();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Courses'),
        actions: [
          IconButton(
            tooltip: 'Add course',
            onPressed: _addCourse,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: FutureBuilder<List<Course>>(
        future: _coursesFuture,
        builder: (BuildContext context, AsyncSnapshot<List<Course>> snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _buildError(snapshot.error!);
          }
          final List<Course>? courses = snapshot.data;
          if (courses == null) {
            return _buildError(StateError('Courses could not be loaded.'));
          }
          if (courses.isEmpty) {
            return const EmptyState(
              icon: Icons.school_outlined,
              title: 'Courses',
              message: 'Your courses will show here.',
            );
          }
          return ListView.builder(
            itemCount: courses.length,
            itemBuilder: (BuildContext context, int index) {
              final Course course = courses[index];
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Color(course.color),
                    child: Text(
                      course.displayName.isEmpty
                          ? '?'
                          : course.displayName[0].toUpperCase(),
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                  title: Text(course.displayName),
                  subtitle: Text(
                    '${course.code ?? 'No code'} · ${course.creditHours} credits',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        course.source == sourceImport ? 'imported' : 'manual',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                  onTap: () => _openCourse(course),
                ),
              );
            },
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

  Widget _buildError(Object error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Courses could not be loaded.'),
            const SizedBox(height: 8),
            Text('$error', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                setState(() {
                  _coursesFuture = _courseRepo!.getCourses();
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
