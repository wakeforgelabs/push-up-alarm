import 'dart:convert';

/// One alarm.
///
/// Invariants enforced in [fromJson] and the constructor asserts:
/// hour 0–23, minute 0–59, pushUpCount one of 5/10/15/20, weekdays
/// 1 (Mon)…7 (Sun). Empty [weekdays] means every day. Bad stored data
/// is clamped to a valid alarm instead of crashing the app.
class AlarmItem {
  final int id;
  final int hour;
  final int minute;
  final int pushUpCount;
  final bool enabled;
  final List<int> weekdays; // 1 = Mon ... 7 = Sun. Empty = every day.
  final String label;

  static const List<int> allowedPushUps = [5, 10, 15, 20];

  const AlarmItem({
    required this.id,
    required this.hour,
    required this.minute,
    required this.pushUpCount,
    this.enabled = true,
    this.weekdays = const [],
    this.label = '',
  })  : assert(hour >= 0 && hour <= 23),
        assert(minute >= 0 && minute <= 59);

  /// 12-hour label, e.g. "6:30 AM". Times always use tabular figures
  /// in the UI so the digits never shift.
  String get timeLabel {
    final h = hour % 12 == 0 ? 12 : hour % 12;
    final m = minute.toString().padLeft(2, '0');
    final ap = hour < 12 ? 'AM' : 'PM';
    return '$h:$m $ap';
  }

  /// Short repeat label: "Every day", "Weekdays", "Weekends",
  /// or the day names joined by commas.
  String get repeatLabel {
    if (weekdays.isEmpty) return 'Every day';
    final set = weekdays.toSet();
    if (set.length == 5 && set.containsAll({1, 2, 3, 4, 5})) {
      return 'Weekdays';
    }
    if (set.length == 2 && set.containsAll({6, 7})) return 'Weekends';
    const names = {
      1: 'Mon',
      2: 'Tue',
      3: 'Wed',
      4: 'Thu',
      5: 'Fri',
      6: 'Sat',
      7: 'Sun'
    };
    return weekdays.map((d) => names[d] ?? '').join(', ');
  }

  /// "Tomorrow", "Today", or the weekday name — for the "next alarm" hero.
  String dayWord(DateTime next) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(next.year, next.month, next.day);
    final diff = day.difference(today).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Tomorrow';
    const names = {
      1: 'Monday',
      2: 'Tuesday',
      3: 'Wednesday',
      4: 'Thursday',
      5: 'Friday',
      6: 'Saturday',
      7: 'Sunday'
    };
    return names[next.weekday] ?? '';
  }

  /// Human "rings in" countdown: "in 7h 12m", "in 45m", "in 2m".
  /// Never shows a negative or zero duration for a future alarm.
  static String ringsInLabel(DateTime next, {DateTime? from}) {
    final now = from ?? DateTime.now();
    var diff = next.difference(now);
    if (diff.isNegative) diff = Duration.zero;
    final hours = diff.inHours;
    final minutes = diff.inMinutes % 60;
    if (hours >= 24) {
      final days = diff.inDays;
      return 'in ${days}d ${hours % 24}h';
    }
    if (hours > 0) return 'in ${hours}h ${minutes}m';
    if (minutes > 0) return 'in ${minutes}m';
    return 'ringing now';
  }

  static int _clampPushUps(int v) {
    if (allowedPushUps.contains(v)) return v;
    // Snap to the nearest allowed value instead of crashing.
    var best = allowedPushUps.first;
    for (final option in allowedPushUps) {
      if ((option - v).abs() < (best - v).abs()) best = option;
    }
    return best;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'hour': hour,
        'minute': minute,
        'pushUpCount': pushUpCount,
        'enabled': enabled,
        'weekdays': weekdays,
        'label': label,
      };

  factory AlarmItem.fromJson(Map<String, dynamic> j) {
    final hour = (j['hour'] as num?)?.toInt() ?? 6;
    final minute = (j['minute'] as num?)?.toInt() ?? 30;
    final rawDays = (j['weekdays'] as List? ?? [])
        .map((e) => (e as num).toInt())
        .where((d) => d >= 1 && d <= 7)
        .toSet()
        .toList()
      ..sort();
    return AlarmItem(
      id: (j['id'] as num?)?.toInt() ?? 0,
      hour: hour.clamp(0, 23),
      minute: minute.clamp(0, 59),
      pushUpCount: _clampPushUps((j['pushUpCount'] as num?)?.toInt() ?? 10),
      enabled: j['enabled'] as bool? ?? true,
      weekdays: rawDays,
      label: (j['label'] as String? ?? '').trim(),
    );
  }

  static String encodeList(List<AlarmItem> items) =>
      jsonEncode(items.map((a) => a.toJson()).toList());

  static List<AlarmItem> decodeList(String raw) {
    try {
      final list = jsonDecode(raw) as List;
      final items = list
          .map((e) => AlarmItem.fromJson(e as Map<String, dynamic>))
          .toList();
      // Drop entries with a duplicate or missing id — they cannot be
      // scheduled or cancelled reliably.
      final seen = <int>{};
      return items.where((a) => a.id > 0 && seen.add(a.id)).toList();
    } catch (_) {
      return [];
    }
  }

  AlarmItem copyWith({
    int? hour,
    int? minute,
    int? pushUpCount,
    bool? enabled,
    List<int>? weekdays,
    String? label,
  }) =>
      AlarmItem(
        id: id,
        hour: hour ?? this.hour,
        minute: minute ?? this.minute,
        pushUpCount: pushUpCount ?? this.pushUpCount,
        enabled: enabled ?? this.enabled,
        weekdays: weekdays ?? this.weekdays,
        label: label ?? this.label,
      );
}
