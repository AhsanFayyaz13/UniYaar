// The page of one Google Classroom class, opened from More → Google
// Classroom (useful for "Classroom only" classes with no app course):
// coursework status, materials and announcements (SPEC §6.9 v2).

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/classroom_link.dart';
import '../../repositories/classroom_repo.dart';
import '../../widgets/classroom_items_view.dart';

class ClassroomClassScreen extends StatelessWidget {
  final ClassroomLink link;

  const ClassroomClassScreen({super.key, required this.link});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(link.classroomName)),
      body: ClassroomItemsView(
        classroomCourseIds: [link.classroomCourseId],
        classroomRepo: context.read<ClassroomRepo>(),
      ),
    );
  }
}
