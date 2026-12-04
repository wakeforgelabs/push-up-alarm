import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import '../models/alarm.dart';
import '../services/camera_pose_service.dart';
import '../services/pushup_counter.dart';
import '../services/storage_service.dart';
import '../services/voice_coach.dart';
import '../theme/app_theme.dart';

/// Ringing screen v3 — UI v2 (approved preview).
///
///   Large time + alarm name, "Alarm will only stop after completing
///   N push-ups", Required N card, Camera Body Tracking ON, 0 / N,
///   Get Ready countdown 3, Start Push-ups button, no snooze.
///
/// Camera counting (core):
///   * The camera turns on automatically when the alarm rings.
///   * Phone on the floor to the side, 1.5–2 m away, full body in frame.
///   * ML Kit pose detection (on-device) -> PoseEvaluator: +1 ONLY on a
///     full correct rep (down elbow <90° + chest lowered, up elbow
///     >160° + back straight). Half reps do NOT count.
///   * Voice feedback ("Go lower", "Good form", rep counts).
///   * Counting pauses if the body leaves the frame.
///   * Nothing is uploaded or saved — frames are processed in memory
///     and dropped immediately.
///   * If the camera cannot start (no permission, dark room, no camera)
///     and Tap Counting backup is on, the screen falls back to the tap
///     area instead of blocking the alarm. If tap backup is OFF, the
///     alarm does NOT silently switch to tap mode — it shows a manual
///     "Use tap instead" override button, so the alarm stays stoppable
///     without contradicting the user's setting.
///   * Tap counting is DISABLED while the camera is running, so tapping
///     cannot cheat the count. Reps are also NOT counted during the
///     Get Ready / 3-2-1 countdown — only after "Go".
class AlarmRingingScreen extends StatefulWidget {
  final AlarmItem alarm;
  const AlarmRingingScreen({super.key, required this.alarm});

  @override
  State<AlarmRingingScreen> createState() => _AlarmRingingScreenState();
}

class _AlarmRingingScreenState extends State<AlarmRingingScreen> {
  late PushUpCounter _counter;
  final CameraPoseService _camera = CameraPoseService();
  final VoiceCoach _voice = VoiceCoach();
  bool _done = false;
  bool _finishing = false;
  bool _cameraRunning = false;
  bool _cameraFailed = false;
  bool _tapMode = false; // tap backup, only when camera is not counting.
  bool _started = false; // user tapped Start Push-ups.
  int _countdown = 3;
  Timer? _countdownTimer;
  Timer? _ticker;
  String _feedback = 'Position yourself in camera view to start';
  bool _paused = false;
  int _streak = 0;
  final DateTime _startedAt = DateTime.now();
  Duration _elapsed = Duration.zero;
  double _tapScale = 1.0;

