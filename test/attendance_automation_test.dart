// Tests attendance notification actions use the correct saved mark.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:uniyaar/models/attendance_record.dart';
import 'package:uniyaar/repositories/attendance_repo.dart';
import 'package:uniyaar/repositories/settings_repo.dart';
import 'package:uniyaar/services/attendance_automation.dart';
import 'package:uniyaar/utils/constants.dart';

void main() {
  test(
    'Maps notification action and payload to a notification-sourced mark',
    () async {
      final _MemoryAttendanceRepo repo = _MemoryAttendanceRepo();
      final AttendanceAutomation automation = AttendanceAutomation(
        attendanceRepo: repo,
      );

      final bool handled = await automation.handleAction(
        actionId: 'absent',
        payload: jsonEncode({
          'courseId': 7,
          'slotId': 12,
          'date': '2026-12-14',
        }),
      );

      expect(handled, isTrue);
      expect(repo.saved?.courseId, 7);
      expect(repo.saved?.slotId, 12);
      expect(repo.saved?.date, '2026-12-14');
      expect(repo.saved?.status, 'absent');
      expect(repo.saved?.source, sourceNotification);
    },
  );

  test(
    'Ignores regular notification taps and rejects malformed action data',
    () async {
      final AttendanceAutomation automation = AttendanceAutomation(
        attendanceRepo: _MemoryAttendanceRepo(),
      );
      expect(
        await automation.handleAction(actionId: null, payload: null),
        isFalse,
      );

      await expectLater(
        automation.handleAction(actionId: 'unknown', payload: '{}'),
        throwsArgumentError,
      );
      await expectLater(
        automation.handleAction(actionId: 'present', payload: 'not-json'),
        throwsFormatException,
      );
    },
  );
}

class _MemoryAttendanceRepo extends AttendanceRepo {
  _MemoryAttendanceRepo() : super(settingsRepo: SettingsRepo());

  AttendanceRecord? saved;

  @override
  Future<void> markOccurrence({
    required int courseId,
    required int slotId,
    required DateTime date,
    required String status,
    String source = sourceManual,
  }) async {
    saved = AttendanceRecord(
      courseId: courseId,
      slotId: slotId,
      date:
          '${date.year.toString().padLeft(4, '0')}-'
          '${date.month.toString().padLeft(2, '0')}-'
          '${date.day.toString().padLeft(2, '0')}',
      status: status,
      source: source,
    );
  }
}
