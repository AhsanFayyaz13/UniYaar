// Tests the pure profile helpers: suggested semester name, the profile
// summary line and the avatar initials (lib/logic/profile.dart).

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/profile.dart';

void main() {
  group('suggestedSemesterName', () {
    test('July to December is Fall, with the semester number', () {
      expect(
        suggestedSemesterName(DateTime(2026, 12, 18), 7),
        'Fall 2026 · Semester 7',
      );
      expect(
        suggestedSemesterName(DateTime(2026, 7, 1), 1),
        'Fall 2026 · Semester 1',
      );
    });

    test('January to June is Spring; no number when unknown', () {
      expect(suggestedSemesterName(DateTime(2027, 2, 10), null), 'Spring 2027');
      expect(
        suggestedSemesterName(DateTime(2027, 6, 30), 8),
        'Spring 2027 · Semester 8',
      );
    });
  });

  group('profileSummary', () {
    test('joins the filled-in parts', () {
      expect(
        profileSummary(degree: 'BSCS', semester: '7', batch: 'BSCS F23 C'),
        'BSCS · Semester 7 · BSCS F23 C',
      );
    });

    test('leaves out empty parts', () {
      expect(
        profileSummary(degree: ' ', semester: '3', batch: ''),
        'Semester 3',
      );
      expect(profileSummary(degree: '', semester: '', batch: ''), '');
    });
  });

  group('initialsFor', () {
    test('takes the first letter of up to two words', () {
      expect(initialsFor('Ahsan Fayyaz'), 'AF');
      expect(initialsFor('  muhammad  ahsan fayyaz '), 'MA');
      expect(initialsFor('ahsan'), 'A');
      expect(initialsFor(''), '');
    });
  });
}
