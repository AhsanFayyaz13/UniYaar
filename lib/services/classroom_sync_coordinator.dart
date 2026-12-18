// Coordinates on-device Classroom sync, linking, task persistence and reminders.
// ignore_for_file: prefer_initializing_formals

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import '../logic/classroom_mapper.dart';
import '../models/classroom_link.dart';
import '../repositories/classroom_repo.dart';
import '../repositories/course_repo.dart';
import '../repositories/settings_repo.dart';
import '../repositories/task_repo.dart';
import '../services/classroom_service.dart';
import '../services/notification_service.dart';
import '../utils/constants.dart';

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

  /// Connects after a tap, persists active courses and suggests exact matches.
  Future<void> connect() async {
    final ClassroomConnection connection = await _classroomService
        .connectAndLoadCourses();
    await _classroomRepo.refreshCourses(connection.courses);
    await _settingsRepo.saveSettings({
      SettingsKeys.classroomConnected: '1',
      SettingsKeys.classroomEmail: connection.email,
      SettingsKeys.classroomNeedsReconnect: '0',
    });
    await _suggestCourseLinks();
  }

  /// True when this build can connect to Google at all.
  bool get isConfigured => _classroomService.isConfigured;

  /// Remembers that the Google sign-in expired, so Today and Tasks show
  /// a "Reconnect Classroom" banner.
  Future<void> _markNeedsReconnect() async {
    await _settingsRepo.setString(SettingsKeys.classroomNeedsReconnect, '1');
  }

  /// Fetches, maps and commits one complete sync from the explicit Sync action.
  Future<void> syncNow({DateTime? now}) async {
    final DateTime syncedAt = now ?? DateTime.now();
    final List<ClassroomLink> links = await _classroomRepo.getLinkedCourses();
    final ClassroomSyncResult result;
    try {
      result = await _classroomService.syncLinkedCourses(links, now: syncedAt);
    } catch (error) {
      if (classroomProblemFor(error) == ClassroomProblem.signInExpired) {
        await _markNeedsReconnect();
      }
      rethrow;
    }
    await _saveSyncResult(result, syncedAt);
  }

  /// Syncs silently on launch/resume when the saved sync is over 30 minutes old.
  Future<bool> syncIfDue({DateTime? now, bool force = false}) async {
    final DateTime currentTime = now ?? DateTime.now();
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

    final List<ClassroomLink> links = await _classroomRepo.getLinkedCourses();
    if (links.isEmpty) {
      return false;
    }
    final ClassroomSyncResult? result;
    try {
      result = await _classroomService.syncIfAuthorized(
        links,
        now: currentTime,
      );
    } catch (error) {
      if (classroomProblemFor(error) == ClassroomProblem.signInExpired) {
        await _markNeedsReconnect();
      }
      rethrow;
    }
    if (result == null) {
      // Google needs the student to sign in again (e.g. after 7 days in
      // Testing mode, SPEC §10).
      await _markNeedsReconnect();
      return false;
    }
    await _saveSyncResult(result, currentTime);
    return true;
  }

  /// Disconnects Google access, then applies the student's task-retention choice.
  Future<void> disconnect({required bool keepTasks}) async {
    await _classroomService.disconnect();
    await _classroomRepo.disconnectClassroom(keepTasks: keepTasks);
    await _settingsRepo.setString(SettingsKeys.classroomNeedsReconnect, '0');
    try {
      await _notificationService.rescheduleAll();
    } on DatabaseException catch (error) {
      throw ClassroomReminderUpdateException(error);
    } on PlatformException catch (error) {
      throw ClassroomReminderUpdateException(error);
    } on StateError catch (error) {
      throw ClassroomReminderUpdateException(error);
    }
  }

  Future<void> _saveSyncResult(
    ClassroomSyncResult result,
    DateTime syncedAt,
  ) async {
    await _classroomRepo.refreshCourses(result.courses);
    await _suggestCourseLinks();
    await _taskRepo.applyClassroomSync(
      tasks: result.tasks,
      returnedCourseWorkIds: result.returnedCourseWorkIds,
      linkedCourseIds: result.linkedCourseIds,
      submissionStates: result.submissionStates,
      syncedAt: syncedAt,
    );
    await _settingsRepo.saveSettings({
      SettingsKeys.classroomConnected: '1',
      SettingsKeys.classroomEmail: result.email,
      SettingsKeys.classroomNeedsReconnect: '0',
    });
    try {
      await _notificationService.rescheduleAll(now: syncedAt);
    } on DatabaseException catch (error) {
      throw ClassroomReminderUpdateException(error);
    } on PlatformException catch (error) {
      throw ClassroomReminderUpdateException(error);
    } on StateError catch (error) {
      throw ClassroomReminderUpdateException(error);
    }
  }

  Future<void> _suggestCourseLinks() async {
    final List<ClassroomLink> links = await _classroomRepo.getLinks();
    final courses = await _courseRepo.getCourses();
    for (final ClassroomLink link in links) {
      if (link.ignored || link.courseId != null) {
        continue;
      }
      final int? courseId = bestClassroomCourseMatch(link, courses);
      if (courseId != null) {
        await _classroomRepo.linkCourse(link.classroomCourseId, courseId);
      }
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
