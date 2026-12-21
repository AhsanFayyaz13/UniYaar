// Coordinates on-device Classroom sync for one or more Google accounts:
// connecting, choosing this semester's courses, saving tasks and Classroom
// items, and rescheduling reminders (SPEC §6.9, schema v2).
// ignore_for_file: prefer_initializing_formals

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import '../logic/classroom_mapper.dart';
import '../models/classroom_item.dart';
import '../models/classroom_link.dart';
import '../models/course.dart';
import '../models/task.dart';
import '../repositories/classroom_repo.dart';
import '../repositories/course_repo.dart';
import '../repositories/settings_repo.dart';
import '../repositories/task_repo.dart';
import '../services/classroom_service.dart';
import '../services/notification_service.dart';
import '../utils/constants.dart';

/// One row in "Which of these are your courses this semester?".
class ClassroomCourseChoice {
  final ClassroomLink link;

  /// Ticked when the list opens.
  final bool chosen;

  /// The app course it will be linked to (null = Classroom only).
  final int? courseId;

  const ClassroomCourseChoice({
    required this.link,
    required this.chosen,
    required this.courseId,
  });
}

/// What happened to each account in one sync.
class ClassroomSyncReport {
  /// Accounts Google wants the student to reconnect.
  final Set<String> expiredAccounts;

  /// Accounts that failed for another reason (e.g. blocked by the university).
  final Map<String, Object> accountErrors;

  const ClassroomSyncReport({
    this.expiredAccounts = const {},
    this.accountErrors = const {},
  });
}

class ClassroomSyncCoordinator {
  final ClassroomService _classroomService;
  final ClassroomRepo _classroomRepo;
  final CourseRepo _courseRepo;
  final SettingsRepo _settingsRepo;
  final TaskRepo _taskRepo;
  final NotificationService _notificationService;

  const ClassroomSyncCoordinator({
    required ClassroomService classroomService,
    required ClassroomRepo classroomRepo,
    required CourseRepo courseRepo,
    required SettingsRepo settingsRepo,
    required TaskRepo taskRepo,
    required NotificationService notificationService,
  }) : _classroomService = classroomService,
       _classroomRepo = classroomRepo,
       _courseRepo = courseRepo,
       _settingsRepo = settingsRepo,
       _taskRepo = taskRepo,
       _notificationService = notificationService;

  /// True when this build can connect to Google at all.
  bool get isConfigured => _classroomService.isConfigured;

  /// The connected Google accounts, in the order they were added.
  Future<List<String>> getAccounts() async {
    return splitAccounts(
      await _settingsRepo.getString(SettingsKeys.classroomAccounts),
    );
  }

  /// The accounts that need the student to tap Reconnect.
  Future<Set<String>> getExpiredAccounts() async {
    return splitAccounts(
      await _settingsRepo.getString(SettingsKeys.classroomExpiredAccounts),
    ).toSet();
  }

  /// Connects a Google account after a tap (Connect, or Add another account)
  /// and saves its classes unticked. Returns the account's email, so the
  /// screen can ask which classes are this semester's.
  Future<String> connectAccount() async {
    final ClassroomConnection connection = await _classroomService
        .connectAccount();
    await _saveConnection(connection);
    return connection.email;
  }

  /// Asks Google again for one account after the student taps Reconnect,
  /// then syncs.
  Future<ClassroomSyncReport> reconnectAccount(String email) async {
    final ClassroomConnection connection = await _classroomService
        .reconnectAccount(email);
    await _saveConnection(connection);
    return syncNow();
  }

  Future<void> _saveConnection(ClassroomConnection connection) async {
    await _classroomRepo.refreshCourses(connection.courses);
    final List<String> accounts = await getAccounts();
    if (!accounts.contains(connection.email)) {
      accounts.add(connection.email);
    }
    final Set<String> expired = await getExpiredAccounts();
    expired.remove(connection.email);
    await _settingsRepo.saveSettings({
      SettingsKeys.classroomConnected: '1',
      SettingsKeys.classroomEmail: accounts.first,
      SettingsKeys.classroomAccounts: joinAccounts(accounts),
    });
    await _saveExpired(expired);
  }

