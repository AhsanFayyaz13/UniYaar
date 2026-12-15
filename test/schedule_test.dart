// Tests recurring weekly class occurrences against SPEC §6.6 and §14.

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/schedule.dart';
import 'package:uniyaar/models/attendance_record.dart';
import 'package:uniyaar/models/class_slot.dart';

void main() {
  final DateTime semesterStart = DateTime(2026, 9, 14);
  final DateTime semesterEnd = DateTime(2026, 9, 30);
  final ClassSlot mondaySlot = ClassSlot(
    id: 1,
    courseId: 7,
    weekday: DateTime.monday,
    startTime: '13:45',
    endTime: '14:40',
  );

  test('Creates weekly occurrences within the requested date range', () {
    final List<ClassOccurrence> occurrences = scheduleOccurrences(
      slots: [mondaySlot],
      rangeStart: DateTime(2026, 9, 14),
      rangeEnd: DateTime(2026, 9, 21),
      semesterStart: semesterStart,
      semesterEnd: semesterEnd,
    );

    expect(occurrences, hasLength(2));
    expect(occurrences.first.date, DateTime(2026, 9, 14));
    expect(occurrences.first.startsAt, DateTime(2026, 9, 14, 13, 45));
    expect(occurrences.last.date, DateTime(2026, 9, 21));
  });

  test('Clamps occurrences to the semester and skips days off', () {
    final List<ClassOccurrence> occurrences = scheduleOccurrences(
      slots: [mondaySlot],
      rangeStart: DateTime(2026, 9, 7),
      rangeEnd: DateTime(2026, 10, 5),
      semesterStart: semesterStart,
      semesterEnd: DateTime(2026, 9, 25),
      daysOff: {'2026-09-21'},
    );

    expect(occurrences, hasLength(1));
    expect(occurrences.single.date, DateTime(2026, 9, 14));
  });

  test('Skips a class cancelled for that course, slot and date', () {
    final List<ClassOccurrence> occurrences = scheduleOccurrences(
      slots: [mondaySlot],
      rangeStart: DateTime(2026, 9, 14),
      rangeEnd: DateTime(2026, 9, 21),
      semesterStart: semesterStart,
      semesterEnd: semesterEnd,
      attendance: const [
        AttendanceRecord(
          courseId: 7,
          slotId: 1,
          date: '2026-09-14',
          status: 'cancelled',
        ),
      ],
    );

    expect(occurrences, hasLength(1));
    expect(occurrences.single.date, DateTime(2026, 9, 21));
  });

  test(
    'Can include cancelled classes for Today so students can correct them',
    () {
      final List<ClassOccurrence> occurrences = scheduleOccurrences(
        slots: [mondaySlot],
        rangeStart: DateTime(2026, 9, 14),
        rangeEnd: DateTime(2026, 9, 14),
        semesterStart: semesterStart,
        semesterEnd: semesterEnd,
        attendance: const [
          AttendanceRecord(
            courseId: 7,
            slotId: 1,
            date: '2026-09-14',
            status: 'cancelled',
          ),
        ],
        includeCancelled: true,
      );

      expect(occurrences, hasLength(1));
    },
  );

  test('Selects finished, unmarked non-event classes for Auto-present', () {
    final List<ClassOccurrence> occurrences = scheduleAutoPresentOccurrences(
      slots: [
        mondaySlot,
        const ClassSlot(
          id: 2,
          courseId: 7,
          weekday: DateTime.monday,
          startTime: '12:00',
          endTime: '13:00',
          kind: 'event',
        ),
        const ClassSlot(
          id: 3,
          courseId: 7,
          weekday: DateTime.monday,
          startTime: '15:00',
          endTime: '16:00',
        ),
      ],
      autoPresentSince: DateTime(2026, 9, 14),
      now: DateTime(2026, 9, 14, 14, 40),
      semesterStart: semesterStart,
      semesterEnd: semesterEnd,
    );

    expect(occurrences, hasLength(1));
    expect(occurrences.single.slot.id, 1);
    expect(occurrences.single.endsAt, DateTime(2026, 9, 14, 14, 40));
  });

  test('Skips cancelled classes, days off and dates before Auto-present', () {
    final List<ClassOccurrence> occurrences = scheduleAutoPresentOccurrences(
      slots: [mondaySlot],
      autoPresentSince: DateTime(2026, 9, 21),
      now: DateTime(2026, 9, 28, 17),
      semesterStart: semesterStart,
      semesterEnd: semesterEnd,
      daysOff: {'2026-09-28'},
      attendance: const [
        AttendanceRecord(
          courseId: 7,
          slotId: 1,
          date: '2026-09-21',
          status: 'cancelled',
        ),
      ],
    );

    expect(occurrences, isEmpty);
  });
}
