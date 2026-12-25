// Tests What do I need?, the Grades tab (GPA, CGPA, W/I, probation notice) and
// the grading scale editor (US-15, SPEC §6.2–6.3, §12, §14).

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:uniyaar/logic/gpa.dart';
import 'package:uniyaar/models/component.dart';
import 'package:uniyaar/models/course.dart';
import 'package:uniyaar/models/grade_row.dart';
import 'package:uniyaar/models/mark.dart';
import 'package:uniyaar/models/prev_semester.dart';
import 'package:uniyaar/repositories/course_repo.dart';
import 'package:uniyaar/repositories/marks_repo.dart';
import 'package:uniyaar/screens/grades/grades_screen.dart';
import 'package:uniyaar/screens/grades/what_do_i_need_screen.dart';
import 'package:uniyaar/screens/settings/grading_scale_screen.dart';
import 'package:uniyaar/utils/constants.dart';

final List<GradeRow> _iiuiScale = [
  for (final GradePresetRow row in iiuiGradeScale)
    GradeRow(
      letter: row.letter,
      minPercent: row.minPercent,
      points: row.points,
    ),
];

// PDC from SPEC §6.2: 32.75 earned from 50 marked, Final (out of 100) left.
const List<Component> _pdcComponents = [
  Component(id: 1, courseId: 1, name: 'Quizzes', weight: 15, sort: 0),
  Component(id: 2, courseId: 1, name: 'Assignments', weight: 10, sort: 1),
  Component(
    id: 3,
    courseId: 1,
    name: 'Mid',
    weight: 25,
    plannedTotal: 50,
    sort: 2,
  ),
  Component(
    id: 4,
    courseId: 1,
    name: 'Final',
    weight: 50,
    plannedTotal: 100,
    sort: 3,
  ),
];
const List<Mark> _pdcMarks = [
  Mark(id: 1, componentId: 1, title: 'Quiz 1', obtained: 6, total: 10),
  Mark(id: 2, componentId: 1, title: 'Quiz 2', obtained: 8, total: 10),
  Mark(id: 3, componentId: 2, title: 'Assignment', obtained: 18, total: 20),
  Mark(id: 4, componentId: 3, title: 'Mid', obtained: 26.5, total: 50),
];

