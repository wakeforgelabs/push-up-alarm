import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/alarm.dart';

class StorageService {
  static const _alarmsKey = 'alarms_v1';
  static const _streakKey = 'streak_v1';
  static const _lastDoneKey = 'last_done_date_v1';
  static const _totalPushUpsKey = 'total_pushups_v1';
  static const _totalAlarmsKey = 'total_alarms_completed_v1';
  static const _bestStreakKey = 'best_streak_v1';
  static const _dailyGoalKey = 'daily_goal_v1';
  static const _sensorModeKey = 'sensor_mode_v1';
  static const _cameraCountingKey = 'camera_counting_v1';
  static const _tapBackupKey = 'tap_backup_v1';
  // Per-day push-up totals, stored as {"2026-12-04": 20}. This is the
  // only data the weekly chart on the stats screen reads — it never
  // invents numbers. Days with no entry render as zero.
  static const _dailyKey = 'daily_pushups_v1';

  Future<List<AlarmItem>> loadAlarms() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_alarmsKey);
    if (raw == null || raw.isEmpty) return [];
    return AlarmItem.decodeList(raw);
  }

  Future<void> saveAlarms(List<AlarmItem> alarms) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_alarmsKey, AlarmItem.encodeList(alarms));
  }

  Future<int> loadStreak() async =>
      (await SharedPreferences.getInstance()).getInt(_streakKey) ?? 0;

  Future<int> loadBestStreak() async =>
      (await SharedPreferences.getInstance()).getInt(_bestStreakKey) ?? 0;

  Future<int> loadTotalPushUps() async =>
      (await SharedPreferences.getInstance()).getInt(_totalPushUpsKey) ?? 0;

  Future<int> loadTotalAlarmsCompleted() async =>
      (await SharedPreferences.getInstance()).getInt(_totalAlarmsKey) ?? 0;

  Future<int> loadDailyGoal() async =>
      (await SharedPreferences.getInstance()).getInt(_dailyGoalKey) ?? 10;

  Future<bool> loadSensorMode() async =>
      (await SharedPreferences.getInstance()).getBool(_sensorModeKey) ?? false;

  /// Camera counting is ON by default in v3; tap backup is ON by default.
  Future<bool> loadCameraCounting() async =>
      (await SharedPreferences.getInstance())
          .getBool(_cameraCountingKey) ??
      true;

  Future<bool> loadTapBackup() async =>
      (await SharedPreferences.getInstance()).getBool(_tapBackupKey) ?? true;

  Future<void> setCameraCounting(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_cameraCountingKey, enabled);
  }

  Future<void> setTapBackup(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_tapBackupKey, enabled);
  }

  /// Total push-ups in the last 7 days (used by Ranks).
  Future<int> loadWeeklyReps() async {
    final daily = await loadDailyPushUps(days: 7);
    return daily.values.fold<int>(0, (a, b) => a + b);
  }

  /// Push-ups per day for the last [days] days, oldest first.
  /// Keys are DateTime at midnight; missing days are 0.
  Future<Map<DateTime, int>> loadDailyPushUps({int days = 7}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_dailyKey);
    final stored = <String, int>{};
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        for (final e in decoded.entries) {
          stored[e.key] = (e.value as num).toInt();
        }
      } catch (_) {
        // Corrupt daily map: treat as empty, do not crash.
      }
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final result = <DateTime, int>{};
    for (var i = days - 1; i >= 0; i--) {
      final day = today.subtract(Duration(days: i));
      final key =
          '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
      result[day] = stored[key] ?? 0;
    }
    return result;
  }

  Future<void> setDailyGoal(int goal) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_dailyGoalKey, goal);
  }

  Future<void> setSensorMode(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_sensorModeKey, enabled);
  }

  /// Call when an alarm challenge is completed. Updates streak
  /// (same calendar day = no double count, yesterday = +1, gap = reset to 1),
  /// totals, and the per-day map used by the weekly chart.
  Future<int> recordCompletion(int pushUpsDone) async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final lastRaw = prefs.getString(_lastDoneKey);
    int streak = prefs.getInt(_streakKey) ?? 0;
    int best = prefs.getInt(_bestStreakKey) ?? 0;

    if (lastRaw != null) {
      final last = DateTime.tryParse(lastRaw);
      if (last != null) {
        final lastDay = DateTime(last.year, last.month, last.day);
        final diff = today.difference(lastDay).inDays;
        if (diff == 0) {
          // Already counted today — streak unchanged.
        } else if (diff == 1) {
          streak += 1;
        } else {
          streak = 1;
        }
      } else {
        streak = 1;
      }
    } else {
      streak = 1;
    }
    if (streak > best) best = streak;

    final todayKey =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final daily = <String, int>{};
    final rawDaily = prefs.getString(_dailyKey);
    if (rawDaily != null && rawDaily.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawDaily) as Map<String, dynamic>;
        for (final e in decoded.entries) {
          daily[e.key] = (e.value as num).toInt();
        }
      } catch (_) {}
    }
    daily[todayKey] = (daily[todayKey] ?? 0) + pushUpsDone;
    // Keep only the last 30 days so the stored map never grows forever.
    final cutoff = today.subtract(const Duration(days: 30));
    daily.removeWhere((k, _) {
      final d = DateTime.tryParse(k);
      return d != null && d.isBefore(cutoff);
    });

    await prefs.setInt(_streakKey, streak);
    await prefs.setInt(_bestStreakKey, best);
    await prefs.setString(_lastDoneKey, today.toIso8601String());
    await prefs.setInt(
        _totalPushUpsKey, (prefs.getInt(_totalPushUpsKey) ?? 0) + pushUpsDone);
    await prefs.setInt(
        _totalAlarmsKey, (prefs.getInt(_totalAlarmsKey) ?? 0) + 1);
    await prefs.setString(_dailyKey, jsonEncode(daily));
    return streak;
  }
}
