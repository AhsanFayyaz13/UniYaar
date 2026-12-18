// Verifies the two import flows on the import screen, and adding classes
// from another section (BS MISC) with the real IIUI timetable.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:uniyaar/logic/timetable_parser.dart';
import 'package:uniyaar/models/course.dart';
import 'package:uniyaar/repositories/course_repo.dart';
import 'package:uniyaar/repositories/settings_repo.dart';
import 'package:uniyaar/repositories/timetable_import_repo.dart';
import 'package:uniyaar/screens/timetable/timetable_import_screen.dart';
import 'package:uniyaar/services/timetable_import_service.dart';
import 'package:uniyaar/utils/constants.dart';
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

  testWidgets('Adds a BS MISC class next to BSCS F23 C and remembers it', (
    WidgetTester tester,
  ) async {
    final _MemorySettingsRepo settingsRepo = _MemorySettingsRepo();
    final _CapturingImportRepo importRepo = _CapturingImportRepo();

    await _openTimetableReview(tester, settingsRepo, importRepo);
    // Pick the extra section, then the course taken there.
    await _scrollTo(tester, find.text('Add classes from another section'));
    await tester.tap(find.text('Add classes from another section'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('BS MISC'));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.textContaining('CS324'));
    await tester.tap(find.textContaining('CS324'));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.text('Import timetable'));
    await tester.tap(find.text('Import timetable'));
    await tester.pumpAndSettle();

    expect(importRepo.batch, 'BSCS F23 C');
    expect(importRepo.extraClasses, 'BS MISC|CS324');
    // Every weekly CS324 class from the BS MISC row was imported too.
    final Iterable<TimetableSession> coal = importRepo.sessions.where(
      (TimetableSession s) => s.code == 'CS324',
    );
    expect(coal, isNotEmpty);
    expect(coal.every((TimetableSession s) => s.batch == 'BS MISC'), isTrue);

    // The next import ticks the saved extra class again by itself.
    settingsRepo.values[SettingsKeys.importExtraClasses] =
        importRepo.extraClasses!;
    final _CapturingImportRepo secondRepo = _CapturingImportRepo();
    await _openTimetableReview(tester, settingsRepo, secondRepo);
    await _scrollTo(tester, find.text('Import timetable'));
    await tester.tap(find.text('Import timetable'));
    await tester.pumpAndSettle();
    expect(secondRepo.extraClasses, 'BS MISC|CS324');
  });
}

/// Opens the timetable import with the real IIUI file and BSCS F23 C saved.
/// It is pushed from a small page, as in the app, because a successful
/// import closes the screen.
Future<void> _openTimetableReview(
  WidgetTester tester,
  SettingsRepo settingsRepo,
  TimetableImportRepo importRepo,
) async {
  await tester.pumpWidget(
    MultiProvider(
      key: UniqueKey(),
      providers: [
        Provider<CourseRepo>.value(value: _FakeCourseRepo()),
        Provider<SettingsRepo>.value(value: settingsRepo),
        Provider<TimetableImportRepo>.value(value: importRepo),
      ],
      child: MaterialApp(
        theme: buildAppTheme(),
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (BuildContext context) =>
                      const TimetableImportScreen(
                        initialMode: TimetableImportMode.timetable,
                        service: _FixtureImportService(),
                      ),
                ),
              ),
              child: const Text('Open import'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open import'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Class timetable'));
  await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder.first,
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
}

/// Returns the real timetable instead of opening the phone's file picker.
class _FixtureImportService extends TimetableImportService {
  const _FixtureImportService();

  @override
  Future<PickedImportFile?> pickFile() async {
    final Uint8List bytes = File(
      'test/fixtures/iiui_fcit_timetable_fall2026_v2.1.xlsx',
    ).readAsBytesSync();
    return PickedImportFile(name: 'timetable.xlsx', bytes: bytes);
  }
}

class _MemorySettingsRepo extends SettingsRepo {
  final Map<String, String> values = {SettingsKeys.myBatch: 'BSCS F23 C'};

  @override
  Future<String?> getString(String key) async => values[key];
}

class _CapturingImportRepo extends TimetableImportRepo {
  String? batch;
  String? extraClasses;
  List<TimetableSession> sessions = [];

  @override
  Future<void> importTimetable({
    required String batch,
    required List<Course> courses,
    required List<TimetableSession> sessions,
    required List<TimetableOtherItem> events,
    String extraClasses = '',
  }) async {
    this.batch = batch;
    this.sessions = sessions;
    this.extraClasses = extraClasses;
  }
}

class _FakeCourseRepo extends CourseRepo {
  @override
  Future<List<Course>> getCourses() async => [];
}