  /// The rows for "Which of these are your courses this semester?".
  /// The first time (nothing ticked yet), classes that match an app course
  /// from the timetable are ticked for the student.
  Future<List<ClassroomCourseChoice>> getCourseChoices(String email) async {
    final List<ClassroomLink> links = await _classroomRepo.getLinksForAccount(
      email,
    );
    final List<Course> courses = await _courseRepo.getCourses();
    final bool firstTime = links.every((ClassroomLink link) => link.ignored);
    final List<ClassroomCourseChoice> choices = [];
    for (final ClassroomLink link in links) {
      final int? match =
          link.courseId ?? bestClassroomCourseMatch(link, courses);
      final bool chosen = firstTime ? match != null : !link.ignored;
      choices.add(
        ClassroomCourseChoice(link: link, chosen: chosen, courseId: match),
      );
    }
    return choices;
  }

  /// Saves the ticked classes of one account, then syncs them. The choices
  /// are saved even if the sync fails (e.g. offline).
  Future<ClassroomSyncReport> saveCourseChoices(
    String email,
    Map<String, int?> chosen,
  ) async {
    await _classroomRepo.saveCourseChoices(email, chosen);
    return syncNow();
  }

  /// Syncs every account from the explicit Sync action.
  Future<ClassroomSyncReport> syncNow({DateTime? now}) async {
    return _syncAccounts(now ?? DateTime.now());
  }

  /// Syncs silently on launch/resume when the saved sync is over 30 minutes
  /// old. Returns true when at least one account was synced.
  Future<bool> syncIfDue({DateTime? now, bool force = false}) async {
    final DateTime currentTime = now ?? DateTime.now();
    // A build without the Google client ID can't sync: skip quietly
    // instead of showing an error on every launch.
    if (!isConfigured) {
      return false;
    }
    if (!await _settingsRepo.getBool(SettingsKeys.classroomConnected)) {
      return false;
    }

    final String? lastSyncValue = await _settingsRepo.getString(
      SettingsKeys.classroomLastSync,
    );
    if (lastSyncValue != null) {
      final DateTime? lastSync = DateTime.tryParse(lastSyncValue);
      if (lastSync == null) {
        throw StateError('The saved Classroom sync time is invalid.');
      }
      if (!force &&
          currentTime.isBefore(lastSync.add(const Duration(minutes: 30)))) {
        return false;
      }
    }

    final ClassroomSyncReport report = await _syncAccounts(currentTime);
    final int accounts = (await getAccounts()).length;
    return report.expiredAccounts.length + report.accountErrors.length <
        accounts;
  }

  /// Syncs each account silently. An account Google wants reconnected, or one
  /// that fails (e.g. blocked), doesn't stop the others. Being offline stops
  /// the whole sync and keeps everything saved as it was.
  Future<ClassroomSyncReport> _syncAccounts(DateTime syncedAt) async {
    final List<String> accounts = await getAccounts();
    final List<ClassroomSyncResult> results = [];
    final Set<String> expired = {};
    final Map<String, Object> errors = {};

    for (final String email in accounts) {
      final List<ClassroomLink> links = await _classroomRepo.getChosenLinks(
        email,
      );
      ClassroomSyncResult? result;
      try {
        result = await _classroomService.syncAccount(
          email,
          links,
          now: syncedAt,
        );
      } catch (error) {
        final ClassroomProblem problem = classroomProblemFor(error);
        if (problem == ClassroomProblem.offline) {
          rethrow;
        }
        if (problem == ClassroomProblem.signInExpired) {
          expired.add(email);
        } else {
          errors[email] = error;
        }
        continue;
      }
      if (result == null) {
        // Google needs the student (e.g. after 7 days in Testing mode).
        expired.add(email);
      } else {
        results.add(result);
      }
    }

    await _saveExpired(expired);
    if (results.isEmpty && errors.isNotEmpty) {
      throw errors.values.first;
    }
    if (results.isNotEmpty) {
      await _saveSyncResults(results, syncedAt);
    }
    return ClassroomSyncReport(expiredAccounts: expired, accountErrors: errors);
  }

