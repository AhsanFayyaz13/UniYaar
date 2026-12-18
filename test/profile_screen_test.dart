// Tests the optional student profile (About you): the program is filled in
// from the imported batch, and saving stores the fields on the phone.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:uniyaar/repositories/settings_repo.dart';
import 'package:uniyaar/screens/settings/profile_screen.dart';
import 'package:uniyaar/utils/constants.dart';

void main() {
  testWidgets('About you fills the batch and saves the profile', (
    WidgetTester tester,
  ) async {
    final _MemorySettingsRepo repo = _MemorySettingsRepo({
      SettingsKeys.myBatch: 'BSCS F23 C',
    });
    await tester.pumpWidget(
      Provider<SettingsRepo>.value(
        value: repo,
        child: MaterialApp(
          home: Builder(
            builder: (BuildContext context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (BuildContext context) => const ProfileScreen(),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    // University defaults to IIUI; program comes from the imported batch.
    expect(find.text('IIUI'), findsOneWidget);
    expect(find.text('BSCS F23 C'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('profileName')), ' Ahsan ');
    await tester.enterText(find.byKey(const Key('profileRegNo')), '4279');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(repo.values[SettingsKeys.studentName], 'Ahsan');
    expect(repo.values[SettingsKeys.studentProgram], 'BSCS F23 C');
    expect(repo.values[SettingsKeys.studentRegNo], '4279');
    expect(find.text('Open'), findsOneWidget); // screen closed
  });
}

class _MemorySettingsRepo extends SettingsRepo {
  final Map<String, String> values;

  _MemorySettingsRepo(this.values);

  @override
  Future<Map<String, String>> getAll() async => Map<String, String>.of(values);

  @override
  Future<void> saveSettings(Map<String, String> newValues) async {
    values.addAll(newValues);
  }
}
