// Tests the Today and Tasks time labels (lib/logic/time_labels.dart).

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/time_labels.dart';

void main() {
  group('countdownLabel', () {
    test('rounds up to the next minute', () {
      expect(
        countdownLabel(const Duration(minutes: 12, seconds: 20)),
        'in 13 min',
      );
      expect(countdownLabel(const Duration(seconds: 30)), 'in 1 min');
    });

    test('shows hours and minutes from one hour on', () {
      expect(countdownLabel(const Duration(minutes: 60)), 'in 1 h');
      expect(countdownLabel(const Duration(minutes: 80)), 'in 1 h 20 min');
    });

    test('says Now once the class has started', () {
      expect(countdownLabel(Duration.zero), 'Now');
      expect(countdownLabel(const Duration(minutes: -5)), 'Now');
    });
  });

  group('dueLabel', () {
    // Friday 18 Dec 2026, 10:00.
    final DateTime now = DateTime(2026, 12, 18, 10);

    test('marks past deadlines as overdue', () {
      final DueLabel label = dueLabel(DateTime(2026, 12, 18, 9), now);
      expect(label.text, 'Overdue');
      expect(label.urgency, DueUrgency.overdue);
    });

    test('counts minutes in the last hour', () {
      final DueLabel label = dueLabel(DateTime(2026, 12, 18, 10, 45), now);
      expect(label.text, 'Due in 45 min');
      expect(label.urgency, DueUrgency.soon);
    });

    test('uses today and tomorrow with the time', () {
      expect(
        dueLabel(DateTime(2026, 12, 18, 23, 59), now).text,
        'Due today 23:59',
      );
      final DueLabel tomorrow = dueLabel(DateTime(2026, 12, 19, 23, 59), now);
      expect(tomorrow.text, 'Due tomorrow 23:59');
      expect(tomorrow.urgency, DueUrgency.soon);
    });

    test('uses the weekday within a week, then the date', () {
      final DueLabel tuesday = dueLabel(DateTime(2026, 12, 22, 9), now);
      expect(tuesday.text, 'Due Tue 09:00');
      expect(tuesday.urgency, DueUrgency.later);
      expect(dueLabel(DateTime(2026, 12, 28, 9), now).text, 'Due 28 Dec');
    });
  });

  group('nextDueLabel', () {
    final DateTime now = DateTime(2026, 12, 18, 22);

    test('counts calendar days, not 24-hour blocks', () {
      expect(
        nextDueLabel(DateTime(2026, 12, 23, 9), now),
        'Next due in 5 days',
      );
    });

    test('says today with the time, and tomorrow', () {
      expect(
        nextDueLabel(DateTime(2026, 12, 18, 23, 30), now),
        'Next due today at 23:30',
      );
      // Only 3 hours away, but it is the next calendar day.
      expect(nextDueLabel(DateTime(2026, 12, 19, 1), now), 'Next due tomorrow');
    });

    test('works across the new year', () {
      expect(nextDueLabel(DateTime(2027, 1, 2, 9), now), 'Next due in 15 days');
    });
  });
}
