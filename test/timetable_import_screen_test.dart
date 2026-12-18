// Verifies the two import flows are available from the timetable import screen.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:uniyaar/models/course.dart';
import 'package:uniyaar/repositories/course_repo.dart';
import 'package:uniyaar/repositories/settings_repo.dart';
import 'package:uniyaar/repositories/timetable_import_repo.dart';
import 'package:uniyaar/screens/timetable/timetable_import_screen.dart';
import 'package:uniyaar/utils/theme.dart';

void main() {
  testWidgets('Offers timetable and exam date-sheet imports', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<CourseRepo>.value(value: _FakeCourseRepo()),
          Provider<SettingsRepo>.value(value: SettingsRepo()),
          Provider<TimetableImportRepo>.value(value: TimetableImportRepo()),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const TimetableImportScreen(),
        ),
      ),
    );

    expect(find.text('Class timetable'), findsOneWidget);
    expect(find.text('Exam date sheet'), findsOneWidget);
  });

  testWidgets('Setup can open the selected import mode directly', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<CourseRepo>.value(value: _FakeCourseRepo()),
          Provider<SettingsRepo>.value(value: SettingsRepo()),
          Provider<TimetableImportRepo>.value(value: TimetableImportRepo()),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const TimetableImportScreen(
            initialMode: TimetableImportMode.exams,
          ),
        ),
      ),
    );

    expect(find.text('Import exam dates'), findsOneWidget);
    expect(find.text('Exam date sheet'), findsOneWidget);
    expect(find.text('Class timetable'), findsNothing);
  });
}

class _FakeCourseRepo extends CourseRepo {
  @override
  Future<List<Course>> getCourses() async => [];
}
