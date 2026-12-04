import 'package:flutter/material.dart';
import '../services/permission_service.dart';
import '../services/storage_service.dart';
import '../widgets/streak_ring.dart';

/// Stats — progress the user actually earned, nothing invented.
///
///   * Streak ring (real streak, progress toward a 7-day week).
///   * "This week" bars — push-ups per day for the last 7 days, read
///     from storage. A day with no workout renders as a zero bar,
///     labelled with its real count. No fake data, ever.
///   * Totals, best streak, daily goal.
///   * Sensor toggle (experimental, off by default) and the permission
///     status, so the user can see why an alarm might be late.
class StatsScreen extends StatefulWidget {
  /// When true the screen is a tab inside Home (no AppBar, no Scaffold).
  /// When false it is a standalone route with its own Scaffold.
  final bool embedded;
  const StatsScreen({super.key, this.embedded = false});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  final _storage = StorageService();
  int _streak = 0;
  int _best = 0;
  int _totalPushUps = 0;
  int _totalAlarms = 0;
  int _dailyGoal = 10;
  bool _sensorMode = false;
  bool _cameraCounting = true;
  bool _tapBackup = true;
  Map<DateTime, int> _daily = {};
  String? _permissionMessage;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final streak = await _storage.loadStreak();
    final best = await _storage.loadBestStreak();
    final total = await _storage.loadTotalPushUps();
    final alarms = await _storage.loadTotalAlarmsCompleted();
    final goal = await _storage.loadDailyGoal();
    final sensor = await _storage.loadSensorMode();
    final camera = await _storage.loadCameraCounting();
    final tap = await _storage.loadTapBackup();
    final daily = await _storage.loadDailyPushUps(days: 7);
    final perm = await PermissionService.missingPermissionMessage();
    if (!mounted) return;
    setState(() {
      _streak = streak;
      _best = best;
      _totalPushUps = total;
      _totalAlarms = alarms;
      _dailyGoal = goal;
      _sensorMode = sensor;
      _cameraCounting = camera;
      _tapBackup = tap;
      _daily = daily;
      _permissionMessage = perm;
    });
  }

  @override
  Widget build(BuildContext context) {
    final content = ListView(
      padding: EdgeInsets.fromLTRB(
          16, widget.embedded ? 8 : 16, 16, widget.embedded ? 96 : 24),
      children: [
        if (!widget.embedded)
          Text('Stats & streak', style: Theme.of(context).textTheme.titleLarge),
        if (!widget.embedded) const SizedBox(height: 16),
        _streakHeader(context),
        const SizedBox(height: 24),
        _sectionTitle(context, 'This week'),
        const SizedBox(height: 12),
        _weeklyBars(context),
        const SizedBox(height: 8),
        Text(
          'Push-ups per day, last 7 days. Days with no workout show 0.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 24),
        _sectionTitle(context, 'Totals'),
        const SizedBox(height: 8),
        _statRow(context, Icons.fitness_center, 'Total push-ups', '$_totalPushUps'),
        _statRow(context, Icons.alarm_on, 'Alarms completed', '$_totalAlarms'),
        _statRow(context, Icons.emoji_events_outlined, 'Best streak', '$_best days'),
        const SizedBox(height: 24),
        _sectionTitle(context, 'Daily goal'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [5, 10, 15, 20, 30].map((g) {
            final selected = _dailyGoal == g;
            return ChoiceChip(
              label: Text('$g / day'),
              selected: selected,
              onSelected: (_) async {
                await _storage.setDailyGoal(g);
                await _load();
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 24),
        _sectionTitle(context, 'Counting'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Camera counting'),
          subtitle: const Text(
            'Camera counts only full, correct reps (down elbow <90°, '
            'up elbow >160°, back straight). On-device only.',
          ),
          value: _cameraCounting,
          onChanged: (v) async {
            await _storage.setCameraCounting(v);
            await _load();
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Tap counting backup'),
          subtitle: const Text(
            'Tap for each rep if the light is bad or the phone is '
            'placed wrong. Tap is off while the camera is counting.',
          ),
          value: _tapBackup,
          onChanged: (v) async {
            await _storage.setTapBackup(v);
            await _load();
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Sensor counting (experimental)'),
          subtitle: const Text(
            'Also count reps from phone movement. Off by default — '
            'it can miscount if the phone slides.',
          ),
          value: _sensorMode,
          onChanged: (v) async {
            await _storage.setSensorMode(v);
            await _load();
          },
        ),
        const SizedBox(height: 8),
        _sectionTitle(context, 'Permissions'),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: Icon(
              _permissionMessage == null
                  ? Icons.check_circle
                  : Icons.warning_amber_rounded,
              color: _permissionMessage == null
                  ? Colors.green
                  : Theme.of(context).colorScheme.error,
            ),
            title: Text(
              _permissionMessage ??
                  'Notifications and exact alarms are on.',
            ),
            subtitle: _permissionMessage == null
                ? const Text('Your alarms should ring on time.')
                : const Text('Tap to open Settings and fix it.'),
            trailing: _permissionMessage == null
                ? null
                : const Icon(Icons.chevron_right),
            onTap: _permissionMessage == null
                ? null
                : () async {
                    await PermissionService.openExactAlarmSettings();
                    await _load();
                  },
          ),
        ),
        const SizedBox(height: 24),
        Card(
          child: const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Tip: for camera counting, put the phone on the floor '
              'to your side, 1.5–2 m away, with your full body in '
              'frame and good light. Only full reps count — half reps '
              'do not. In the dark, use the tap backup instead.',
            ),
          ),
        ),
      ],
    );

    if (widget.embedded) return content;
    return Scaffold(
      appBar: AppBar(title: const Text('Stats & streak')),
      body: SafeArea(child: content),
    );
  }

  Widget _sectionTitle(BuildContext context, String text) {
    return Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
            letterSpacing: 1.2,
            fontWeight: FontWeight.w700,
          ),
    );
  }

  Widget _streakHeader(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        StreakRing(streak: _streak, best: _best),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$_streak day streak',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 2),
              Text(
                _streak == 0
                    ? 'Finish one morning challenge to start your streak.'
                    : _streak >= 7
                        ? 'A full week. Keep it going.'
                        : '${7 - _streak} more day${7 - _streak == 1 ? '' : 's'} to a full week.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurface.withOpacity(0.62),
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                'Best: $_best days',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _weeklyBars(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final entries = _daily.entries.toList();
    if (entries.isEmpty) {
      return const Text('No workouts yet this week.');
    }
    final maxValue =
        entries.map((e) => e.value).fold<int>(1, (a, b) => a > b ? a : b);
    const dayLetters = {1: 'M', 2: 'T', 3: 'W', 4: 'T', 5: 'F', 6: 'S', 7: 'S'};
    final today = DateTime.now();
    final todayKey = DateTime(today.year, today.month, today.day);
    return SizedBox(
      height: 120,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: entries.map((e) {
          final isToday = e.key == todayKey;
          final height = 8.0 + (e.value / maxValue) * 72.0;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    '${e.value}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: e.value > 0
                          ? scheme.onSurface
                          : scheme.onSurface.withOpacity(0.38),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    height: height,
                    decoration: BoxDecoration(
                      color: e.value > 0
                          ? scheme.primary
                          : scheme.outline.withOpacity(0.5),
                      borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4)),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    dayLetters[e.key.weekday] ?? '',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
                      color: isToday
                          ? scheme.primary
                          : scheme.onSurface.withOpacity(0.62),
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _statRow(
      BuildContext context, IconData icon, String label, String value) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(icon),
        title: Text(label),
        trailing: Text(
          value,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
