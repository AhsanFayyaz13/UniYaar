// Schedules class, attendance and bus reminders and owns notification plugin use.
// ignore_for_file: prefer_initializing_formals

import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

import '../logic/attendance_prompts.dart';
import '../logic/bus_schedule.dart';
import '../logic/class_reminders.dart';
import '../logic/schedule.dart';
import '../logic/task_reminders.dart';
import '../models/attendance_record.dart';
import '../models/course.dart';
import '../repositories/attendance_repo.dart';
import '../repositories/settings_repo.dart';
import '../repositories/task_repo.dart';
import '../repositories/timetable_repo.dart';
import '../utils/constants.dart';
import 'attendance_automation.dart';
import 'bus_schedule_service.dart';

class NotificationService {
  static const int _classReminderStartId = 1000000;
  static const int _classReminderEndId = 2000000;
  static const int _taskReminderStartId = 2000000;
  static const int _taskReminderEndId = 3000000;
  static const int _attendancePromptStartId = 5000000;
  static const int _attendancePromptEndId = 6000000;
  static const int _busIdStart = 6000000;
  static const int _busIdEnd = 7000000;
  // One fixed ID for the "Test sound" notification in Settings.
  static const int _testSoundId = 7000000;

  /// UniYaar indigo (#4F46E5), the same as the app's theme seed colour.
  static const Color _notificationColor = Color(0xFF4F46E5);
  static const String _classChannelId = 'class_reminders';
  static const String _classChannelName = 'Class reminders';
  static const String _attendanceChannelId = 'attendance_prompts';
  static const String _attendanceChannelName = 'After-class attendance';

