// Records the student's response to an after-class notification (SPEC §6.10).
// ignore_for_file: prefer_initializing_formals

import 'dart:convert';

import '../logic/schedule.dart';
import '../repositories/attendance_repo.dart';
import '../utils/constants.dart';

class AttendanceAutomation {
  final AttendanceRepo _attendanceRepo;

  const AttendanceAutomation({required AttendanceRepo attendanceRepo})
    : _attendanceRepo = attendanceRepo;

  /// Saves a notification action without opening the app UI.
  /// For example, action `absent` records source `notification`.
  Future<bool> handleAction({
    required String? actionId,
    required String? payload,
  }) async {
    if (actionId == null) {
      return false;
    }

    final String status = switch (actionId) {
      'present' => 'present',
      'absent' => 'absent',
      'cancelled' => 'cancelled',
      _ => throw ArgumentError.value(
        actionId,
        'actionId',
        'Unknown attendance action.',
      ),
    };
    if (payload == null) {
      throw const FormatException(
        'The attendance notification has no payload.',
      );
    }

    final Object? decoded = jsonDecode(payload);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException(
        'The attendance notification payload is invalid.',
      );
    }
    final Object? courseIdValue = decoded['courseId'];
    final Object? slotIdValue = decoded['slotId'];
    final Object? dateValue = decoded['date'];
    if (courseIdValue is! int || slotIdValue is! int || dateValue is! String) {
      throw const FormatException(
        'The attendance notification payload is incomplete.',
      );
    }
    final DateTime? date = DateTime.tryParse(dateValue);
    if (date == null || calendarDateKey(date) != dateValue) {
      throw const FormatException(
        'The attendance notification date is invalid.',
      );
    }

    await _attendanceRepo.markOccurrence(
      courseId: courseIdValue,
      slotId: slotIdValue,
      date: date,
      status: status,
      source: sourceNotification,
    );
    return true;
  }
}
