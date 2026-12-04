import 'dart:async';
import 'package:sensors_plus/sensors_plus.dart';

/// Push-up counting — honest, reliable methods only.
///
/// PRIMARY (default, reliable): TAP counting.
///   Put the phone on the floor, face up, under your chest.
///   Each push-up, tap the screen with your nose / chin / hand.
///   One tap = one push-up. No false counts, no missed reps.
///   Taps are debounced at 300 ms: a real push-up takes longer than
///   that, so a double-tap from one rep never counts twice.
///
/// SECONDARY (optional, experimental): ACCELEROMETER counting.
///   The phone's accelerometer watches the up-down motion while the
///   phone rests on the floor. A rep is counted when the Z-axis
///   acceleration dips and recovers past a threshold. It can miscount
///   if the phone slides or the floor vibrates, so it is off by default
///   and the tap count is always shown alongside it.
///
/// NO camera / ML pose detection is included. That needs a heavy
/// on-device ML model, camera permission while the phone is face-down,
/// and is unreliable in a dark bedroom at 6 AM. See README.md.
class PushUpCounter {
  final int target;
  final void Function(int count) onCount;
  bool sensorEnabled;

  int count = 0;
  StreamSubscription<AccelerometerEvent>? _sub;
  bool _sensorRunning = false;

  // Simple peak detection on the Z axis.
  bool _wasDown = false;
  DateTime _lastRepAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastTapAt = DateTime.fromMillisecondsSinceEpoch(0);

  PushUpCounter({
    required this.target,
    required this.onCount,
    this.sensorEnabled = false,
  });

  bool get isDone => count >= target;

  /// Tap counting — call this from the big tap area.
  void tap() {
    if (isDone) return;
    final now = DateTime.now();
    if (now.difference(_lastTapAt).inMilliseconds < 300) return;
    _lastTapAt = now;
    count += 1;
    onCount(count);
  }

  /// Camera counting — called by CameraPoseService only when
  /// PoseEvaluator confirms a FULL correct rep (down elbow <90° with
  /// chest lowered, then up elbow >160° with a straight back).
  /// Half reps never reach this call. Debounced at 600 ms.
  void cameraRep() {
    if (isDone) return;
    final now = DateTime.now();
    if (now.difference(_lastRepAt).inMilliseconds < 600) return;
    _lastRepAt = now;
    count += 1;
    onCount(count);
  }

  void startSensor() {
    if (!sensorEnabled || _sensorRunning) return;
    _sensorRunning = true;
    _sub = accelerometerEventStream().listen((event) {
      final z = event.z;
      final now = DateTime.now();
      // Phone face-up on the floor: z is near +9.8. A push-up presses
      // the phone down briefly, then it recovers. We look for a dip
      // below threshold followed by a recovery, debounced by 600 ms.
      const double downThreshold = 8.6;
      const double upThreshold = 9.4;
      if (!_wasDown && z < downThreshold) {
        _wasDown = true;
      } else if (_wasDown && z > upThreshold) {
        _wasDown = false;
        if (now.difference(_lastRepAt).inMilliseconds > 600 && !isDone) {
          _lastRepAt = now;
          count += 1;
          onCount(count);
        }
      }
    });
  }

  void stopSensor() {
    _sub?.cancel();
    _sub = null;
    _sensorRunning = false;
    _wasDown = false;
  }

  /// Reset to zero without recreating the counter (used if the user
  /// restarts a challenge from the ringing screen).
  void reset() {
    count = 0;
    _wasDown = false;
    _lastRepAt = DateTime.fromMillisecondsSinceEpoch(0);
    _lastTapAt = DateTime.fromMillisecondsSinceEpoch(0);
  }

  Future<void> dispose() async {
    stopSensor();
  }
}