  @override
  void initState() {
    super.initState();
    _counter = PushUpCounter(
      target: widget.alarm.pushUpCount,
      sensorEnabled: false,
      onCount: (count) {
        if (!mounted) return;
        setState(() {});
        _voice.speak('$count');
        if (_counter.isDone) _finish();
      },
    );
    _voice.init();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _elapsed = DateTime.now().difference(_startedAt));
    });
    // Camera auto-on as soon as the alarm rings.
    if (widget.alarm.cameraCounting) {
      _startCamera();
    } else {
      _tapMode = true;
    }
  }

  Future<void> _startCamera() async {
    _camera.onEvaluation = (ev) {
      if (!mounted || !_started) return;
      setState(() {
        _feedback = ev.feedback;
        _paused = ev.paused;
      });
      if (ev.feedback == 'Good form' || ev.feedback == 'Go lower') {
        _voice.speak(ev.feedback);
      }
    };
    // FAIL 1 fix: guard at call time with LIVE state. The camera
    // service can fire onRep at any moment (including during the
    // Get Ready / 3-2-1 countdown, or after the user switched to tap
    // mode), so a bare `_counter.cameraRep()` call would count reps
    // before "Go" and double-count in tap mode. A captured bool would
    // go stale; these fields are read fresh on every callback.
    _camera.onRep = () {
      if (!mounted) return;
      if (!_started || _countdown > 0 || _tapMode || _done) return;
      _counter.cameraRep();
    };
    // FAIL 4 fix: respect the tap-backup toggle. If tap backup is off,
    // do NOT silently force tap mode — show the manual override
    // button instead (see build). The alarm stays stoppable without
    // contradicting the user's setting.
    _camera.onError = (message) {
      if (!mounted) return;
      setState(() {
        _cameraFailed = true;
        _feedback = message;
        if (widget.alarm.tapBackup) _tapMode = true;
      });
    };
    final ok = await _camera.start();
    if (!mounted) return;
    setState(() => _cameraRunning = ok);
    if (!ok) {
      setState(() {
        _cameraFailed = true;
        if (widget.alarm.tapBackup) _tapMode = true;
      });
    }
  }

  void _onStartPressed() {
    if (_started) return;
    setState(() {
      _started = true;
      _countdown = 3;
    });
    _voice.speak('Get ready');
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _countdown -= 1);
      if (_countdown <= 0) {
        timer.cancel();
        // Fresh evaluator state at "Go": any pose seen during the
        // countdown must not leave the rep detector mid-rep, or the
        // first real rep after "Go" could be missed.
        _camera.evaluator.reset();
        _voice.speak('Go');
      }
    });
  }

  /// Switch to tap counting by hand.
  ///
  /// FAIL 2 fix: stop the camera FIRST (await _camera.stop(), which
  /// sets the service's _running flag false so no more onRep can
  /// fire) before enabling tap mode. Previously the camera kept
  /// running after the switch, so one rep could count twice — once
  /// by camera, once by tap — and tap-cheating while the camera ran
  /// was possible. onRep is additionally guarded with !_tapMode
  /// (see _startCamera), so even a late in-flight frame cannot
  /// double-count.
  ///
  /// [force] is only for the manual override shown when the camera
  /// failed and tap backup is OFF (FAIL 4): it lets the user stop
  /// the alarm by hand without silently overriding their setting
  /// in the normal path.
  Future<void> _useTapInstead({bool force = false}) async {
    if (!force && !widget.alarm.tapBackup) return;
    if (_tapMode) return;
    await _camera.stop();
    if (!mounted) return;
    setState(() {
      _cameraRunning = false;
      _tapMode = true;
      _feedback = 'Tap counting — tap for every rep';
    });
  }

  Future<void> _finish() async {
    if (_finishing) return;
    _finishing = true;
    _done = true;
    _ticker?.cancel();
    _countdownTimer?.cancel();
    await _camera.stop();
    await _voice.stop();
    await _counter.dispose();
    final streak =
        await StorageService().recordCompletion(widget.alarm.pushUpCount);
    if (!mounted) return;
    setState(() => _streak = streak);
    await _voice.speak('Done, good morning');
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        icon: const Icon(Icons.check_circle, color: Colors.green, size: 48),
        title: const Text('Done — good morning'),
        content: Text(
          'You did ${widget.alarm.pushUpCount} ${widget.alarm.exerciseLabel.toLowerCase()} '
          'in ${_formatDuration(_elapsed)}.\n'
          'Streak: $streak day${streak == 1 ? '' : 's'}.',
        ),
        actions: [
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pop(context);
            },
            child: const Text('START MY DAY'),
          ),
        ],
      ),
    );
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    if (m > 0) return '${m}m ${s}s';
    return '${s}s';
  }

  void _onTapArea() {
    if (_done || !_tapMode) return;
    setState(() => _tapScale = 0.97);
    Future.delayed(const Duration(milliseconds: 90), () {
      if (mounted) setState(() => _tapScale = 1.0);
    });
    _counter.tap();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _countdownTimer?.cancel();
    _camera.stop();
    _voice.dispose();
    _counter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final remaining = widget.alarm.pushUpCount - _counter.count;
    final progress = _counter.count / widget.alarm.pushUpCount.toDouble();
    final counting = _started && _countdown <= 0;

    return PopScope(
      canPop: false, // back button must not dismiss the alarm.
      child: Scaffold(
        backgroundColor: const Color(0xFF0B0B0F),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.alarm,
                      size: 28, color: Color(0xFFFF7A00)),
                  const SizedBox(width: 8),
                  Text(
                    'Alarm Ringing',
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontSize: 24),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Center(
                child: Text(
                  widget.alarm.time24,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 72,
                    fontWeight: FontWeight.w800,
                    height: 1.0,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Center(
                child: Text(
                  widget.alarm.label.isNotEmpty
                      ? widget.alarm.label.toUpperCase()
                      : 'WAKEEE UPPP!!!',
                  style: const TextStyle(
                    color: Color(0xFFFFB300),
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Center(
                child: Text(
                  'Alarm will only stop after completing '
                  '${widget.alarm.pushUpCount} ${widget.alarm.exerciseLabel.toLowerCase()}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ),
              const SizedBox(height: 16),
              // Required card.
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF15151C),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                      color: const Color(0xFFFF7A00).withOpacity(0.45)),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFB300),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'REQUIRED:',
                            style: TextStyle(
                              color: Colors.black,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Icon(
                          _cameraRunning
                              ? Icons.videocam
                              : Icons.videocam_off,
                          size: 16,
                          color: _cameraRunning
                              ? Colors.green
                              : Colors.white54,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _cameraRunning
                              ? 'Camera Body Tracking • ON'
                              : _cameraFailed
                                  ? 'Camera off — tap backup'
                                  : 'Camera Body Tracking • OFF',
                          style: TextStyle(
                            color: _cameraRunning
                                ? Colors.green
                                : Colors.white54,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${widget.alarm.pushUpCount}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 48,
                            fontWeight: FontWeight.w800,
                            height: 1.0,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            widget.alarm.exerciseLabel.toUpperCase(),
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${_counter.count} / ${widget.alarm.pushUpCount}',
                          style: const TextStyle(
                            color: Color(0xFFFF7A00),
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: progress,
                      minHeight: 8,
                      backgroundColor: Colors.white12,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                          Color(0xFFFF7A00)),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // Camera preview (live, on-device only).
              if (widget.alarm.cameraCounting && _cameraRunning)
                Container(
                  height: 220,
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color: const Color(0xFFFF7A00).withOpacity(0.45)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_camera.controller != null &&
                          _camera.isInitialized)
                        CameraPreview(_camera.controller!),
                      // Body guide: keep the full body inside this frame.
                      Center(
                        child: Container(
                          width: 200,
                          height: 180,
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: _paused
                                  ? Colors.red
                                  : Colors.white.withOpacity(0.6),
                              width: 2,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 12,
                        bottom: 12,
                        right: 12,
                        child: Text(
                          _paused
                              ? 'Body frame me lao — counting paused'
                              : _feedback,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            shadows: [
                              Shadow(color: Colors.black, blurRadius: 6),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (widget.alarm.cameraCounting && _cameraRunning)
                const SizedBox(height: 12),
              // Countdown / count display.
              Center(
                child: Column(
                  children: [
                    if (!_started)
                      const Text(
                        'Get Ready!',
                        style: TextStyle(
                          color: Color(0xFFFF7A00),
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      )
                    else if (!counting)
                      Text(
                        '$_countdown',
                        style: const TextStyle(
                          color: Color(0xFFFFB300),
                          fontSize: 64,
                          fontWeight: FontWeight.w800,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      )
                    else
                      Text(
                        _done ? '0' : '$remaining',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 64,
                          fontWeight: FontWeight.w800,
                          height: 1.0,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    Text(
                      !_started
                          ? 'Position yourself in camera view to start'
                          : !counting
                              ? 'Get Ready!'
                              : _done
                                  ? 'push-ups left — done'
                                  : 'push-ups left  ·  ${_formatDuration(_elapsed)}',
                      style: const TextStyle(
                          color: Colors.white54, fontSize: 14),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (!_started)
                GradientButton(
                  label: 'Start Push-ups',
                  icon: Icons.play_arrow,
                  onPressed: _onStartPressed,
                )
              else if (_tapMode)
                AnimatedScale(
                  scale: _tapScale,
                  duration: const Duration(milliseconds: 90),
                  child: GestureDetector(
                    onTap: _onTapArea,
                    child: Container(
                      height: 120,
                      decoration: BoxDecoration(
                        gradient: AppTheme.primaryGradient,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.touch_app,
                              size: 40, color: Colors.white),
                          SizedBox(height: 6),
                          Text(
                            'TAP HERE',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'for every push-up',
                            style: TextStyle(
                                color: Colors.white, fontSize: 15),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF15151C),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.videocam,
                          color: Color(0xFFFFB300)),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Camera is counting — do full push-ups in frame. '
                          'Half reps do not count.',
                          style: TextStyle(
                              color: Colors.white70, fontSize: 13),
                        ),
                      ),
                      if (widget.alarm.tapBackup)
                        TextButton(
                          onPressed: _useTapInstead,
                          child: const Text('Use tap instead'),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              // FAIL 4: camera failed and tap backup is OFF — do not
              // silently switch to tap mode. Explain, and offer a
              // manual override so the alarm stays stoppable.
              if (_cameraFailed && !_tapMode)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF15151C),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color: const Color(0xFFFFB300).withOpacity(0.45)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.videocam_off,
                              color: Color(0xFFFFB300)),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Camera failed — tap backup is off for this alarm.',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Tap counting will only be used if you choose it '
                        'below, so the alarm stays stoppable without '
                        'overriding your setting.',
                        style: TextStyle(
                            color: Colors.white70, fontSize: 13),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton(
                          onPressed: () =>
                              _useTapInstead(force: true),
                          child: const Text(
                              'Use tap instead (manual override)'),
                        ),
                      ),
                    ],
                  ),
                ),
              if (_cameraFailed && !_tapMode) const SizedBox(height: 12),
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.lock, size: 16, color: Colors.white54),
                  SizedBox(width: 6),
                  Text(
                    'No snooze. No skip. Finish to stop the alarm.',
                    style: TextStyle(color: Colors.white54, fontSize: 13),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
