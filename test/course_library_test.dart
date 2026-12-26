// Exercise the real database upgrade and course-specific offline library.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uniyaar/db/app_database.dart';
import 'package:uniyaar/repositories/library_repo.dart';
import 'package:uniyaar/repositories/focus_repo.dart';
import 'package:uniyaar/screens/courses/course_library_tab.dart';
import 'package:uniyaar/logic/study_stats.dart';
import 'package:uniyaar/services/library_files.dart';

void main() {
  late Directory temp;
  final repo = LibraryRepo();
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfiNoIsolate;
    temp = Directory.systemTemp.createTempSync('uya_library');
    await databaseFactory.setDatabasesPath(temp.path);
  });
  setUp(() async {
    await AppDatabase.eraseAllData();
    final old = await openDatabase(
      p.join(temp.path, AppDatabase.fileName),
      version: 2,
      onCreate: (db, _) async {
        for (final sql in AppDatabase.createTableStatements) {
          if (!sql.contains('course_materials')) await db.execute(sql);
        }
      },
    );
    for (final name in ['PDC', 'MAD']) {
      await old.insert('courses', {
        'name': name,
        'credit_hours': 3,
        'color': 1,
      });
    }
    await old.close();
    await AppDatabase.instance();
  });
  tearDownAll(() async {
    await AppDatabase.close();
    await temp.delete(recursive: true);
  });
  test(
    'v2 migration keeps courses and notes survive archive and restart',
    () async {
      final db = await AppDatabase.instance();
      expect(await db.getVersion(), 3);
      expect((await db.query('courses')).length, 2);
      await repo.save(
        courseId: 1,
        title: 'Mid',
        category: 'Past papers',
        content: 'MPI',
        semester: 'Fall 2025',
      );
      final first = (await repo.list(1)).single;
      await repo.pin(first, true);
      await repo.save(
        courseId: 1,
        title: 'Lecture',
        category: 'Notes',
        content: 'OpenMP',
        semester: '',
      );
      await db.update(
        'courses',
        {'archived': 1},
        where: 'id = ?',
        whereArgs: [1],
      );
      await AppDatabase.close();
      expect((await repo.list(1)).first.title, 'Mid');
      expect(await repo.list(2), isEmpty);
      await repo.remove(first);
      expect((await repo.list(1)).single.title, 'Lecture');
    },
  );
  test('Offline file remains independent of original, is removed on delete and erase', () async {
    final original = File(p.join(temp.path, 'quiz.pdf'));
    await original.writeAsBytes([1, 2, 3]);
    Future<void> add() async {
      final copy = await LibraryFiles.copy('quiz.pdf', original.openRead());
      await repo.save(
        courseId: 1,
        title: 'Quiz',
        category: 'Quizzes',
        content: '',
        semester: '',
        attachment: copy,
      );
    }

    await add();
    final row = (await repo.list(1)).single;
    final file = await LibraryFiles.file(row.filePath!);
    expect(await file.readAsBytes(), [1, 2, 3]);
    await repo.remove(row);
    expect(await file.exists(), isFalse);
    expect(await original.readAsBytes(), [1, 2, 3]);
    await add();
    final next = await LibraryFiles.file((await repo.list(1)).single.filePath!);
    await original.delete();
    expect(await next.readAsBytes(), [1, 2, 3]);
    await AppDatabase.eraseAllData();
    expect(await next.exists(), isFalse);
  });
  test('Focus time committed only once', () async {
    final focus = FocusRepo();
    final clock = FocusRun.start(1, 25, DateTime(2026, 12, 25, 10));
    await focus.save(clock);
    await focus.finish(clock, DateTime(2026, 12, 25, 11));
    await focus.finish(clock, DateTime(2026, 12, 25, 11));
    expect((await focus.totals())[1], 25);
    expect(await focus.current(), isNull);
  });
  testWidgets('Create a course note, find by body, reopen and edit', (
    tester,
  ) async {
    await tester.pumpWidget(
      Provider<LibraryRepo>.value(
        value: repo,
        child: const MaterialApp(
          home: Scaffold(body: CourseLibraryTab(courseId: 1)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('New note'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('materialTitle')), 'Lecture 1');
    await tester.enterText(
      find.byKey(const Key('materialBody')),
      'Message passing',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'passing');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lecture 1'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('materialTitle')), 'Review');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect((await repo.list(1)).single.title, 'Review');
  });
}
