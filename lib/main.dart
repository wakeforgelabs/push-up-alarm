import 'package:flutter/material.dart';
import 'screens/home_screen.dart';
import 'screens/alarm_ringing_screen.dart';
import 'screens/stats_screen.dart';
import 'services/alarm_service.dart';
import 'services/storage_service.dart';
import 'models/alarm.dart';
import 'theme/app_theme.dart';

/// Global navigator key so a notification tap can open the ringing
/// screen even when the app was killed — AlarmService calls back
/// through this key, not through a BuildContext that may not exist.
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Initialise each subsystem independently: if notification setup
  // fails on a device, the app still opens instead of crashing on launch.
  try {
    AlarmService.onNotificationTap = _handleNotificationTap;
    await AlarmService.init();
  } catch (_) {
    // Notifications unavailable — alarms will be re-tried from Home.
  }
  // v4: a notification tap when the app was killed is remembered by
  // the background handler; route it once the app is up.
  try {
    await StorageService().loadAlarms().then(
        (stored) => AlarmService.scheduleAll(stored));
  } catch (_) {
    // Scheduling failed (e.g. exact-alarm permission missing) — the
    // home screen shows a banner so the user can fix it.
  }
  runApp(const PushUpAlarmApp());
  // If the app was launched by a notification tap while killed, the
  // background handler stored the payload — route it after the first
  // frame, when the navigator exists.
  final bg = AlarmService.backgroundPayload;
  if (bg != null) {
    AlarmService.backgroundPayload = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _handleNotificationTap(bg);
    });
  }
}

/// Payload is "alarm:<id>". Load that alarm and push the ringing screen.
Future<void> _handleNotificationTap(String? payload) async {
  if (payload == null || !payload.startsWith('alarm:')) return;
  final id = int.tryParse(payload.substring('alarm:'.length));
  if (id == null) return;
  final alarms = await StorageService().loadAlarms();
  AlarmItem? match;
  for (final a in alarms) {
    if (a.id == id) match = a;
  }
  final alarm = match;
  if (alarm == null || !alarm.enabled) return;
  navigatorKey.currentState?.pushNamed('/ringing', arguments: alarm);
}

class PushUpAlarmApp extends StatelessWidget {
  const PushUpAlarmApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      // v4 one-word name: PushAlarm. Launcher label is the same
      // (AndroidManifest android:label="PushAlarm").
      title: 'PushAlarm',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      // v3 is dark-only, matching the approved UI v2 previews.
      theme: AppTheme.dark(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.dark,
      initialRoute: '/',
      routes: {
        '/': (context) => const HomeScreen(),
        '/stats': (context) => const StatsScreen(),
      },
      // Ringing screen is pushed with an AlarmItem argument, so it is
      // handled via onGenerateRoute, not the static routes above.
      onGenerateRoute: (settings) {
        if (settings.name == '/ringing' && settings.arguments is AlarmItem) {
          return MaterialPageRoute(
            builder: (_) =>
                AlarmRingingScreen(alarm: settings.arguments as AlarmItem),
            fullscreenDialog: true,
          );
        }
        return null;
      },
    );
  }
}
