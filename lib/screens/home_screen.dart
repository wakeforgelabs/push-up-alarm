import 'package:flutter/material.dart';
import '../models/alarm.dart';
import '../services/alarm_service.dart';
import '../services/permission_service.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/alarm_card.dart';
import 'settings_screen.dart';
import 'set_alarm_screen.dart';
import 'stats_screen.dart';

/// Home shell v3 — UI v2 (approved preview).
///
/// Bottom nav: Alarms / Progress / Settings. Centre + button on the
/// Alarms tab (big red/orange circle, floating above the nav).
/// Alarms tab: "Alarms — N" header, dark cards with orange border, big
/// 24h time, chips, "Next: in …", toggle + trash on every card.
///
/// FIX warning (exact alarms) — the rule Jeetu asked for:
///   * The banner + FIX button exist ONLY while the exact-alarm
///     permission is OFF.
///   * When the user turns it on in Settings and comes back, the app
///     re-checks (on resume AND after returning from Settings) and the
///     banner hides automatically. No FIX button remains.
///   * A healthy app shows no warning at all.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final _storage = StorageService();
  List<AlarmItem> _alarms = [];
  int _streak = 0;
  int _totalPushUps = 0;
  int _tab = 0;
  bool? _exactAlarmOk; // null = not checked yet.
  bool _permissionChecked = false;
  bool _use24Hour = true; // Settings: 12h / 24h.

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _checkPermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back from Settings (or anywhere) — re-check so the FIX
    // banner hides the moment exact alarms are turned on.
    if (state == AppLifecycleState.resumed) {
      // v4: re-check exact alarms AND re-schedule all alarms on
      // every resume — if the user just granted the permission in
      // Settings, the alarms must be re-armed immediately.
      _checkExactAlarm();
      _rescheduleAll();
      _loadTimeFormat();
    }
  }

  Future<void> _load() async {
    final alarms = await _storage.loadAlarms();
    final streak = await _storage.loadStreak();
    final total = await _storage.loadTotalPushUps();
    final use24 = await _storage.loadUse24Hour();
    if (!mounted) return;
    setState(() {
      _alarms = alarms;
      _streak = streak;
      _totalPushUps = total;
      _use24Hour = use24;
    });
  }

  Future<void> _loadTimeFormat() async {
    final use24 = await _storage.loadUse24Hour();
    if (!mounted) return;
    setState(() => _use24Hour = use24);
  }

  Future<void> _rescheduleAll() async {
    final alarms = await _storage.loadAlarms();
    await AlarmService.cancelAll();
    await AlarmService.scheduleAll(alarms);
  }

  Future<void> _checkPermissions() async {
    final granted = await PermissionService.notificationsGranted();
    if (!granted) {
      await PermissionService.requestNotifications();
    }
    await _checkExactAlarm();
  }

  Future<void> _checkExactAlarm() async {
    final ok = await PermissionService.exactAlarmGranted();
    if (!mounted) return;
    setState(() {
      _exactAlarmOk = ok;
      _permissionChecked = true;
    });
  }

  /// FIX: open system Settings, then re-check. The banner hides itself
  /// once the permission is on — the user never has to dismiss it.
  Future<void> _fixExactAlarm() async {
    await PermissionService.openExactAlarmSettings();
    await _checkExactAlarm();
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
              '${result.timeDisplay(_use24Hour)} — ${AlarmItem.ringsInLabel(AlarmService.nextOccurrence(result))}.',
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
    if (result == null) {
      await _load();
      return;
    }
    final updated =
        _alarms.map((a) => a.id == result.id ? result : a).toList();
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
          content: Text('Alarm ${alarm.timeDisplay(_use24Hour)} deleted'),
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

  /// Trash icon or swipe-left — always asks first.
  Future<void> _askDelete(AlarmItem alarm) async {
    if (await confirmDeleteAlarm(context, alarm, use24Hour: _use24Hour)) {
      await _delete(alarm);
    }
  }

  Future<void> _testRing(AlarmItem alarm) async {
    await Navigator.pushNamed(context, '/ringing', arguments: alarm);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    Widget body;
    switch (_tab) {
      case 1:
        body = const StatsScreen(embedded: true);
        break;
      case 2:
        body = const SettingsScreen(embedded: true);
        break;
      default:
        body = _buildAlarmTab(theme, scheme);
    }

    return Scaffold(
      body: SafeArea(child: body),
      floatingActionButton: _tab == 0
          ? Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: AppTheme.primaryGradient,
                boxShadow: [
                  BoxShadow(
                    color: Color(0x66F2500E),
                    blurRadius: 16,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: FloatingActionButton(
                onPressed: _openAdd,
                backgroundColor: Colors.transparent,
                elevation: 0,
                tooltip: 'Add alarm',
                child: const Icon(Icons.add, size: 32, color: Colors.white),
              ),
            )
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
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
            icon: Icon(Icons.trending_up_outlined),
            selectedIcon: Icon(Icons.trending_up),
            label: 'Progress',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  Widget _buildAlarmTab(ThemeData theme, ColorScheme scheme) {
    final showFixBanner = _permissionChecked && _exactAlarmOk == false;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
      children: [
        Row(
          children: [
            Text(
              'Alarms — ${_alarms.length}',
              style: theme.textTheme.headlineLarge?.copyWith(fontSize: 30),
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
        const SizedBox(height: 8),
        Text(
          '$_totalPushUps push-ups done so far',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        // FIX banner: ONLY while exact alarms are off. It hides itself
        // the moment the permission is granted (see _checkExactAlarm).
        if (showFixBanner)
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
                const Expanded(
                  child: Text(
                    'Exact alarms are off — the alarm may ring late.',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
                TextButton(
                  onPressed: _fixExactAlarm,
                  child: const Text('FIX'),
                ),
              ],
            ),
          ),
        if (_alarms.isEmpty) ...[
          const SizedBox(height: 32),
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
                Text('No alarm set', style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  'Set your first alarm and the push-ups\nwill do the waking up.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface.withOpacity(0.62),
                  ),
                ),
                const SizedBox(height: 16),
                GradientButton(
                  label: 'Set your first alarm',
                  icon: Icons.add,
                  onPressed: _openAdd,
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
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.delete, color: Colors.white),
            ),
            // Swipe-left asks first — a swipe alone never deletes.
            confirmDismiss: (_) =>
                confirmDeleteAlarm(context, alarm, use24Hour: _use24Hour),
            onDismissed: (_) => _delete(alarm),
            child: AlarmCard(
              alarm: alarm,
              use24Hour: _use24Hour,
              onTap: () => _openEdit(alarm),
              onTest: () => _testRing(alarm),
              onToggle: (v) => _toggle(alarm, v),
              onDelete: () => _askDelete(alarm),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'How it works: set a time — the alarm rings — the camera '
          'counts your push-ups, only full reps count — the alarm stops '
          'only when you finish. Swipe an alarm left, or tap its trash '
          'icon, to delete it.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}
