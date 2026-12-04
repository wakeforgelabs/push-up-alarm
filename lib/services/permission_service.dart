import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';

/// Permission status for the things an alarm actually needs.
///
/// * Notifications — Android 13+ runtime permission. Without it the
///   alarm cannot ring as a notification at all.
/// * Exact alarms — Android 12+ "Alarms & reminders". Without it,
///   `zonedSchedule(exactAllowWhileIdle)` throws / degrades to inexact,
///   so the alarm can be late by up to an hour, or — with Doze — only
///   fire when the user next opens the phone. That is the real cause
///   of "alarm tabhi bajta hai jab app open hota hai": on Android 14
///   this permission is DENIED BY DEFAULT for new installs, and v3
///   never asked for it properly (it only checked, and the FIX button
///   opened generic app settings). v4 asks via the plugin's own
///   exact-alarm request (which opens the right Settings page) and
///   re-schedules every alarm the moment it is granted.
/// * Battery optimisation — Samsung / Xiaomi / OnePlus kill background
///   apps aggressively. v4 asks for the ignore-battery-optimisations
///   exemption and shows its status in Settings.
///
/// Both checks are read-only here. Nothing is requested silently.
/// Denial is handled, never a crash.
class PermissionService {
  static Future<bool> notificationsGranted() async {
    final status = await Permission.notification.status;
    return status.isGranted;
  }

  /// True only when the OS will let us schedule exact alarms.
  static Future<bool> exactAlarmGranted() async {
    final plugin = FlutterLocalNotificationsPlugin();
    final android = plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final can = await android?.canScheduleExactNotifications();
    if (can != null) return can;
    final status = await Permission.scheduleExactAlarm.status;
    return status.isGranted;
  }

  /// Ask for notification permission (the only one Android lets us
  /// prompt for in-app). Returns the resulting status.
  static Future<bool> requestNotifications() async {
    final status = await Permission.notification.request();
    return status.isGranted;
  }

  /// Exact-alarm permission has no in-app dialog on Android 12+.
  /// This opens the system Alarms & reminders page for this app
  /// (via the notifications plugin, which knows the right page).
  /// Returns true if the permission is granted afterwards.
  static Future<bool> requestExactAlarm() async {
    final plugin = FlutterLocalNotificationsPlugin();
    final android = plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    try {
      await android?.requestExactAlarmsPermission();
    } catch (_) {
      await openAppSettings();
    }
    return exactAlarmGranted();
  }

  /// Backwards-compatible name — now goes through requestExactAlarm.
  static Future<void> openExactAlarmSettings() async {
    await requestExactAlarm();
  }

  /// Battery optimisation exemption: true when the app is already
  /// exempt (or the OS does not restrict it).
  static Future<bool> batteryOptimisationExempt() async {
    final status = await Permission.ignoreBatteryOptimizations.status;
    return status.isGranted;
  }

  /// Ask the OS to exempt PushAlarm from battery optimisation.
  /// On most phones this opens a system dialog; on some it opens
  /// Settings. Returns true if exempt afterwards.
  static Future<bool> requestBatteryExemption() async {
    final status =
        await Permission.ignoreBatteryOptimizations.request();
    return status.isGranted;
  }

  /// One-line summary used by the home banner.
  /// Returns null when everything the alarm needs is granted.
  static Future<String?> missingPermissionMessage() async {
    final notif = await notificationsGranted();
    if (!notif) {
      return 'Notifications are off — the alarm cannot ring. Tap Fix to turn them on.';
    }
    final exact = await exactAlarmGranted();
    if (!exact) {
      return 'Exact alarms are off — the alarm may ring late. Tap Fix to allow Alarms & reminders in Settings.';
    }
    return null;
  }
}
