// Smoke test for the app shell (Phase 0): the 5 bottom tabs exist and switch.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:uniyaar/models/course.dart';
import 'package:uniyaar/repositories/course_repo.dart';
import 'package:uniyaar/repositories/timetable_editor_repo.dart';
import 'package:uniyaar/screens/home_shell.dart';
import 'package:uniyaar/utils/theme.dart';

void main() {
  testWidgets('Home shell shows the 5 tabs and switches between them', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<CourseRepo>.value(value: _FakeCourseRepo()),
          Provider<TimetableEditorRepo>.value(value: TimetableEditorRepo()),
        ],
        child: MaterialApp(theme: buildAppTheme(), home: const HomeShell()),
      ),
    );

    expect(find.byType(NavigationBar), findsOneWidget);
    for (final String label in [
      'Today',
      'Courses',
      'Tasks',
      'Grades',
      'More',
    ]) {
      expect(find.widgetWithText(NavigationDestination, label), findsOneWidget);
    }

    // Tap Grades: the Grades screen's message becomes visible.
    await tester.tap(find.widgetWithText(NavigationDestination, 'Grades'));
    await tester.pumpAndSettle();
    expect(
      find.text('Your marks, GPA and CGPA will show here.'),
      findsOneWidget,
    );
  });
}

class _FakeCourseRepo extends CourseRepo {
  @override
  Future<List<Course>> getCourses() async => [];
}
