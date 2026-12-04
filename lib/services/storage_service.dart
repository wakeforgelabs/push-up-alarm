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
  // v4 settings.
  static const _use24HourKey = 'time_format_24h_v4'; // true = 24h.
  static const _defaultFrontCameraKey = 'default_front_camera_v4';
  static const _voiceEnabledKey = 'voice_coach_enabled_v4';
  static const _voiceLangKey = 'voice_coach_lang_v4'; // 'hi-IN' | 'en-IN'.
  static const _defaultDifficultyKey = 'default_difficulty_v4';

  /// 12h / 24h time format. Default 24h (matches the original UI).
  Future<bool> loadUse24Hour() async =>
      (await SharedPreferences.getInstance()).getBool(_use24HourKey) ??
      true;

  Future<void> setUse24Hour(bool use24) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_use24HourKey, use24);
  }

  /// Default camera for counting: true = front (v4 default, matches
  /// the reference screenshot), false = back (side view).
  Future<bool> loadDefaultFrontCamera() async =>
      (await SharedPreferences.getInstance())
          .getBool(_defaultFrontCameraKey) ??
      true;

  Future<void> setDefaultFrontCamera(bool front) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_defaultFrontCameraKey, front);
  }

  Future<bool> loadVoiceEnabled() async =>
      (await SharedPreferences.getInstance())
          .getBool(_voiceEnabledKey) ??
      true;

  Future<void> setVoiceEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_voiceEnabledKey, enabled);
  }

  Future<String> loadVoiceLanguage() async =>
      (await SharedPreferences.getInstance()).getString(_voiceLangKey) ??
      'hi-IN';

  Future<void> setVoiceLanguage(String lang) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_voiceLangKey, lang);
  }

  Future<String> loadDefaultDifficulty() async =>
      (await SharedPreferences.getInstance())
          .getString(_defaultDifficultyKey) ??
      'normal';

  Future<void> setDefaultDifficulty(String difficulty) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_defaultDifficultyKey, difficulty);
  }

  /// Best single-day total in the stored 30-day window (real data).
  Future<int> loadBestDayPushUps() async {
    final daily = await loadDailyPushUps(days: 30);
    var best = 0;
    for (final v in daily.values) {
      if (v > best) best = v;
    }
    return best;
  }

  /// Delete ALL app data (alarms + streaks + stats + settings).
  Future<void> resetAllData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
  }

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

  /// Total push-ups in the last 7 days.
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