void main() {
  testWidgets('What do I need? shows the PDC marks for the Final', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: WhatDoINeedScreen(
          courseName: 'PDC',
          components: _pdcComponents,
          marks: _pdcMarks,
          scale: _iiuiScale,
        ),
      ),
    );

    expect(find.text('Current 65.5% (C+)'), findsOneWidget);
    expect(find.text('95/100 (94.5%)'), findsOneWidget); // A
    expect(find.text('85/100 (84.5%)'), findsOneWidget); // B+
    expect(find.text('75/100 (74.5%)'), findsOneWidget); // B
    expect(find.text('55/100 (54.5%)'), findsOneWidget); // C
    expect(find.text('To pass (D)'), findsOneWidget);
    expect(find.text('35/100 (34.5%)'), findsOneWidget); // D
    expect(find.text(whatDoINeedFooter), findsOneWidget);
  });

  testWidgets('Grades shows GPA without W, CGPA and the probation notice', (
    WidgetTester tester,
  ) async {
    final _MemoryMarksRepo marksRepo = _MemoryMarksRepo(
      prevSemesters: [
        const PrevSemester(
          id: 1,
          name: 'Transcript',
          gpa: 1.5,
          creditHours: 36,
        ),
      ],
    );
    final _MemoryCourseRepo courseRepo = _MemoryCourseRepo([
      const Course(id: 1, name: 'PDC', creditHours: 3, color: 0xff1565c0),
      const Course(
        id: 2,
        name: 'MAD',
        creditHours: 4,
        color: 0xff2e7d32,
        actualGrade: 'A',
      ),
      const Course(
        id: 3,
        name: 'OS',
        creditHours: 3,
        color: 0xffc62828,
        actualGrade: 'W',
      ),
    ]);
    await tester.pumpWidget(_wrap(marksRepo, courseRepo, const GradesScreen()));
    await tester.pumpAndSettle();

    // Projected GPA: (2.5 × 3 + 4 × 4) / 7 = 3.36 (OS has W, left out).
    expect(find.text('3.36'), findsOneWidget);
    // Actual GPA: only MAD (A) → 4.00.
    expect(find.text('4.00'), findsOneWidget);
    // CGPA: (1.5 × 36 + 23.5) / 43 = 1.80.
    expect(find.text('1.80'), findsOneWidget);
    expect(
      find.text(probationNotice(ProbationLevel.probation, 77.5 / 43)),
      findsOneWidget,
    );
    expect(find.text('65.5% · projected · 3 cr'), findsOneWidget);
    expect(find.text('Actual grade W · not in GPA · 3 cr'), findsOneWidget);
  });

  testWidgets('GPA preview updates and resets without storing grades', (
    tester,
  ) async {
    final marks = _MemoryMarksRepo();
    final courses = _MemoryCourseRepo([
      const Course(id: 1, name: 'PDC', creditHours: 3, color: 0xff1565c0),
    ]);
    await tester.pumpWidget(_wrap(marks, courses, const GradesScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('What if?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A'));
    await tester.pumpAndSettle();
    expect(find.text('GPA 4.00'), findsOneWidget);
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(find.text('GPA 4.00'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(marks.actualGrades, isEmpty);
  });

  testWidgets('The edit button on a course saves its actual grade', (
    WidgetTester tester,
  ) async {
    final _MemoryMarksRepo marksRepo = _MemoryMarksRepo();
    final _MemoryCourseRepo courseRepo = _MemoryCourseRepo([
      const Course(id: 1, name: 'PDC', creditHours: 3, color: 0xff1565c0),
    ]);
    await tester.pumpWidget(_wrap(marksRepo, courseRepo, const GradesScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Set actual grade'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('I: incomplete (not in GPA)'));
    await tester.pumpAndSettle();

    expect(marksRepo.actualGrades[1], 'I');
  });

  testWidgets(
    'Grading scale editor saves a changed row and blocks duplicates',
    (WidgetTester tester) async {
      final _MemoryMarksRepo marksRepo = _MemoryMarksRepo();
      await tester.pumpWidget(
        _wrap(
          marksRepo,
          _MemoryCourseRepo(const []),
          Builder(
            builder: (BuildContext context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (BuildContext context) => const GradingScaleScreen(),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text(iiuiPresetName), findsOneWidget);

      // A duplicate letter is not saved.
      await tester.enterText(find.byKey(const Key('scaleLetter1')), 'A');
      await tester.pump();
      await tester.scrollUntilVisible(
        find.text('Save scale'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      // Bring the whole button on screen, not just its top edge.
      await tester.ensureVisible(find.text('Save scale'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save scale'));
      await tester.pump();
      expect(find.text('A is in the table twice.'), findsOneWidget);
      expect(marksRepo.savedScale, isNull);

      // Fix it, change A to start at 85%, and save.
      await tester.scrollUntilVisible(
        find.byKey(const Key('scaleMin0')),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(find.byKey(const Key('scaleLetter1')), 'B+');
      await tester.enterText(find.byKey(const Key('scaleMin0')), '85');
      await tester.pump();
      // The preset card at the top now says Custom.
      await tester.scrollUntilVisible(
        find.text('Custom'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Custom'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Save scale'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      // Wait for the earlier "twice" SnackBar to close, so it doesn't cover
      // the button, then bring the whole button on screen.
      await tester.pumpAndSettle(const Duration(seconds: 5));
      await tester.ensureVisible(find.text('Save scale'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save scale'));
      await tester.pumpAndSettle();

      expect(marksRepo.savedScale!.first.letter, 'A');
      expect(marksRepo.savedScale!.first.minPercent, 85);
      expect(marksRepo.savedScale!.length, 8);
    },
  );
}

Widget _wrap(MarksRepo marksRepo, CourseRepo courseRepo, Widget home) {
  return MultiProvider(
    providers: [
      Provider<MarksRepo>.value(value: marksRepo),
      Provider<CourseRepo>.value(value: courseRepo),
    ],
    child: MaterialApp(home: Scaffold(body: home)),
  );
}

class _MemoryCourseRepo extends CourseRepo {
  final List<Course> courses;

  _MemoryCourseRepo(this.courses);

  @override
  Future<List<Course>> getCourses() async => courses;
}

/// Gives course 1 the PDC marks and keeps everything else in memory.
class _MemoryMarksRepo extends MarksRepo {
  final List<PrevSemester> prevSemesters;
  final Map<int, String?> actualGrades = {};
  List<GradeRow>? savedScale;

  _MemoryMarksRepo({this.prevSemesters = const []});

  @override
  Future<List<Component>> getComponents(int courseId) async =>
      courseId == 1 ? _pdcComponents : const [];

  @override
  Future<List<Mark>> getMarksForCourse(int courseId) async =>
      courseId == 1 ? _pdcMarks : const [];

  @override
  Future<List<GradeRow>> getGradeScale() async => _iiuiScale;

  @override
  Future<List<PrevSemester>> getPrevSemesters() async => prevSemesters;

  @override
  Future<void> setActualGrade(int courseId, String? grade) async {
    actualGrades[courseId] = grade;
  }

  @override
  Future<void> saveGradeScale(List<GradeRow> rows) async {
    savedScale = rows;
  }
}
