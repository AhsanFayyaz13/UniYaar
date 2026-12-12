// Checks the rule presets in utils/constants.dart against SPEC §6.0 and §6.3.

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/utils/constants.dart';

void main() {
  test('IIUI grade table matches SPEC §6.3 exactly', () {
    final List<String> letters = [];
    final List<double> mins = [];
    final List<double> points = [];
    for (final GradePresetRow row in iiuiGradeScale) {
      letters.add(row.letter);
      mins.add(row.minPercent);
      points.add(row.points);
    }
    expect(letters, ['A', 'B+', 'B', 'C+', 'C', 'D+', 'D', 'F']);
    expect(mins, [80, 75, 70, 65, 60, 55, 50, 0]);
    expect(points, [4.00, 3.50, 3.00, 2.50, 2.00, 1.50, 1.00, 0.00]);
  });

  test('IIUI default components are Sessional 25 · Mid 25 · Final 50', () {
    double total = 0;
    for (final DefaultComponent c in iiuiDefaultComponents) {
      total += c.weight;
    }
    expect(total, 100);
    expect(iiuiDefaultComponents[1].plannedTotal, 50);
    expect(iiuiDefaultComponents[2].plannedTotal, 100);
  });

  test('Default settings use the IIUI rules (more than 75%, ask mode, 10 min)', () {
    expect(defaultSettings[SettingsKeys.attendanceRule], '0.75');
    expect(defaultSettings[SettingsKeys.attendanceStrict], '1');
    expect(defaultSettings[SettingsKeys.attendanceMode], 'ask');
    expect(defaultSettings[SettingsKeys.reminderMinutes], '10');
    expect(defaultSettings[SettingsKeys.rulesPreset], presetIiui);
  });

  test('Course palette has 8 colours', () {
    expect(coursePalette.length, 8);
  });
}
