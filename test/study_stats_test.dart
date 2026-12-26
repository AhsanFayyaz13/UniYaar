// Focus time recovery and attendance breakdowns on the student screens.
import 'package:flutter_test/flutter_test.dart';
import 'package:uniyaar/logic/study_stats.dart';
import 'package:uniyaar/models/attendance_record.dart';

void main() {
  test('Paused time does not count, even after restoring a session', () {
    final start = DateTime(2026, 9, 14, 9);
    final first = FocusRun.start(3, 25, start);
    final paused = first.toggle(start.add(const Duration(minutes: 5)));
    final later = start.add(const Duration(hours: 1));
    final restored = FocusRun.decode(paused.encode());
    expect(restored.left(later), 1200);
    final resumed = restored.toggle(later);
    expect(resumed.left(later.add(const Duration(minutes: 24))), 0);
    expect(resumed.courseId, 3);
  });
  test(
    'Exclude cancellations, keep unclassified records, use slot kind for labs',
    () {
      final records = [
        for (int i = 0; i < 5; i++)
          AttendanceRecord(
            courseId: 1,
            slotId: i,
            date: '2026-09-1${5 - i}',
            status: i == 1
                ? 'cancelled'
                : i == 3
                ? 'absent'
                : 'present',
          ),
      ];
      final stats = studyStats(records, {
        0: 'lab',
        1: 'lecture',
        2: 'lecture',
        3: 'lecture',
      });
      expect(stats.streak, 2);
      expect(stats.counts['Lab']!.held, 1);
      expect(stats.counts['Theory']!.held, 2);
      expect(stats.counts['Other']!.present, 1);
      expect(stats.months['2026-09']!.held, 4);
      expect(stats.afterMiss, 60);
    },
  );
}
