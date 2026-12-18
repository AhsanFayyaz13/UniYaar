// Tests the Marks tab: default IIUI components, adding marks, current % and letter
// (US-15, SPEC §6.2, §14).

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:uniyaar/models/component.dart';
import 'package:uniyaar/models/grade_row.dart';
import 'package:uniyaar/models/mark.dart';
import 'package:uniyaar/repositories/marks_repo.dart';
import 'package:uniyaar/screens/grades/marks_tab.dart';
import 'package:uniyaar/utils/constants.dart';

void main() {
  testWidgets('A new course gets Sessional 25 · Mid 25 · Final 50', (
    WidgetTester tester,
  ) async {
    final _MemoryMarksRepo repo = _MemoryMarksRepo();
    await tester.pumpWidget(_wrap(repo));
    await tester.pumpAndSettle();

    expect(find.text('Sessional · 25%'), findsOneWidget);
    expect(find.text('Mid · 25%'), findsOneWidget);
    expect(find.text('Final · 50%'), findsOneWidget);
    expect(find.text('No marks yet'), findsWidgets);
  });

  testWidgets('Adding a mark updates the current % and letter', (
    WidgetTester tester,
  ) async {
    final _MemoryMarksRepo repo = _MemoryMarksRepo();
    await tester.pumpWidget(_wrap(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add marks to Mid'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('markTitle')), 'Mid');
    await tester.enterText(find.byKey(const Key('markObtained')), '41');
    await tester.enterText(find.byKey(const Key('markTotal')), '50');
    await tester.tap(find.text('Save marks'));
    await tester.pumpAndSettle();

    // 41/50 = 82% on the only marked component → A.
    expect(repo.marks.single.componentId, repo.components[1].id);
    expect(find.text('Current 82.0%'), findsOneWidget);
    expect(find.text('A'), findsOneWidget);
    expect(find.text('41/50'), findsOneWidget);
  });

  testWidgets('Obtained more than the total is not saved', (
    WidgetTester tester,
  ) async {
    final _MemoryMarksRepo repo = _MemoryMarksRepo();
    await tester.pumpWidget(_wrap(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add marks to Sessional'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('markTitle')), 'Quiz 1');
    await tester.enterText(find.byKey(const Key('markObtained')), '12');
    await tester.enterText(find.byKey(const Key('markTotal')), '10');
    await tester.tap(find.text('Save marks'));
    await tester.pumpAndSettle();

    expect(find.text('More than the total.'), findsOneWidget);
    expect(repo.marks, isEmpty);
  });

  testWidgets('Splitting Sessional shows a warning until weights total 100', (
    WidgetTester tester,
  ) async {
    final _MemoryMarksRepo repo = _MemoryMarksRepo();
    await tester.pumpWidget(_wrap(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Edit Sessional'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('componentName')), 'Quizzes');
    await tester.enterText(find.byKey(const Key('componentWeight')), '10');
    await tester.tap(find.text('Save component'));
    await tester.pumpAndSettle();

    expect(find.text('Quizzes · 10%'), findsOneWidget);
    expect(find.text('Weights add up to 85%, not 100%.'), findsOneWidget);

    await tester.tap(find.text('Component'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('componentName')),
      'Assignments',
    );
    await tester.enterText(find.byKey(const Key('componentWeight')), '15');
    await tester.tap(find.text('Save component'));
    await tester.pumpAndSettle();

    expect(find.text('Assignments · 15%'), findsOneWidget);
    expect(find.textContaining('Weights add up to'), findsNothing);
  });
}

Widget _wrap(MarksRepo repo) {
  return Provider<MarksRepo>.value(
    value: repo,
    child: const MaterialApp(
      home: Scaffold(body: MarksTab(courseId: 7, courseName: 'PDC')),
    ),
  );
}

/// Keeps components and marks in lists instead of SQLite.
class _MemoryMarksRepo extends MarksRepo {
  final List<Component> components = [];
  final List<Mark> marks = [];
  int _nextId = 1;

  @override
  Future<void> ensureDefaultComponents(int courseId) async {
    if (components.isNotEmpty) {
      return;
    }
    int sort = 0;
    for (final DefaultComponent item in iiuiDefaultComponents) {
      components.add(
        Component(
          id: _nextId++,
          courseId: courseId,
          name: item.name,
          weight: item.weight,
          plannedTotal: item.plannedTotal,
          sort: sort++,
        ),
      );
    }
  }

  @override
  Future<List<Component>> getComponents(int courseId) async =>
      List<Component>.of(components);

  @override
  Future<int> saveComponent(Component component) async {
    if (component.id == null) {
      final int id = _nextId++;
      components.add(
        Component(
          id: id,
          courseId: component.courseId,
          name: component.name,
          weight: component.weight,
          plannedTotal: component.plannedTotal,
          sort: component.sort,
        ),
      );
      return id;
    }
    final int index = components.indexWhere(
      (Component c) => c.id == component.id,
    );
    components[index] = component;
    return component.id!;
  }

  @override
  Future<void> deleteComponent(int id) async {
    components.removeWhere((Component c) => c.id == id);
    marks.removeWhere((Mark m) => m.componentId == id);
  }

  @override
  Future<List<Mark>> getMarksForCourse(int courseId) async =>
      List<Mark>.of(marks);

  @override
  Future<int> saveMark(Mark mark) async {
    final int id = mark.id ?? _nextId++;
    marks.removeWhere((Mark m) => m.id == id);
    marks.add(
      Mark(
        id: id,
        componentId: mark.componentId,
        title: mark.title,
        obtained: mark.obtained,
        total: mark.total,
        date: mark.date,
      ),
    );
    return id;
  }

  @override
  Future<void> deleteMark(int id) async {
    marks.removeWhere((Mark m) => m.id == id);
  }

  @override
  Future<List<GradeRow>> getGradeScale() async => [
    for (final GradePresetRow row in iiuiGradeScale)
      GradeRow(
        letter: row.letter,
        minPercent: row.minPercent,
        points: row.points,
      ),
  ];
}
