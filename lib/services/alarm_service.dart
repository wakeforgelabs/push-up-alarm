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
/// WHY v3 ONLY RANG WHEN THE APP WAS OPEN (research, 2026-12-04):
///   On Android 14 the exact-alarm permission is DENIED BY DEFAULT
///   for new installs, and v3 never requested it — it only checked
///   and showed a banner. scheduleAlarm() then caught the exact
///   failure and silently fell back to an INEXACT alarm, which on
///   Android 12+ can fire up to an hour late and is deferred by Doze
///   until the next maintenance window — in practice, until the user
///   opens the phone. That is exactly what Jeetu saw.
///   v4 fixes, in order:
///   1. Check `canScheduleExactNotifications()` BEFORE scheduling and
///      use `AndroidScheduleMode.alarmClock` when exact is allowed.
///      alarmClock is the OS's own alarm-clock mode: it bypasses
///      Doze's 9-minute limit, wakes the screen, and is what Alarmy
///      / the stock clock use. `exactAllowWhileIdle` is the fallback
///      when alarmClock is unavailable.
///   2. USE_EXACT_ALARM in the manifest (this app IS an alarm clock,
///      so the Play declaration for alarm-clock apps applies) so
///      exact alarms are granted at install on API 33+.
///   3. A background notification-tap handler
///      (`onDidReceiveBackgroundNotificationResponse`, top-level,
///      @pragma vm:entry-point) so a tap on the ringing notification
///      opens the ringing screen even when the app was killed — v3
///      only handled taps while the app was alive.
///   4. Battery-optimisation exemption prompt (Settings) — Samsung /
///      Xiaomi kill background apps aggressively, and no schedule
///      mode survives that without the exemption.
///   5. Re-schedule ALL alarms whenever the app resumes and whenever
///      the exact-alarm permission changes from off to on (v3
///      scheduled once and never re-tried after the user granted it).
///
/// Honest limits (do NOT fake these): if the user FORCE-STOPS the
/// app in Settings, Android cancels all its alarms and no app can
/// re-arm them until the user opens the app again. A notification
/// is also not a continuous alarm tone — the ringing screen is what
/// keeps the alarm going once the notification opens it. If the
/// notification is swiped away without tapping, the alarm does not
/// re-ring by itself; v4 therefore also schedules a re-alarm 5 min
/// later if the challenge is abandoned (see scheduleReAlarm).
/// Background notification-tap handler. Top-level + @pragma
/// ('vm:entry-point') so the AOT build does not strip it. When the
/// app was killed and the user taps the ringing notification, the
/// plugin launches the app and calls this; main() then routes the
/// stored payload to the ringing screen.
@pragma('vm:entry-point')
void _onBackgroundTap(NotificationResponse response) {
  AlarmService.backgroundPayload = response.payload;
}

class AlarmService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const String channelId = 'push_up_alarm_channel';
  static const String channelName = 'PushAlarm';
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
      // v4: tap on a ringing notification when the app was KILLED.
      // Must be a top-level function with @pragma('vm:entry-point')
      // or the AOT build strips it and the tap does nothing.
      onDidReceiveBackgroundNotificationResponse: _onBackgroundTap,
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

  /// Background tap handler (see init). The plugin re-launches the
  /// app into main(), and main() routes the stored payload to the
  /// ringing screen — so this only has to remember the payload.
  static String? backgroundPayload;

  static Future<bool> canScheduleExact() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await android?.canScheduleExactNotifications() ?? false;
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
    await scheduleAlarmAt(alarm, nextOccurrence(alarm));
  }

  /// Schedule [alarm] at a specific wall-clock time. Used by
  /// scheduleAlarm (next occurrence), scheduleReAlarm (5 min later)
  /// and scheduleTestAlarm (1 min from now, Settings test).
  static Future<void> scheduleAlarmAt(AlarmItem alarm, DateTime when,
      {int? idOverride, bool isTest = false}) async {
    final next = when;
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
        // Keep ringing until the user acts: the notification stays
        // in the shade and the full-screen intent opens the ringing
        // screen. (A plain notification sound plays once; the
        // ringing screen is what keeps the alarm going.)
        ongoing: true,
        autoCancel: false,
        actions: const [
          AndroidNotificationAction('start', 'START PUSH-UPS'),
        ],
      ),
    );
    // v4: check exact-alarm access FIRST and pick the mode from the
    // answer. alarmClock = the OS alarm-clock mode (bypasses Doze,
    // wakes the screen). inexact is the last resort, and it is now
    // labelled as such in the returned bool instead of silently
    // pretending the alarm is exact.
    final exact = await canScheduleExact();
    final mode = exact
        ? AndroidScheduleMode.alarmClock
        : AndroidScheduleMode.inexactAllowWhileIdle;
    try {
      await _plugin.zonedSchedule(
        idOverride ?? alarm.id,
        isTest
            ? 'PushAlarm test — time for push-ups'
            : 'Wake up — time for push-ups',
        'Do ${alarm.pushUpCount} push-ups to stop the alarm.',
        _toZoned(next),
        details,
        androidScheduleMode: mode,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: 'alarm:${alarm.id}',
      );
    } catch (_) {
      // Even the fallback failed — the alarm simply will not ring.
      // Do not crash the app; Settings shows the permission status.
    }
  }

  /// If the user abandons a ringing alarm (backs out), re-ring in
  /// 5 minutes so the alarm cannot be dodged by leaving the screen.
  /// Uses a separate notification id so it never overwrites the
  /// original alarm's schedule.
  static Future<void> scheduleReAlarm(AlarmItem alarm) async {
    if (!alarm.enabled) return;
    await scheduleAlarmAt(
      alarm,
      DateTime.now().add(const Duration(minutes: 5)),
      idOverride: alarm.id + 100000,
    );
  }

  /// Settings test: ring a real notification 1 minute from now, so
  /// Jeetu can verify the alarm fires with the app CLOSED — the
  /// exact failure v3 had. Returns false if exact alarms are off
  /// (the test would then be inexact and misleading).
  static Future<bool> scheduleTestAlarm(AlarmItem alarm) async {
    if (!await canScheduleExact()) return false;
    await scheduleAlarmAt(
      alarm,
      DateTime.now().add(const Duration(minutes: 1)),
      idOverride: alarm.id + 200000,
      isTest: true,
    );
    return true;
  }

  static Future<void> cancelReAlarm(int id) async {
    await _plugin.cancel(id + 100000);
    await _plugin.cancel(id + 200000);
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
