import 'package:flutter/material.dart';
import '../models/alarm.dart';
import '../services/alarm_service.dart';
import '../services/permission_service.dart';
import '../services/storage_service.dart';

/// Settings — v4, replaces the old Menu tab.
///
/// Sections:
///   * Time & display — 12h / 24h format (applies to every alarm
///     time in the app), default camera (front/back), default
///     difficulty for new alarms.
///   * Counting — camera counting, tap backup, sensor (experimental).
///   * Voice coach — on/off, Hindi / English.
///   * Alarm reliability — exact alarms, battery optimisation,
///     notifications, and a 1-minute test alarm that rings a REAL
///     notification with the app closed (the v3 failure, testable).
///   * Danger zone — reset all data (alarms, streaks, stats).
///   * About — PushAlarm, version, offline, no account.
///
/// After the exact-alarm permission is granted, every alarm is
/// re-scheduled immediately — v3 scheduled once and never re-tried.
class SettingsScreen extends StatefulWidget {
  final bool embedded;
  const SettingsScreen({super.key, this.embedded = false});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _storage = StorageService();
  bool _use24Hour = true;
  bool _defaultFrontCamera = true;
  String _defaultDifficulty = 'normal';
  bool _cameraCounting = true;
  bool _tapBackup = true;
  bool _sensorMode = false;
  bool _voiceEnabled = true;
  String _voiceLang = 'hi-IN';
  bool _exactOk = false;
  bool _batteryExempt = false;
  String? _permissionMessage;
  String _testMessage = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final use24 = await _storage.loadUse24Hour();
    final front = await _storage.loadDefaultFrontCamera();
    final diff = await _storage.loadDefaultDifficulty();
    final camera = await _storage.loadCameraCounting();
    final tap = await _storage.loadTapBackup();
    final sensor = await _storage.loadSensorMode();
    final voice = await _storage.loadVoiceEnabled();
    final lang = await _storage.loadVoiceLanguage();
    final exact = await PermissionService.exactAlarmGranted();
    final battery = await PermissionService.batteryOptimisationExempt();
    final perm = await PermissionService.missingPermissionMessage();
    if (!mounted) return;
    setState(() {
      _use24Hour = use24;
      _defaultFrontCamera = front;
      _defaultDifficulty = diff;
      _cameraCounting = camera;
      _tapBackup = tap;
      _sensorMode = sensor;
      _voiceEnabled = voice;
      _voiceLang = lang;
      _exactOk = exact;
      _batteryExempt = battery;
      _permissionMessage = perm;
    });
  }

  /// Re-schedule every stored alarm (call after a permission change).
  Future<void> _rescheduleAll() async {
    final alarms = await _storage.loadAlarms();
    await AlarmService.cancelAll();
    await AlarmService.scheduleAll(alarms);
  }

  Future<void> _fixExactAlarm() async {
    setState(() => _busy = true);
    final ok = await PermissionService.requestExactAlarm();
    if (ok) await _rescheduleAll();
    setState(() => _busy = false);
    await _load();
    if (mounted && ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Exact alarms on — alarms re-scheduled.')),
      );
    }
  }

  Future<void> _fixBattery() async {
    await PermissionService.requestBatteryExemption();
    await _load();
  }

  Future<void> _testAlarm() async {
    setState(() => _busy = true);
    final alarms = await _storage.loadAlarms();
    final probe = alarms.isNotEmpty
        ? alarms.firstWhere((a) => a.enabled, orElse: () => alarms.first)
        : AlarmItem(
            id: 999999,
            hour: DateTime.now().hour,
            minute: DateTime.now().minute,
            pushUpCount: 5,
            enabled: true,
          );
    final ok = await AlarmService.scheduleTestAlarm(probe);
    setState(() {
      _busy = false;
      _testMessage = ok
          ? 'Test alarm set — close the app now. It will ring in 1 minute.'
          : 'Exact alarms are off — turn them on above first, or the test will be late.';
    });
  }

  Future<void> _resetData() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Reset all data?'),
        content: const Text(
            'This deletes every alarm, your streak, totals and all settings. This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reset everything'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    await AlarmService.cancelAll();
    await _storage.resetAllData();
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('All data reset.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = ListView(
      padding: EdgeInsets.fromLTRB(
          16, widget.embedded ? 8 : 16, 16, widget.embedded ? 110 : 24),
      children: [
        Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.asset('assets/logo.png', width: 64, height: 64),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'PushAlarm',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    'One word. One job: wake up fit.',
                    style: TextStyle(color: Colors.white54, fontSize: 13),
                  ),
                  Text(
                    'Version 1.2.0 (v4) • Offline • No account',
                    style: TextStyle(color: Colors.white38, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        _sectionTitle(theme, 'Time & display'),
        const SizedBox(height: 8),
        _settingRow(
          'Time format',
          'Applies to every alarm time in the app.',
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('24-hour')),
              ButtonSegment(value: false, label: Text('12-hour')),
            ],
            selected: {_use24Hour},
            onSelectionChanged: (s) async {
              await _storage.setUse24Hour(s.first);
              await _load();
            },
            showSelectedIcon: false,
          ),
        ),
        _settingRow(
          'Default camera',
          'Front = phone in front of you (recommended). Back = side view.',
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('Front')),
              ButtonSegment(value: false, label: Text('Back')),
            ],
            selected: {_defaultFrontCamera},
            onSelectionChanged: (s) async {
              await _storage.setDefaultFrontCamera(s.first);
              await _load();
            },
            showSelectedIcon: false,
          ),
        ),
        _settingRow(
          'Default difficulty',
          'For new alarms. Easy = looser counting, Hard = strict.',
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'easy', label: Text('Easy')),
              ButtonSegment(value: 'normal', label: Text('Normal')),
              ButtonSegment(value: 'hard', label: Text('Hard')),
            ],
            selected: {_defaultDifficulty},
            onSelectionChanged: (s) async {
              await _storage.setDefaultDifficulty(s.first);
              await _load();
            },
            showSelectedIcon: false,
          ),
        ),
        const SizedBox(height: 16),
        _sectionTitle(theme, 'Counting'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Camera counting'),
          subtitle: const Text('Count only full, correct reps with the camera.'),
          value: _cameraCounting,
          onChanged: (v) async {
            await _storage.setCameraCounting(v);
            await _load();
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Tap counting backup'),
          subtitle: const Text('Tap for each rep if the camera cannot count.'),
          value: _tapBackup,
          onChanged: (v) async {
            await _storage.setTapBackup(v);
            await _load();
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Sensor counting (experimental)'),
          subtitle: const Text('Count from phone movement. Off by default.'),
          value: _sensorMode,
          onChanged: (v) async {
            await _storage.setSensorMode(v);
            await _load();
          },
        ),
        const SizedBox(height: 16),
        _sectionTitle(theme, 'Voice coach'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Voice coach'),
          subtitle: const Text('Spoken feedback during push-ups.'),
          value: _voiceEnabled,
          onChanged: (v) async {
            await _storage.setVoiceEnabled(v);
            await _load();
          },
        ),
        if (_voiceEnabled)
          _settingRow(
            'Voice language',
            'Hindi first, English fallback if Hindi is not installed.',
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'hi-IN', label: Text('Hindi')),
                ButtonSegment(value: 'en-IN', label: Text('English')),
              ],
              selected: {_voiceLang},
              onSelectionChanged: (s) async {
                await _storage.setVoiceLanguage(s.first);
                await _load();
              },
              showSelectedIcon: false,
            ),
          ),
        const SizedBox(height: 16),
        _sectionTitle(theme, 'Alarm reliability'),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: Icon(
              _exactOk ? Icons.check_circle : Icons.warning_amber_rounded,
              color: _exactOk
                  ? Colors.green
                  : Theme.of(context).colorScheme.error,
            ),
            title: Text(_exactOk
                ? 'Exact alarms are on.'
                : 'Exact alarms are off — the alarm may ring late.'),
            subtitle: const Text(
                'Android 14 turns this off by default. Without it the alarm only fires when you open the app.'),
            trailing: _busy
                ? const SizedBox(
                    width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : _exactOk
                    ? null
                    : const Icon(Icons.chevron_right),
            onTap: _exactOk ? null : _fixExactAlarm,
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: Icon(
              _batteryExempt ? Icons.check_circle : Icons.warning_amber_rounded,
              color: _batteryExempt
                  ? Colors.green
                  : Theme.of(context).colorScheme.error,
            ),
            title: Text(_batteryExempt
                ? 'Battery optimisation: exempt.'
                : 'Battery optimisation: not exempt.'),
            subtitle: const Text(
                'Samsung / Xiaomi kill background apps. Exempt PushAlarm so the alarm survives.'),
            trailing:
                _batteryExempt ? null : const Icon(Icons.chevron_right),
            onTap: _batteryExempt ? null : _fixBattery,
          ),
        ),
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
            title: Text(_permissionMessage ?? 'Notifications are on.'),
            subtitle: const Text('Camera permission is asked when an alarm rings.'),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: const Icon(Icons.bug_report_outlined,
                color: Color(0xFFFFB300)),
            title: const Text('Test alarm (1 minute)'),
            subtitle: Text(_testMessage.isEmpty
                ? 'Rings a real notification in 1 minute. Close the app to test it.'
                : _testMessage),
            trailing: _busy
                ? const SizedBox(
                    width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.play_arrow),
            onTap: _busy ? null : _testAlarm,
          ),
        ),
        const SizedBox(height: 16),
        _sectionTitle(theme, 'Danger zone'),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: const Icon(Icons.delete_forever,
                color: Color(0xFFF2500E)),
            title: const Text('Reset all data'),
            subtitle: const Text('Delete every alarm, streak and stat.'),
            onTap: _resetData,
          ),
        ),
        const SizedBox(height: 24),
        _sectionTitle(theme, 'About'),
        const SizedBox(height: 8),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'PushAlarm. Set a time, do your push-ups or squats, and '
              'the alarm stops only when you finish. Camera counting '
              'runs on-device only — no video is uploaded or saved. '
              'Alarms, streaks and stats stay on your phone. If the '
              'app is force-stopped in Android Settings, Android '
              'cancels its alarms — no app can fix that; just open '
              'the app again.',
            ),
          ),
        ),
      ],
    );
    if (widget.embedded) return content;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(child: content),
    );
  }

  Widget _settingRow(String title, String subtitle, Widget control) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(subtitle,
              style: const TextStyle(color: Colors.white54, fontSize: 13)),
          const SizedBox(height: 8),
          control,
        ],
      ),
    );
  }

  Widget _sectionTitle(ThemeData theme, String text) {
    return Text(
      text.toUpperCase(),
      style: theme.textTheme.labelMedium?.copyWith(
        letterSpacing: 1.2,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}