  final SettingsRepo _settingsRepo;
  final TimetableRepo _timetableRepo;
  final AttendanceRepo _attendanceRepo;
  final TaskRepo _taskRepo;
  final BusScheduleService busScheduleService;
  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  NotificationService({
    required SettingsRepo settingsRepo,
    required TimetableRepo timetableRepo,
    required AttendanceRepo attendanceRepo,
    required TaskRepo taskRepo,
    required this.busScheduleService,
    FlutterLocalNotificationsPlugin? plugin,
  }) : _settingsRepo = settingsRepo,
       _timetableRepo = timetableRepo,
       _attendanceRepo = attendanceRepo,
       _taskRepo = taskRepo,
       _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  /// Initializes local timezone data and the Android notification plugin.
  Future<void> initialize() async {
    if (_initialized) {
      return;
    }

    timezone_data.initializeTimeZones();
    final TimezoneInfo localTimezone = await FlutterTimezone.getLocalTimezone();
    timezone.setLocalLocation(timezone.getLocation(localTimezone.identifier));

    final bool? initialized = await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_uniyaar'),
      ),
      onDidReceiveNotificationResponse: handleAttendanceNotificationResponse,
      onDidReceiveBackgroundNotificationResponse:
          handleAttendanceNotificationResponse,
    );
    if (initialized != true) {
      throw StateError('The notification service could not be initialized.');
    }
    _initialized = true;
  }

  /// Reports whether Android currently allows UniYaar to show notifications.
  Future<bool> notificationsEnabled() async {
    await _ensureInitialized();
    if (defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }
    final AndroidFlutterLocalNotificationsPlugin? android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) {
      return false;
    }
    return await android.areNotificationsEnabled() ?? false;
  }

  /// Requests notification permission from an explicit user action.
  Future<bool> requestNotificationPermission() async {
    await _ensureInitialized();
    if (defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }
    final AndroidFlutterLocalNotificationsPlugin? android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) {
      return false;
    }
    await android.requestNotificationsPermission();
    return notificationsEnabled();
  }

  /// Requests exact-alarm permission only when the user enables precise reminders.
  Future<bool> requestPreciseReminderPermission() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }
    final AndroidFlutterLocalNotificationsPlugin? android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) {
      return false;
    }
    if (await android.canScheduleExactNotifications() == true) {
      return true;
    }
    return await android.requestExactAlarmsPermission() ?? false;
  }

  /// Cancels every UniYaar notification before the student erases local data.
  Future<void> cancelAll() async {
    await _ensureInitialized();
    await _plugin.cancelAll();
  }

  /// Replaces UniYaar's class, task, attendance and bus reminders for seven days.
  Future<void> rescheduleAll({DateTime? now}) async {
    await _ensureInitialized();
    if (defaultTargetPlatform != TargetPlatform.android) {
      return;
    }

    final AndroidFlutterLocalNotificationsPlugin? android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) {
      throw StateError('Android notification support is unavailable.');
    }

    final List<PendingNotificationRequest> pending = await _plugin
        .pendingNotificationRequests();
    for (final PendingNotificationRequest request in pending) {
      final bool isClassReminder =
          request.id >= _classReminderStartId &&
          request.id < _classReminderEndId;
      final bool isTaskReminder =
          request.id >= _taskReminderStartId && request.id < _taskReminderEndId;
      final bool isAttendancePrompt =
          request.id >= _attendancePromptStartId &&
          request.id < _attendancePromptEndId;
      final bool isBusReminder =
          request.id >= _busIdStart && request.id < _busIdEnd ||
          request.payload == 'bus';
      if (isClassReminder ||
          isTaskReminder ||
          isAttendancePrompt ||
          isBusReminder) {
        await _plugin.cancel(id: request.id);
      }
    }

    if (await android.areNotificationsEnabled() != true) {
      return;
    }

    final DateTime currentTime = now ?? DateTime.now();
    final DateTime today = DateTime(
      currentTime.year,
      currentTime.month,
      currentTime.day,
    );
    final List<ClassOccurrence> occurrences = await _timetableRepo
        .getOccurrences(
          rangeStart: today,
          rangeEnd: today.add(const Duration(days: 6)),
        );
    final List<AttendanceRecord> attendance = await _attendanceRepo.getRecords(
      rangeStart: today,
      rangeEnd: today.add(const Duration(days: 6)),
    );
    final Map<int, Course> courses = await _timetableRepo.getActiveCourses();
    final bool preciseReminders = await _settingsRepo.getBool(
      SettingsKeys.preciseReminders,
    );
    final int? globalReminderMinutes = await _settingsRepo.getInt(
      SettingsKeys.reminderMinutes,
    );
    if (globalReminderMinutes == null) {
      throw StateError(
        'The global class reminder setting is missing or invalid.',
      );
    }
    final bool exactAlarmPermissionGranted =
        preciseReminders &&
        await android.canScheduleExactNotifications() == true;
    final String sound = await _readSound();
    final String? attendanceMode = await _settingsRepo.getString(
      SettingsKeys.attendanceMode,
    );
    if (attendanceMode != attendanceModeAsk &&
        attendanceMode != attendanceModeAuto) {
      throw StateError('The attendance mode setting is missing or invalid.');
    }

    final List<ClassReminderPlan> classPlans = buildClassReminderPlans(
      occurrences: occurrences,
      courses: courses,
      globalReminderMinutes: globalReminderMinutes,
      now: currentTime,
      preciseReminders: preciseReminders,
      exactAlarmPermissionGranted: exactAlarmPermissionGranted,
    );
    final List<AfterClassPromptPlan> promptPlans = buildAfterClassPromptPlans(
      occurrences: occurrences,
      courses: courses,
      attendance: attendance,
      now: currentTime,
      askMode: attendanceMode == attendanceModeAsk,
      preciseReminders: preciseReminders,
      exactAlarmPermissionGranted: exactAlarmPermissionGranted,
    );
    final List<TaskReminderPlan> taskPlans = buildTaskReminderPlans(
      tasks: await _taskRepo.getTasks(done: false),
      now: currentTime,
      preciseReminders: preciseReminders,
      exactAlarmPermissionGranted: exactAlarmPermissionGranted,
    );

    for (final ClassReminderPlan plan in classPlans) {
      await _plugin.zonedSchedule(
        id: plan.id,
        title: appName,
        body: plan.body,
        scheduledDate: timezone.TZDateTime.from(
          plan.scheduledAt,
          timezone.local,
        ),
        notificationDetails: NotificationDetails(
          android: _androidDetails(
            channelId: _classChannelId,
            channelName: _classChannelName,
            description: 'Reminders before scheduled classes.',
            sound: sound,
          ),
        ),
        androidScheduleMode: plan.useExactAlarm
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }

    for (final AfterClassPromptPlan plan in promptPlans) {
      await _plugin.zonedSchedule(
        id: plan.id,
        title: appName,
        body: plan.body,
        scheduledDate: timezone.TZDateTime.from(
          plan.scheduledAt,
          timezone.local,
        ),
        notificationDetails: NotificationDetails(
          android: _androidDetails(
            channelId: _attendanceChannelId,
            channelName: _attendanceChannelName,
            description: 'Questions after scheduled classes.',
            sound: sound,
            actions: const [
              AndroidNotificationAction(
                'present',
                'Present',
                showsUserInterface: false,
                cancelNotification: false,
              ),
              AndroidNotificationAction(
                'absent',
                'Absent',
                showsUserInterface: false,
                cancelNotification: false,
              ),
              AndroidNotificationAction(
                'cancelled',
                'Cancelled',
                showsUserInterface: false,
                cancelNotification: false,
              ),
            ],
          ),
        ),
        payload: jsonEncode({
          'courseId': plan.courseId,
          'slotId': plan.slotId,
          'date': plan.date,
        }),
        androidScheduleMode: plan.useExactAlarm
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }

    for (final TaskReminderPlan plan in taskPlans) {
      await _plugin.zonedSchedule(
        id: plan.notificationId,
        title: appName,
        body: plan.body,
        scheduledDate: timezone.TZDateTime.from(
          plan.scheduledAt,
          timezone.local,
        ),
        notificationDetails: NotificationDetails(
          android: _androidDetails(
            channelId: 'task_reminders',
            channelName: 'Task reminders',
            description: 'Reminders before tasks and deadlines.',
            sound: sound,
          ),
        ),
        androidScheduleMode: plan.useExactAlarm
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }

    final List<BusDayPlan> week = await busScheduleService.loadWeek(
      currentTime,
    );
    final List<BusReminderPlan> busPlans = buildBusReminderPlans(
      week,
      currentTime,
    );
    final AndroidScheduleMode busScheduleMode =
        preciseReminders && exactAlarmPermissionGranted
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
    for (final BusReminderPlan plan in busPlans) {
      await _plugin.zonedSchedule(
        id: plan.notificationId,
        title: appName,
        body: plan.body,
        payload: 'bus',
        scheduledDate: timezone.TZDateTime.from(
          plan.scheduledAt,
          timezone.local,
        ),
        notificationDetails: NotificationDetails(
          android: _androidDetails(
            channelId: 'bus_reminders',
            channelName: 'Bus reminders',
            description: 'Reminders before your bus departs.',
            sound: sound,
          ),
        ),
        androidScheduleMode: busScheduleMode,
      );
    }
  }

  /// US-21 uses the dedicated focus ID from §6.6, independent of class refreshes.
  Future<void> setFocusAlarm(DateTime? end) async {
    await _ensureInitialized();
    const id = 3000000;
    await _plugin.cancel(id: id);
    if (end == null || !end.isAfter(DateTime.now())) return;
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null || !await notificationsEnabled()) return;
    final exact =
        await _settingsRepo.getBool(SettingsKeys.preciseReminders) &&
        await android.canScheduleExactNotifications() == true;
    await _plugin.zonedSchedule(
      id: id,
      title: appName,
      body: 'Focus session complete. Take a break.',
      scheduledDate: timezone.TZDateTime.from(end, timezone.local),
      notificationDetails: NotificationDetails(
        android: _androidDetails(
          channelId: 'focus',
          channelName: 'Focus timer',
          description: 'End of a study session.',
          sound: await _readSound(),
        ),
      ),
      androidScheduleMode: exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  /// Removes the "Did you attend?" notification of one class, after the
  /// student marked it on Today. Example: marking PDC on 21 Dec removes the
  /// shown question whose payload is {slotId: 12, date: 2026-12-21}.
  Future<void> dismissAttendancePrompt({
    required int slotId,
    required DateTime date,
  }) async {
    await _ensureInitialized();
    final AndroidFlutterLocalNotificationsPlugin? android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) {
      return;
    }
    final String dateKey = calendarDateKey(date);
    final List<ActiveNotification> shown = await android
        .getActiveNotifications();
    for (final ActiveNotification notification in shown) {
      final int? id = notification.id;
      final String? payload = notification.payload;
      if (id == null || payload == null) {
        continue;
      }
      if (id < _attendancePromptStartId || id >= _attendancePromptEndId) {
        continue;
      }
      final Object? decoded = jsonDecode(payload);
      if (decoded is Map<String, dynamic> &&
          decoded['slotId'] == slotId &&
          decoded['date'] == dateKey) {
        await _plugin.cancel(id: id);
      }
    }
  }

  /// Shows one notification now with [sound], so the student can hear a
  /// choice in Settings before saving it.
  Future<void> showTestNotification(String sound) async {
    await _ensureInitialized();
    await _plugin.show(
      id: _testSoundId,
      title: appName,
      body: 'This is how UniYaar reminders will sound.',
      notificationDetails: NotificationDetails(
        android: _androidDetails(
          channelId: 'test_sound',
          channelName: 'Test sound',
          description: 'The test notification in Settings.',
          sound: sound,
        ),
      ),
    );
  }

  /// The saved sound choice; 'default' if it was never set.
  Future<String> _readSound() async {
    final String? saved = await _settingsRepo.getString(
      SettingsKeys.notificationSound,
    );
    if (saved == null || !notificationSounds.containsKey(saved)) {
      return soundDefault;
    }
    return saved;
  }

  /// Android notification settings for one channel and sound.
  ///
  /// Android fixes a channel's sound when the channel is first created, so
  /// each sound gets its own channel: 'class_reminders' (default sound),
  /// 'class_reminders_ringtone', 'class_reminders_alarm' and
  /// 'class_reminders_silent'. The sounds are the phone's own, so no sound
  /// files are shipped with the app.
  AndroidNotificationDetails _androidDetails({
    required String channelId,
    required String channelName,
    required String description,
    required String sound,
    List<AndroidNotificationAction>? actions,
  }) {
    AndroidNotificationSound? soundUri;
    if (sound == soundRingtone) {
      soundUri = const UriAndroidNotificationSound(
        'content://settings/system/ringtone',
      );
    } else if (sound == soundAlarm) {
      soundUri = const UriAndroidNotificationSound(
        'content://settings/system/alarm_alert',
      );
    }
    final bool isDefault = sound == soundDefault;
    return AndroidNotificationDetails(
      isDefault ? channelId : '${channelId}_$sound',
      isDefault ? channelName : '$channelName (${notificationSounds[sound]})',
      channelDescription: description,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      playSound: sound != soundSilent,
      sound: soundUri,
      // UniYaar indigo behind the white notification icon.
      color: _notificationColor,
      actions: actions,
    );
  }

  Future<void> _ensureInitialized() async {
    if (!_initialized) {
      await initialize();
    }
  }
}

/// Records notification actions in a background isolate or the foreground.
@pragma('vm:entry-point')
void handleAttendanceNotificationResponse(NotificationResponse response) {
  final FlutterLocalNotificationsPlugin plugin =
      FlutterLocalNotificationsPlugin();
  final AttendanceAutomation automation = AttendanceAutomation(
    attendanceRepo: AttendanceRepo(settingsRepo: SettingsRepo()),
  );
  unawaited(
    _recordAttendanceResponse(
      automation: automation,
      plugin: plugin,
      notificationId: response.id,
      actionId: response.actionId,
      payload: response.payload,
    ),
  );
}

Future<void> _recordAttendanceResponse({
  required AttendanceAutomation automation,
  required FlutterLocalNotificationsPlugin plugin,
  required int? notificationId,
  required String? actionId,
  required String? payload,
}) async {
  try {
    final bool handled = await automation.handleAction(
      actionId: actionId,
      payload: payload,
    );
    if (handled && notificationId != null) {
      await plugin.cancel(id: notificationId);
    }
  } on AttendanceStorageException catch (error, stackTrace) {
    debugPrint('Could not save an attendance notification action: $error');
    debugPrintStack(stackTrace: stackTrace);
  } on FormatException catch (error, stackTrace) {
    debugPrint('Invalid attendance notification action: $error');
    debugPrintStack(stackTrace: stackTrace);
  } on ArgumentError catch (error, stackTrace) {
    debugPrint('Unknown attendance notification action: $error');
    debugPrintStack(stackTrace: stackTrace);
  } on StateError catch (error, stackTrace) {
    debugPrint('Attendance notification could not be applied: $error');
    debugPrintStack(stackTrace: stackTrace);
  }
}
