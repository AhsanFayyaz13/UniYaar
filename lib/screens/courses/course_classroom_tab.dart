// Classroom tab in Course detail (SPEC §6.9 v2): the Classroom record of the
// Classroom classes linked to this course (coursework status, materials,
// announcements). Shows how to link one when there is none.

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/classroom_link.dart';
import '../../repositories/classroom_repo.dart';
import '../../widgets/classroom_items_view.dart';
import '../../widgets/empty_state.dart';

class CourseClassroomTab extends StatefulWidget {
  final int courseId;

  const CourseClassroomTab({super.key, required this.courseId});

  @override
  State<CourseClassroomTab> createState() => _CourseClassroomTabState();
}

class _CourseClassroomTabState extends State<CourseClassroomTab> {
  ClassroomRepo? _repo;
  Future<List<ClassroomLink>>? _linksFuture;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_linksFuture == null) {
      _repo = Provider.of<ClassroomRepo>(context, listen: false);
      _linksFuture = _repo!.getLinksForCourse(widget.courseId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<ClassroomLink>>(
      future: _linksFuture,
      builder:
          (BuildContext context, AsyncSnapshot<List<ClassroomLink>> snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final List<ClassroomLink> links = snapshot.data ?? [];
            if (snapshot.hasError || links.isEmpty) {
              if (snapshot.hasError) {
                debugPrint('Could not load Classroom links: ${snapshot.error}');
              }
              return const EmptyState(
                title: 'Not linked to Google Classroom',
                message:
                    'Link this course in More → Google Classroom → Choose courses '
                    'to see its coursework, materials and announcements here.',
              );
            }
            return ClassroomItemsView(
              classroomCourseIds: [
                for (final ClassroomLink link in links) link.classroomCourseId,
              ],
              classroomRepo: _repo!,
              courseId: widget.courseId,
            );
          },
    );
  }
}
