// Verifies a new class time is saved from the class-time sheet.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:uniyaar/models/class_slot.dart';
import 'package:uniyaar/repositories/timetable_editor_repo.dart';
import 'package:uniyaar/screens/courses/slot_form_sheet.dart';
import 'package:uniyaar/utils/theme.dart';

void main() {
  testWidgets('Saves a new class time after selecting both times', (
    WidgetTester tester,
  ) async {
    final _FakeTimetableEditorRepo repo = _FakeTimetableEditorRepo();
    await tester.pumpWidget(
      Provider<TimetableEditorRepo>.value(
        value: repo,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Builder(
            builder: (BuildContext context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () {
                    showModalBottomSheet<bool>(
                      context: context,
                      isScrollControlled: true,
                      builder: (BuildContext context) =>
                          const SlotFormSheet(courseId: 1),
                    );
                  },
                  child: const Text('Open class time'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open class time'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start: Choose time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('End: Choose time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save class time'));
    await tester.tap(find.text('Save class time'));
    await tester.pumpAndSettle();

    expect(repo.savedSlot?.courseId, 1);
    expect(repo.savedSlot?.weekday, DateTime.monday);
    expect(repo.savedSlot?.startTime, '09:00');
    expect(repo.savedSlot?.endTime, '10:00');
    expect(find.text('Add class time'), findsNothing);
  });
}

class _FakeTimetableEditorRepo extends TimetableEditorRepo {
  ClassSlot? savedSlot;

  @override
  Future<List<ClassSlot>> getClassSlots({int? courseId}) async => [];

  @override
  Future<int> saveClassSlot(ClassSlot slot) async {
    savedSlot = slot;
    return 1;
  }
}
