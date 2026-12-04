import 'package:flutter/material.dart';
import '../services/permission_service.dart';
import '../services/storage_service.dart';

/// Menu tab — settings, permissions and about.
/// Shows the Logo F asset, the ASO name, and the permission status
/// (with a Fix action that opens Settings). No account, no API, offline.
class MenuScreen extends StatefulWidget {
  final bool embedded;
  const MenuScreen({super.key, this.embedded = false});

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  final _storage = StorageService();
  bool _cameraCounting = true;
  bool _tapBackup = true;
  String? _permissionMessage;
  bool _exactOk = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final camera = await _storage.loadCameraCounting();
    final tap = await _storage.loadTapBackup();
    final perm = await PermissionService.missingPermissionMessage();
    final exact = await PermissionService.exactAlarmGranted();
    if (!mounted) return;
    setState(() {
      _cameraCounting = camera;
      _tapBackup = tap;
      _permissionMessage = perm;
      _exactOk = exact;
      // Camera permission is requested on the ringing screen.
    });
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
              child: Image.asset('assets/logo_f.png', width: 64, height: 64),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Push-Up Alarm',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    'Push-Up Alarm - Wake Up Fit',
                    style: TextStyle(color: Colors.white54, fontSize: 13),
                  ),
                  Text(
                    'Version 1.1.0 (v3) • Offline • No account',
                    style: TextStyle(color: Colors.white38, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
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
        const SizedBox(height: 16),
        _sectionTitle(theme, 'Permissions'),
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
            subtitle: Text(
              _exactOk
                  ? 'Your alarms should ring on time.'
                  : 'Tap to open Settings and turn them on. The warning '
                      'hides automatically once they are on.',
            ),
            trailing: _exactOk ? null : const Icon(Icons.chevron_right),
            onTap: _exactOk
                ? null
                : () async {
                    await PermissionService.openExactAlarmSettings();
                    await _load();
                  },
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
            title: Text(
              _permissionMessage ?? 'Notifications are on.',
            ),
            subtitle: const Text('Camera permission is asked when an alarm rings.'),
          ),
        ),
        const SizedBox(height: 24),
        _sectionTitle(theme, 'About'),
        const SizedBox(height: 8),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Push-Up Alarm - Wake Up Fit. Set a time, do your push-ups '
              'or squats, and the alarm stops only when you finish. '
              'Camera counting runs on-device only — no video is uploaded '
              'or saved. Alarms, streaks and stats stay on your phone.',
            ),
          ),
        ),
      ],
    );
    if (widget.embedded) return content;
    return Scaffold(
      appBar: AppBar(title: const Text('Menu')),
      body: SafeArea(child: content),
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
