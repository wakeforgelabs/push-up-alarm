import 'package:permission_handler/permission_handler.dart';

/// Permission status for the two things an alarm actually needs.
///
/// * Notifications — Android 13+ runtime permission. Without it the
///   alarm cannot ring as a notification at all.
/// * Exact alarms — Android 12+ "Alarms & reminders". Without it,
///   `zonedSchedule(exactAllowWhileIdle)` throws / degrades to inexact,
///   so the alarm can be late. This permission can only be granted in
///   system Settings; there is no in-app prompt for it, so the app must
///   send the user there and say so plainly.
///
/// Both checks are read-only here. Nothing is requested silently:
/// the home screen asks once on first launch and shows a banner with
/// a "Fix" action when either is denied. Denial is handled, never a crash.
class PermissionService {
  /// True only when notifications are granted.
  static Future<bool> notificationsGranted() async {
    final status = await Permission.notification.status;
    return status.isGranted;
  }

  /// True only when the OS will let us schedule exact alarms.
  static Future<bool> exactAlarmGranted() async {
    final status = await Permission.scheduleExactAlarm.status;
    return status.isGranted;
  }

  /// Ask for notification permission (the only one Android lets us
  /// prompt for in-app). Returns the resulting status.
  static Future<bool> requestNotifications() async {
    final status = await Permission.notification.request();
    return status.isGranted;
  }

  /// Exact-alarm permission has no in-app prompt on Android 12+.
  /// Open the system Alarms & reminders screen for this app.
  static Future<void> openExactAlarmSettings() async {
    await openAppSettings();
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
