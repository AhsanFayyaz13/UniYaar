// Tests the Classroom record view (course Classroom tab and Classroom-only
// class page): coursework status and summary, switching to Materials and
// Announcements, and the details sheet with Open in Classroom.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:uniyaar/models/classroom_item.dart';
import 'package:uniyaar/repositories/classroom_repo.dart';
import 'package:uniyaar/widgets/classroom_items_view.dart';

void main() {
  testWidgets('Shows coursework status, materials and announcements', (
    WidgetTester tester,
  ) async {
    final DateTime past = DateTime.now().subtract(const Duration(days: 3));
    final DateTime later = DateTime.now().add(const Duration(days: 3));
    final _MemoryClassroomRepo repo = _MemoryClassroomRepo([
      ClassroomItem(
        id: 'w1',
        classroomCourseId: 'pdc',
        kind: 'work',
        title: 'Lab 3',
        state: 'RETURNED',
        grade: 18,
        maxPoints: 20,
        dueAt: past.toIso8601String(),
      ),
      ClassroomItem(
        id: 'w2',
        classroomCourseId: 'pdc',
        kind: 'work',
        title: 'Lab 4',
        state: 'CREATED',
        dueAt: past.toIso8601String(),
      ),
      ClassroomItem(
        id: 'w3',
        classroomCourseId: 'pdc',
        kind: 'work',
        title: 'Project proposal',
        dueAt: later.toIso8601String(),
      ),
      const ClassroomItem(
        id: 'm1',
        classroomCourseId: 'pdc',
        kind: 'material',
        title: 'Lecture 5 slides',
        description: 'MPI basics',
        attachments: 'L5.pdf|https://drive.google.com/l5',
        link: 'https://classroom.google.com/m1',
      ),
      const ClassroomItem(
        id: 'a1',
        classroomCourseId: 'pdc',
        kind: 'announcement',
        title: 'Quiz on Monday.',
        description: 'Quiz on Monday.\nBring calculators.',
      ),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ClassroomItemsView(
            classroomCourseIds: const ['pdc'],
            classroomRepo: repo,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Coursework (3)'), findsOneWidget);
    expect(find.text('1 turned in · 1 missing · 1 assigned'), findsOneWidget);
    expect(find.text('Returned 18/20'), findsOneWidget);
    expect(find.text('Missing'), findsOneWidget);
    expect(find.text('Assigned'), findsOneWidget);
    expect(find.text('Lecture 5 slides'), findsNothing);
    await tester.tap(find.byTooltip('Search Classroom'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'LAB 4');
    await tester.pumpAndSettle();
    expect(find.text('Lab 3'), findsNothing);
    expect(find.text('Lab 4'), findsOneWidget);
    await tester.tap(find.byTooltip('Close search'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Materials (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Lecture 5 slides'), findsOneWidget);
    expect(find.textContaining('1 attachment'), findsOneWidget);

    await tester.tap(find.text('Lecture 5 slides'));
    await tester.pumpAndSettle();
    expect(find.text('MPI basics'), findsOneWidget);
    expect(find.text('L5.pdf'), findsOneWidget);
    expect(find.text('Open in Classroom'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10)); // close the sheet
    await tester.pumpAndSettle();

    await tester.tap(find.text('Announcements (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Quiz on Monday.'), findsOneWidget);
  });

  testWidgets('A returned grade on a course page offers Add to Marks', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ClassroomItemsView(
            classroomCourseIds: const ['pdc'],
            classroomRepo: _MemoryClassroomRepo(const [
              ClassroomItem(
                id: 'q2',
                classroomCourseId: 'pdc',
                kind: 'work',
                title: 'Quiz 2',
                state: 'RETURNED',
                grade: 9,
                maxPoints: 10,
              ),
            ]),
            courseId: 7,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quiz 2'));
    await tester.pumpAndSettle();
    expect(find.text('Add 9/10 to Marks'), findsOneWidget);
  });

  testWidgets('Says how to sync when nothing is saved yet', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ClassroomItemsView(
            classroomCourseIds: const ['pdc'],
            classroomRepo: _MemoryClassroomRepo(const []),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Nothing synced from Classroom yet'), findsOne);
  });
}

class _MemoryClassroomRepo extends ClassroomRepo {
  final List<ClassroomItem> items;

  _MemoryClassroomRepo(this.items);

  @override
  Future<List<ClassroomItem>> getItems(String classroomCourseId) async => items
      .where(
        (ClassroomItem item) => item.classroomCourseId == classroomCourseId,
      )
      .toList();
}
