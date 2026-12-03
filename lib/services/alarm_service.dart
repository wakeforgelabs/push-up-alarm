import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tzdata;
import '../models/alarm.dart';

/// Local alarm scheduling. Works offline — no server, no internet, no API.
///
/// How it works:
///  * flutter_local_notifications schedules a zoned notification for
///    each enabled alarm (next occurrence, respecting weekdays).
///  * The alarm sound is the notification sound + vibration. Full
///    "alarm over lock screen" behaviour needs SCHEDULE_EXACT_ALARM
///    and USE_FULL_SCREEN_INTENT, both in AndroidManifest.
///  * Tapping the notification opens the ringing screen: main.dart
///    sets [onNotificationTap] and routes on payload "alarm:<id>".
///
/// Honest limit (see README.md): on Android 12+ the user must grant
/// "Alarms & reminders" permission, and if the phone is in Doze / the
/// app is force-killed, an exact alarm can be delayed by the OS.
/// This is an Android platform limit, not a bug in this app.
class AlarmService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const String channelId = 'push_up_alarm_channel';
  static const String channelName = 'Push-Up Alarm';
  static const String channelDescription =
      'Alarm that only stops after push-ups';

  /// Set by main.dart before [init]. Called with the notification
  /// payload (e.g. "alarm:3") when the user taps a ringing notification.
  static void Function(String? payload)? onNotificationTap;

  static Future<void> init() async {
    tzdata.initializeTimeZones();
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: android);
    await _plugin.initialize(
      settings,
      onDidReceiveNotificationResponse: (response) {
        onNotificationTap?.call(response.payload);
      },
    );
    const channel = AndroidNotificationChannel(
      channelId,
      channelName,
      description: channelDescription,
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
    );
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
  }

  static Future<bool> requestPermissions() async {
    final androidImpl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final granted = await androidImpl?.requestNotificationsPermission();
    return granted ?? false;
  }

  /// Next DateTime this alarm should fire, from [from] (default now).
  ///
  /// Correct for the midnight edge: an alarm at 00:05 set at 23:50
  /// fires in 15 minutes (today is already over, tomorrow 00:05 is
  /// the next candidate). A weekday-restricted alarm skips days that
  /// are not in [AlarmItem.weekdays]; an unrestricted alarm fires
  /// tomorrow at the latest. The loop covers 8 days so a weekly
  /// alarm always finds its day.
  static DateTime nextOccurrence(AlarmItem alarm, {DateTime? from}) {
    final now = from ?? DateTime.now();
    for (var i = 0; i < 8; i++) {
      final day = DateTime(now.year, now.month, now.day)
          .add(Duration(days: i));
      final candidate =
          DateTime(day.year, day.month, day.day, alarm.hour, alarm.minute);
      if (!candidate.isAfter(now)) continue;
      if (alarm.weekdays.isEmpty ||
          alarm.weekdays.contains(candidate.weekday)) {
        return candidate;
      }
    }
    // Unreachable in practice (8 days covers every weekday), but keep
    // a safe fallback instead of throwing.
    return DateTime(now.year, now.month, now.day, alarm.hour, alarm.minute)
        .add(const Duration(days: 1));
  }

  /// Convert a local wall-clock [DateTime] to a zoned time for scheduling.
  ///
  /// Why not `tz.TZDateTime.from(next, tz.local)`? `tz.local` defaults
  /// to UTC unless the app sets it with `flutter_timezone` — without
  /// that extra dependency the alarm would fire hours late outside UTC
  /// (e.g. 5h30m late in India). Converting with the OS offset first
  /// (`toUtc()`) and scheduling in UTC gives the exact same instant,
  /// with no extra dependency and no network. Alarms are re-scheduled
  /// on every cold start, so a DST change between scheduling and
  /// firing cannot drift the time by more than the re-schedule window.
  static tz.TZDateTime _toZoned(DateTime next) {
    final utc = next.toUtc();
    return tz.TZDateTime.from(utc, tz.UTC);
  }

  static Future<void> scheduleAlarm(AlarmItem alarm) async {
    if (!alarm.enabled) return;
    final next = nextOccurrence(alarm);
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.max,
        priority: Priority.max,
        playSound: true,
        enableVibration: true,
        fullScreenIntent: true,
        category: AndroidNotificationCategory.alarm,
        visibility: NotificationVisibility.public,
        actions: const [
          AndroidNotificationAction('start', 'START PUSH-UPS'),
        ],
      ),
    );
    try {
      await _plugin.zonedSchedule(
        alarm.id,
        'Wake up — time for push-ups',
        'Do ${alarm.pushUpCount} push-ups to stop the alarm.',
        _toZoned(next),
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: 'alarm:${alarm.id}',
      );
    } catch (_) {
      // Exact scheduling failed (e.g. exact-alarm permission not
      // granted on Android 12+). Fall back to an inexact alarm rather
      // than losing the alarm entirely; the home screen shows a
      // permission banner so the user can fix it.
      try {
        await _plugin.zonedSchedule(
          alarm.id,
          'Wake up — time for push-ups',
          'Do ${alarm.pushUpCount} push-ups to stop the alarm.',
          _toZoned(next),
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          payload: 'alarm:${alarm.id}',
        );
      } catch (_) {
        // If even the fallback fails, there is nothing useful to do
        // here — the alarm simply will not ring. Do not crash the app.
      }
    }
  }

  static Future<void> scheduleAll(List<AlarmItem> alarms) async {
    for (final a in alarms) {
      await scheduleAlarm(a);
    }
  }

  static Future<void> cancelAlarm(int id) async {
    await _plugin.cancel(id);
  }

  static Future<void> cancelAll() async {
    await _plugin.cancelAll();
  }
}