  Future<void> _saveExpired(Set<String> expired) async {
    await _settingsRepo.saveSettings({
      SettingsKeys.classroomExpiredAccounts: joinAccounts(expired.toList()),
      SettingsKeys.classroomNeedsReconnect: expired.isEmpty ? '0' : '1',
    });
  }

  /// Disconnects one account and applies "Keep imported tasks?".
  Future<void> disconnectAccount(
    String email, {
    required bool keepTasks,
  }) async {
    final List<String> remaining = await getAccounts()
      ..remove(email);
    await _classroomService.forgetAccount(lastAccount: remaining.isEmpty);
    await _classroomRepo.disconnectAccount(
      email,
      keepTasks: keepTasks,
      remainingAccounts: remaining,
    );
    final Set<String> expired = await getExpiredAccounts()
      ..remove(email);
    await _saveExpired(expired);
    await _rescheduleReminders(DateTime.now());
  }

  Future<void> _saveSyncResults(
    List<ClassroomSyncResult> results,
    DateTime syncedAt,
  ) async {
    final List<Task> tasks = [];
    final Set<String> returnedIds = {};
    final Map<String, String> states = {};
    final Set<int> linkedCourseIds = {};
    final Set<String> staleIds = {};

    for (final ClassroomSyncResult result in results) {
      await _classroomRepo.refreshCourses(result.courses);
      tasks.addAll(result.tasks);
      returnedIds.addAll(result.returnedCourseWorkIds);
      states.addAll(result.submissionStates);
      linkedCourseIds.addAll(result.linkedCourseIds);
      // Coursework saved last time but gone now was deleted by the teacher.
      for (final MapEntry<String, List<ClassroomItem>> entry
          in result.workItems.entries) {
        final Set<String> saved = await _classroomRepo.getItemIds(
          entry.key,
          'work',
        );
        final Set<String> current = entry.value
            .map((ClassroomItem item) => item.id)
            .toSet();
        staleIds.addAll(saved.difference(current));
      }
    }

    await _taskRepo.applyClassroomSync(
      tasks: tasks,
      returnedCourseWorkIds: returnedIds,
      linkedCourseIds: linkedCourseIds,
      submissionStates: states,
      syncedAt: syncedAt,
      staleCourseWorkIds: staleIds,
    );
    for (final ClassroomSyncResult result in results) {
      for (final MapEntry<String, List<ClassroomItem>> entry
          in result.workItems.entries) {
        await _classroomRepo.saveItems(entry.key, 'work', entry.value);
      }
      for (final MapEntry<String, List<ClassroomItem>> entry
          in result.materialItems.entries) {
        await _classroomRepo.saveItems(entry.key, 'material', entry.value);
      }
      for (final MapEntry<String, List<ClassroomItem>> entry
          in result.announcementItems.entries) {
        await _classroomRepo.saveItems(entry.key, 'announcement', entry.value);
      }
    }
    await _settingsRepo.setString(SettingsKeys.classroomConnected, '1');
    await _rescheduleReminders(syncedAt);
  }

  Future<void> _rescheduleReminders(DateTime now) async {
    try {
      await _notificationService.rescheduleAll(now: now);
    } on DatabaseException catch (error) {
      throw ClassroomReminderUpdateException(error);
    } on PlatformException catch (error) {
      throw ClassroomReminderUpdateException(error);
    } on StateError catch (error) {
      throw ClassroomReminderUpdateException(error);
    }
  }
}

class ClassroomReminderUpdateException implements Exception {
  final Object cause;

  const ClassroomReminderUpdateException(this.cause);

  @override
  String toString() =>
      'Classroom data was synced, but task reminders could not be updated: '
      '$cause';
}
