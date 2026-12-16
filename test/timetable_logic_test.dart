// Tests pure timetable time and overlap rules from SPEC §3 and §6.7.

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/logic/timetable.dart';
import 'package:uniyaar/models/class_slot.dart';

void main() {
  test('Converts valid HH:mm time to minutes after midnight', () {
    expect(timeToMinutes('13:45'), 825);
  });

  test('Formats local dates as ISO calendar dates', () {
    expect(localDateToIso(DateTime(2026, 9, 14, 8, 30)), '2026-09-14');
  });

  test('Rejects malformed 24-hour times', () {
    expect(() => timeToMinutes('25:00'), throwsFormatException);
    expect(() => timeToMinutes('9:05'), throwsFormatException);
  });

  test('Detects same-day overlaps but allows touching class boundaries', () {
    const ClassSlot first = ClassSlot(
      id: 1,
      courseId: 7,
      weekday: DateTime.monday,
      startTime: '09:00',
      endTime: '10:00',
    );
    const ClassSlot overlapping = ClassSlot(
      id: 2,
      courseId: 8,
      weekday: DateTime.monday,
      startTime: '09:30',
      endTime: '10:30',
    );
    const ClassSlot touching = ClassSlot(
      id: 3,
      courseId: 9,
      weekday: DateTime.monday,
      startTime: '10:00',
      endTime: '11:00',
    );
    const ClassSlot differentDay = ClassSlot(
      id: 4,
      courseId: 9,
      weekday: DateTime.tuesday,
      startTime: '09:30',
      endTime: '10:30',
    );

    expect(classSlotsOverlap(first, overlapping), isTrue);
    expect(classSlotsOverlap(first, touching), isFalse);
    expect(classSlotsOverlap(first, differentDay), isFalse);
    expect(classSlotsOverlap(first, first), isFalse);
  });
}
