import 'package:flutter/material.dart';
import '../models/alarm.dart';
import '../services/alarm_service.dart';
import '../services/permission_service.dart';
import '../services/storage_service.dart';
import '../widgets/alarm_card.dart';
import 'set_alarm_screen.dart';
import 'stats_screen.dart';

/// Home — the screen the user sees every morning.
///
/// Layout (top to bottom, 8pt grid, 16dp side margins):
///   1. "Next alarm" hero — ONE dominant element: the huge time,
///      "Tomorrow · 6:30 AM", and "Rings in 7h 12m". Nothing else
///      competes with it. This is the hierarchy Alarmy / Google Clock
///      use: the next ring is the whole point of opening the app.
///   2. Permission banner — only when something is missing. Hidden
///      otherwise; a healthy app shows no warnings.
///   3. Alarm list — dense rows, not big cards. Time is the biggest
///      thing in each row. Swipe left to delete, tap to edit.
///   4. Bottom navigation (Alarm / Stats) + one FAB: "Add alarm".
///      One screen, one job.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _storage = StorageService();
  List<AlarmItem> _alarms = [];
  int _streak = 0;
  int _totalPushUps = 0;
  int _dailyGoal = 10;
  int _tab = 0;
  String? _permissionMessage;
  bool _permissionChecked = false;

  @override
  void initState() {
    super.initState();
    _load();
    _checkPermissions();
  }

  Future<void> _load() async {
    final alarms = await _storage.loadAlarms();
    final streak = await _storage.loadStreak();
    final total = await _storage.loadTotalPushUps();
    final goal = await _storage.loadDailyGoal();
    if (!mounted) return;
    setState(() {
      _alarms = alarms;
      _streak = streak;
      _totalPushUps = total;
      _dailyGoal = goal;
    });
  }

  Future<void> _checkPermissions() async {
    // Ask once, on first launch. If the user denies, we do not ask
    // again on every open — the banner below is the only reminder.
    final granted = await PermissionService.notificationsGranted();
    if (!granted) {
      await PermissionService.requestNotifications();
    }
    final message = await PermissionService.missingPermissionMessage();
    if (!mounted) return;
    setState(() {
      _permissionMessage = message;
      _permissionChecked = true;
    });
  }

  Future<void> _fixPermissions() async {
    final notif = await PermissionService.notificationsGranted();
    if (!notif) {
      final ok = await PermissionService.requestNotifications();
      if (!ok) {
        // The user said no twice — Android now requires Settings.
        await PermissionService.openExactAlarmSettings();
      }
    } else {
      await PermissionService.openExactAlarmSettings();
    }
    final message = await PermissionService.missingPermissionMessage();
    if (!mounted) return;
    setState(() => _permissionMessage = message);
  }

  Future<void> _save(List<AlarmItem> alarms) async {
    await _storage.saveAlarms(alarms);
    await AlarmService.cancelAll();
    await AlarmService.scheduleAll(alarms);
    await _load();
  }

  int _nextId() {
    if (_alarms.isEmpty) return 1;
    return _alarms.map((a) => a.id).reduce((a, b) => a > b ? a : b) + 1;
  }

  Future<void> _openAdd() async {
    final result = await Navigator.push<AlarmItem>(
      context,
      MaterialPageRoute(
        builder: (_) => SetAlarmScreen(nextId: _nextId()),
      ),
    );
    if (result != null) {
      await _save([..._alarms, result]);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Alarm set for ${result.dayWord(AlarmService.nextOccurrence(result))} '
              '${result.timeLabel} — ${AlarmItem.ringsInLabel(AlarmService.nextOccurrence(result))}.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _openEdit(AlarmItem alarm) async {
    final result = await Navigator.push<AlarmItem>(
      context,
      MaterialPageRoute(
        builder: (_) => SetAlarmScreen(
          nextId: alarm.id,
          existing: alarm,
          onDelete: () async {
            await AlarmService.cancelAlarm(alarm.id);
            await _save(_alarms.where((a) => a.id != alarm.id).toList());
          },
        ),
      ),
    );
    // null = cancelled, or deleted via onDelete (storage already updated).
    if (result == null) {
      await _load();
      return;
    }
    final updated = _alarms.map((a) => a.id == result.id ? result : a).toList();
    await _save(updated);
  }

  Future<void> _toggle(AlarmItem alarm, bool enabled) async {
    final updated = _alarms
        .map((a) => a.id == alarm.id ? a.copyWith(enabled: enabled) : a)
        .toList();
    await _save(updated);
  }

  Future<void> _delete(AlarmItem alarm) async {
    await AlarmService.cancelAlarm(alarm.id);
    final updated = _alarms.where((a) => a.id != alarm.id).toList();
    await _save(updated);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Alarm ${alarm.timeLabel} deleted'),
          action: SnackBarAction(
            label: 'UNDO',
            onPressed: () async {
              await _save([...updated, alarm]);
            },
          ),
        ),
      );
    }
  }

  Future<bool> _confirmDelete(AlarmItem alarm) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete alarm?'),
        content: Text(
          '${alarm.timeLabel} · ${alarm.repeatLabel} will not ring again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('KEEP IT'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('DELETE'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _testRing(AlarmItem alarm) async {
    await Navigator.pushNamed(context, '/ringing', arguments: alarm);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final enabled = _alarms.where((a) => a.enabled).toList()
      ..sort((a, b) => AlarmService.nextOccurrence(a)
          .compareTo(AlarmService.nextOccurrence(b)));
    final next = enabled.isNotEmpty ? enabled.first : null;
    final nextTime =
        next != null ? AlarmService.nextOccurrence(next) : null;

    final body = _tab == 0
        ? _buildAlarmTab(theme, scheme, next, nextTime)
        : const StatsScreen(embedded: true);

    return Scaffold(
      body: SafeArea(child: body),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.alarm),
            selectedIcon: Icon(Icons.alarm),
            label: 'Alarms',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart),
            label: 'Stats',
          ),
        ],
      ),
      floatingActionButton: _tab == 0
          ? FloatingActionButton.extended(
              onPressed: _openAdd,
              icon: const Icon(Icons.add),
              label: const Text('Add alarm'),
            )
          : null,
    );
  }

  Widget _buildAlarmTab(ThemeData theme, ColorScheme scheme, AlarmItem? next,
      DateTime? nextTime) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        // Header: date + streak, small. The hero below is the focus.
        Row(
          children: [
            Text(
              _todayLabel(),
              style: theme.textTheme.titleMedium,
            ),
            const Spacer(),
            Icon(Icons.local_fire_department,
                size: 18, color: scheme.primary),
            const SizedBox(width: 4),
            Text(
              '$_streak day streak',
              style: theme.textTheme.labelLarge,
            ),
          ],
        ),
        const SizedBox(height: 24),
        // Hero: the next alarm. One dominant element.
        if (next != null && nextTime != null) ...[
          Text(
            'NEXT ALARM',
            style: theme.textTheme.labelMedium?.copyWith(
              letterSpacing: 1.2,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            next.timeLabel,
            style: theme.textTheme.displayLarge,
          ),
          const SizedBox(height: 4),
          Text(
            '${next.dayWord(nextTime)}  ·  ${AlarmItem.ringsInLabel(nextTime)}'
            '${next.label.isNotEmpty ? '  ·  ${next.label}' : ''}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurface.withOpacity(0.62),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.fitness_center,
                  size: 16, color: scheme.primary),
              const SizedBox(width: 6),
              Text(
                '${next.pushUpCount} push-ups to stop it — no snooze',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ] else ...[
          Text(
            'No alarm set',
            style: theme.textTheme.displayMedium,
          ),
          const SizedBox(height: 4),
          Text(
            'Set your first alarm and the push-ups will do the waking up.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurface.withOpacity(0.62),
            ),
          ),
        ],
        const SizedBox(height: 24),
        // Permission banner — only when something is missing.
        if (_permissionChecked && _permissionMessage != null)
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.error.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: scheme.error.withOpacity(0.4)),
            ),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded,
                    color: scheme.error, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _permissionMessage!,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                TextButton(
                  onPressed: _fixPermissions,
                  child: const Text('FIX'),
                ),
              ],
            ),
          ),
        // List header: count + total, small and factual.
        if (_alarms.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '${_alarms.length} alarm${_alarms.length == 1 ? '' : 's'}'
              '  ·  $_totalPushUps push-ups done  ·  Goal $_dailyGoal/day',
              style: theme.textTheme.bodySmall,
            ),
          ),
        if (_alarms.isEmpty) ...[
          const SizedBox(height: 16),
          Center(
            child: Column(
              children: [
                Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.alarm_add,
                      size: 44, color: scheme.primary),
                ),
                const SizedBox(height: 16),
                Text(
                  'Your mornings start here',
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  'Pick a time, pick your push-ups,\nand the alarm will not let you snooze.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface.withOpacity(0.62),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _openAdd,
                  icon: const Icon(Icons.add),
                  label: const Text('Set your first alarm'),
                ),
              ],
            ),
          ),
        ],
        ..._alarms.map(
          (alarm) => Dismissible(
            key: ValueKey(alarm.id),
            direction: DismissDirection.endToStart,
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 20),
              decoration: BoxDecoration(
                color: scheme.error,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.delete, color: Colors.white),
            ),
            confirmDismiss: (_) => _confirmDelete(alarm),
            onDismissed: (_) => _delete(alarm),
            child: AlarmCard(
              alarm: alarm,
              onTap: () => _openEdit(alarm),
              onTest: () => _testRing(alarm),
              onToggle: (v) => _toggle(alarm, v),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'How it works: set a time — the alarm rings — do your push-ups '
          'by tapping the screen for each one, phone on the floor — the '
          'alarm stops only when you finish. Swipe an alarm left to delete it.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  String _todayLabel() {
    final now = DateTime.now();
    const weekdays = {
      1: 'Monday',
      2: 'Tuesday',
      3: 'Wednesday',
      4: 'Thursday',
      5: 'Friday',
      6: 'Saturday',
      7: 'Sunday'
    };
    const months = {
      1: 'Jan',
      2: 'Feb',
      3: 'Mar',
      4: 'Apr',
      5: 'May',
      6: 'Jun',
      7: 'Jul',
      8: 'Aug',
      9: 'Sep',
      10: 'Oct',
      11: 'Nov',
      12: 'Dec'
    };
    return '${weekdays[now.weekday]}, ${months[now.month]} ${now.day}';
  }
}
