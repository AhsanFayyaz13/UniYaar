// Initializes Android notifications and schedules bus reminders (SPEC §6.6).

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

import '../logic/bus_schedule.dart';
import '../repositories/settings_repo.dart';
import '../utils/constants.dart';
import 'bus_schedule_service.dart';

class NotificationService {
  static const int _busIdStart = 6000000;
  static const int _busIdEnd = 7000000;

  final FlutterLocalNotificationsPlugin _plugin;
  final BusScheduleService busScheduleService;
  final SettingsRepo settingsRepo;
  bool _initialized = false;

  NotificationService({
    required this.busScheduleService,
    required this.settingsRepo,
    FlutterLocalNotificationsPlugin? plugin,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  /// Initializes the notification plugin with the device's local time zone.
  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    timezone_data.initializeTimeZones();
    final localTimeZone = await FlutterTimezone.getLocalTimezone();
    timezone.setLocalLocation(timezone.getLocation(localTimeZone.identifier));
    final bool? initialized = await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    if (initialized != true) {
      throw StateError('Notification service initialization failed.');
    }
    _initialized = true;
  }

  /// Reports whether Android currently allows UniYaar to show notifications.
  Future<bool> notificationsEnabled() async {
    await _ensureInitialized();
    final AndroidFlutterLocalNotificationsPlugin? android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) {
      return false;
    }
    return await android.areNotificationsEnabled() ?? false;
  }

  /// Requests Android notification permission after the app explains its use.
  Future<bool> requestNotificationPermission() async {
    await _ensureInitialized();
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

  /// Replaces only bus reminders for the next seven days.
  Future<void> rescheduleAll({DateTime? now}) async {
    await _ensureInitialized();
    final List<PendingNotificationRequest> pending = await _plugin
        .pendingNotificationRequests();
    for (final PendingNotificationRequest request in pending) {
      if (request.payload == 'bus' ||
          (request.id >= _busIdStart && request.id < _busIdEnd)) {
        await _plugin.cancel(id: request.id);
      }
    }
    if (!await notificationsEnabled()) {
      return;
    }

    final DateTime currentTime = now ?? DateTime.now();
    final List<BusDayPlan> week = await busScheduleService.loadWeek(
      currentTime,
    );
    final List<BusReminderPlan> reminders = buildBusReminderPlans(
      week,
      currentTime,
    );
    final bool preciseEnabled = await settingsRepo.getBool(
      SettingsKeys.preciseReminders,
    );
    final AndroidFlutterLocalNotificationsPlugin? android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    final bool exactAllowed =
        preciseEnabled &&
        android != null &&
        await android.canScheduleExactNotifications() == true;
    final AndroidScheduleMode scheduleMode = exactAllowed
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    for (final BusReminderPlan reminder in reminders) {
      await _plugin.zonedSchedule(
        id: reminder.notificationId,
        title: 'Bus reminder',
        body: reminder.body,
        payload: 'bus',
        scheduledDate: timezone.TZDateTime.from(
          reminder.scheduledAt,
          timezone.local,
        ),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'bus_reminders',
            'Bus reminders',
            channelDescription: 'Reminders before your bus departs.',
          ),
        ),
        androidScheduleMode: scheduleMode,
      );
    }
  }

  Future<void> _ensureInitialized() async {
    if (!_initialized) {
      await initialize();
    }
  }
}
