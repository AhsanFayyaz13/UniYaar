// Tests the exam countdown and "Add your marks" rules (US-4b, US-14, SPEC §6.0).

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/exams.dart';
import 'package:uniyaar/models/component.dart';
import 'package:uniyaar/models/task.dart';

Task _exam(String kind, DateTime due, {bool done = false}) {
  return Task(
    id: 1,
    courseId: 1,
    kind: kind,
    title: 'PDC $kind',
    dueAt: due.toIso8601String(),
    done: done,
  );
}

void main() {
  final DateTime now = DateTime(2026, 12, 18, 23);

  test('daysUntil counts calendar days', () {
    expect(daysUntil(now, DateTime(2026, 12, 18, 9)), 0);
    expect(daysUntil(now, DateTime(2026, 12, 19, 9)), 1);
    expect(daysUntil(now, DateTime(2027, 1, 4)), 17);
  });

  test('nextExam picks the nearest upcoming, unfinished exam', () {
    final List<Task> tasks = [
      _exam('final', DateTime(2027, 1, 5, 9)),
      _exam('mid', DateTime(2026, 12, 20, 9)),
      _exam('mid', DateTime(2026, 12, 17, 9)), // already over
      _exam('mid', DateTime(2026, 12, 19, 9), done: true),
      const Task(kind: 'quiz', title: 'Quiz', dueAt: '2026-12-19T09:00:00'),
    ];
    expect(
      nextExam(tasks, now)!.dueAt,
      DateTime(2026, 12, 20, 9).toIso8601String(),
    );
    expect(nextExam(const [], now), isNull);
  });

  test('Finals are expected 16 weeks after the semester starts', () {
    expect(expectedFinalsStart(DateTime(2026, 9, 14)), DateTime(2027, 1, 4));
    expect(hasFinalExam([_exam('mid', now)]), isFalse);
    expect(hasFinalExam([_exam('final', now)]), isTrue);
  });

  test('componentForExam finds Mid or Final by name', () {
    const List<Component> components = [
      Component(id: 1, courseId: 1, name: 'Sessional', weight: 25),
      Component(id: 2, courseId: 1, name: 'Mid', weight: 25),
      Component(id: 3, courseId: 1, name: 'Final exam', weight: 50),
    ];
    expect(componentForExam('mid', components)!.id, 2);
    expect(componentForExam('final', components)!.id, 3);
    expect(componentForExam('mid', const []), isNull);
  });

  test('An exam is over from the day after it', () {
    expect(examIsOver(_exam('mid', DateTime(2026, 12, 17, 9)), now), isTrue);
    expect(examIsOver(_exam('mid', DateTime(2026, 12, 18, 9)), now), isFalse);
  });
}
