import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import '../models/alarm.dart';
import '../services/alarm_service.dart';
import '../services/camera_pose_service.dart';
import '../services/pose_evaluator.dart';
import '../services/pushup_counter.dart';
import '../services/storage_service.dart';
import '../services/voice_coach.dart';
import '../theme/app_theme.dart';

/// Ringing screen v4 — built to match Jeetu's reference screenshot
/// ("Push-Up To Dismiss / Camera counts each rep, no cheating"):
/// full-screen camera, orange skeleton overlay drawn from live ML Kit
/// landmarks, big black count bar "Push-ups: 12 / 20" on top.
///
/// Counting (v4, researched — see PoseEvaluator / CameraPoseService):
///   * FRONT camera by default (the screenshot: phone on the floor
///     in front of the user, facing him). Back camera (side view)
///     via the flip button, live, without stopping the challenge.
///   * Front view counts by elbow angle + shoulder drop vs a
///     CALIBRATED top position (hold the top for the 3-2-1 countdown).
///     Side view adds the straight-back check. Only an arm + a
///     shoulder are required — v3 demanded knees/ankles at 0.5
///     confidence and never saw a body in front view, so it counted 0.
///   * YUV420 -> NV21 conversion was wrong in v3 (scrambled frames,
///     no poses at all). v4 converts properly.
///   * Live debug strip on screen: body visible? landmarks found?
///     elbow angle? front/side? pose-detection rate? — so Jeetu can
///     SEE why a rep is not counting instead of a silent 0/20.
///   * Tap counting is DISABLED while the camera runs. Reps are NOT
///     counted during Get Ready / countdown — only after "Go".
///
/// Back button (v4 fix): the user is NEVER trapped. PopScope allows
/// pop, but asks first: leaving does NOT stop the alarm — it re-rings
/// in 5 minutes (scheduleReAlarm). The on-screen back button does
/// the same. No-snooze still applies to finishing, not to leaving.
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
  final _storage = StorageService();
  bool _done = false;
  bool _finishing = false;
  bool _cameraRunning = false;
  bool _cameraFailed = false;
  bool _tapMode = false;
  bool _started = false;
  int _countdown = 3;
  Timer? _countdownTimer;
  Timer? _ticker;
  String _feedback = 'Position yourself in camera view to start';
  String _debug = '';
  String _poseRate = '';
  bool _paused = false;
  bool _bodyVisible = false;
  bool _calibrated = false;
  bool _isFront = true;
  bool _use24Hour = true;
  int _streak = 0;
  final DateTime _startedAt = DateTime.now();
  Duration _elapsed = Duration.zero;
  double _tapScale = 1.0;
  PoseFrame? _lastFrame;
  int _frameTick = 0;
  bool _leaving = false;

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
    // Difficulty sets the evaluator thresholds (Easy looser, Hard
    // stricter). Applied once, before counting starts.
    switch (widget.alarm.difficulty) {
      case Difficulty.easy:
        _camera.evaluator.downElbow = 110;
        _camera.evaluator.upElbow = 140;
        break;
      case Difficulty.hard:
        _camera.evaluator.downElbow = 90;
        _camera.evaluator.upElbow = 160;
        break;
      case Difficulty.normal:
        break;
    }
    _loadSettings();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _elapsed = DateTime.now().difference(_startedAt));
    });
    if (widget.alarm.cameraCounting) {
      _startCamera();
    } else {
      _tapMode = true;
    }
  }

  Future<void> _loadSettings() async {
    final use24 = await _storage.loadUse24Hour();
    final front = await _storage.loadDefaultFrontCamera();
    final voiceOn = await _storage.loadVoiceEnabled();
    final lang = await _storage.loadVoiceLanguage();
    _voice.enabled = voiceOn;
    await _voice.init();
    await _voice.setLanguage(lang);
    if (!mounted) return;
    setState(() {
      _use24Hour = use24;
      _isFront = front;
    });
  }

  Future<void> _startCamera() async {
    _camera.onEvaluation = (ev) {
      if (!mounted) return;
      // Calibrate during the countdown: hold the top position and
      // the evaluator learns THIS body's baseline.
      if (_started && _countdown > 0 && _lastFrame != null) {
        _camera.calibrate(_lastFrame!);
      }
      setState(() {
        _feedback = ev.feedback;
        _paused = ev.paused;
        _bodyVisible = !ev.paused;
        _calibrated = ev.calibrated;
        _debug = ev.debug;
      });
      if (ev.feedback == 'Good form' || ev.feedback == 'Go lower') {
        _voice.speak(ev.feedback);
      }
    };
    _camera.onFrame = (frame, isFront) {
      _lastFrame = frame;
      _frameTick++;
      // Repaint the skeleton ~every 3rd frame — every frame would
      // rebuild the whole screen at camera rate.
      if (_frameTick % 3 == 0 && mounted) setState(() {});
      if (isFront != _isFront && mounted) {
        setState(() => _isFront = isFront);
      }
    };
    _camera.onDebug = (d) {
      if (!mounted) return;
      setState(() => _poseRate = d);
    };
    _camera.onRep = () {
      if (!mounted) return;
      if (!_started || _countdown > 0 || _tapMode || _done) return;
      _counter.cameraRep();
    };
    _camera.onError = (message) {
      if (!mounted) return;
      setState(() {
        _cameraFailed = true;
        _feedback = message;
        if (widget.alarm.tapBackup) _tapMode = true;
      });
    };
    final front = await _storage.loadDefaultFrontCamera();
    final ok = await _camera.start(front: front);
    if (!mounted) return;
    setState(() {
      _cameraRunning = ok;
      _isFront = _camera.isFrontCamera;
    });
    if (!ok) {
      setState(() {
        _cameraFailed = true;
        if (widget.alarm.tapBackup) _tapMode = true;
      });
    }
  }

  Future<void> _flipCamera() async {
    if (!_cameraRunning) return;
    final ok = await _camera.switchCamera();
    if (!mounted) return;
    setState(() {
      _cameraRunning = ok;
      _isFront = _camera.isFrontCamera;
      _calibrated = false;
      _feedback = 'Camera flipped — hold the top position to calibrate';
    });
  }

  void _onStartPressed() {
    if (_started) return;
    setState(() {
      _started = true;
      _countdown = 3;
    });
    _voice.speak('Get ready. Hold the top position.');
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _countdown -= 1);
      if (_countdown <= 0) {
        timer.cancel();
        _voice.speak('Go');
      }
    });
  }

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

  /// Back is allowed, but leaving does NOT stop the alarm: it
  /// re-rings in 5 minutes. Ask first, then stop the camera and pop.
  Future<bool> _confirmLeave() async {
    if (_done || _leaving) return true;
    final yes = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text('Wapas jana hai?'),
        content: const Text(
          'Alarm band nahi hoga — push-ups poore karne honge. '
          'Agar aap wapas gaye to alarm 5 minute baad phir bajega.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Yes, wapas jao'),
          ),
        ],
      ),
    );
    if (yes != true) return false;
    _leaving = true;
    await AlarmService.scheduleReAlarm(widget.alarm);
    await _camera.stop();
    await _voice.stop();
    return true;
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
    await AlarmService.cancelReAlarm(widget.alarm.id);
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
    final remaining = widget.alarm.pushUpCount - _counter.count;
    final progress = _counter.count / widget.alarm.pushUpCount.toDouble();
    final counting = _started && _countdown <= 0;
    final showCamera =
        widget.alarm.cameraCounting && _cameraRunning && !_tapMode;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && mounted) {
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0B0B0F),
        body: SafeArea(
          child: Column(
            children: [
              // Top bar: back (works, asks first) + title like the
              // reference screenshot.
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      tooltip: 'Back (alarm will re-ring in 5 min)',
                      onPressed: () async {
                        if (await _confirmLeave() && mounted) {
                          Navigator.pop(context);
                        }
                      },
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Push-Up To Dismiss',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'Camera counts each rep, no cheating',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.7),
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      widget.alarm.timeDisplay(_use24Hour),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              // Big count bar, like the screenshot: black bar over
              // the camera, "Push-ups: 12 / 20".
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.65),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Push-ups: ${_counter.count} / ${widget.alarm.pushUpCount}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: _bodyVisible
                              ? Colors.green.withOpacity(0.25)
                              : Colors.red.withOpacity(0.25),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _bodyVisible
                                  ? Icons.visibility
                                  : Icons.visibility_off,
                              size: 14,
                              color:
                                  _bodyVisible ? Colors.green : Colors.red,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _bodyVisible
                                  ? 'Body dikh raha hai'
                                  : 'Body nahi dikh raha',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _bodyVisible
                                    ? Colors.green
                                    : Colors.red,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // Full-screen camera with the orange skeleton overlay.
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (showCamera &&
                            _camera.controller != null &&
                            _camera.isInitialized)
                          CameraPreview(_camera.controller!)
                        else
                          Container(
                            color: Colors.black,
                            alignment: Alignment.center,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _tapMode
                                      ? Icons.touch_app
                                      : Icons.videocam_off,
                                  size: 48,
                                  color: Colors.white38,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _tapMode
                                      ? 'Tap counting mode'
                                      : 'Camera starting…',
                                  style: const TextStyle(color: Colors.white54),
                                ),
                              ],
                            ),
                          ),
                        // Orange skeleton, drawn from live landmarks.
                        if (showCamera && _lastFrame != null)
                          CustomPaint(
                            painter: _SkeletonPainter(
                              frame: _lastFrame!,
                              mirror: _isFront,
                            ),
                          ),
                        // Flip camera button (front <-> back, live).
                        if (showCamera)
                          Positioned(
                            right: 12,
                            top: 12,
                            child: FloatingActionButton.small(
                              heroTag: 'flip',
                              backgroundColor: Colors.black.withOpacity(0.6),
                              foregroundColor: Colors.white,
                              tooltip: _isFront
                                  ? 'Switch to back camera (side view)'
                                  : 'Switch to front camera',
                              onPressed: _flipCamera,
                              child: const Icon(Icons.flip_camera_ios),
                            ),
                          ),
                        // Calibration hint during Get Ready.
                        if (_started && !_calibrated && showCamera)
                          Positioned(
                            left: 12,
                            right: 12,
                            bottom: 12,
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.65),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Text(
                                'Calibrating… hold the TOP position (arms straight) until Go.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        if (showCamera && _paused && counting)
                          Positioned(
                            left: 12,
                            right: 12,
                            bottom: 12,
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.red.withOpacity(0.75),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Text(
                                'Body frame me lao — counting paused',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // Progress + debug strip: why is / isn't it counting?
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    LinearProgressIndicator(
                      value: progress,
                      minHeight: 8,
                      backgroundColor: Colors.white12,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                          Color(0xFFF2500E)),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    const SizedBox(height: 6),
                    if (showCamera)
                      Text(
                        _debug.isEmpty ? _feedback : _debug,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.75),
                          fontSize: 12,
                        ),
                      ),
                    if (showCamera && _poseRate.isNotEmpty)
                      Text(
                        _poseRate,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.5),
                          fontSize: 11,
                        ),
                      ),
                    if (!_started)
                      const Text(
                        'Get Ready!',
                        style: TextStyle(
                          color: Color(0xFFFFB300),
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      )
                    else if (!counting)
                      Text(
                        '$_countdown',
                        style: const TextStyle(
                          color: Color(0xFFFFB300),
                          fontSize: 48,
                          fontWeight: FontWeight.w800,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      )
                    else
                      Text(
                        '$remaining push-ups left  ·  ${_formatDuration(_elapsed)}',
                        style: const TextStyle(
                            color: Colors.white54, fontSize: 14),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  children: [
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
                            height: 110,
                            decoration: BoxDecoration(
                              gradient: AppTheme.primaryGradient,
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.touch_app,
                                    size: 36, color: Colors.white),
                                SizedBox(height: 4),
                                Text(
                                  'TAP HERE',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'for every push-up',
                                  style: TextStyle(
                                      color: Colors.white, fontSize: 14),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.all(14),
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
                                'Camera is counting — do full push-ups in frame. Half reps do not count.',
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
                    if (_cameraFailed && !_tapMode) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF15151C),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                              color: const Color(0xFFFFB300)
                                  .withOpacity(0.45)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Camera failed — tap backup is off for this alarm.',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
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
                    ],
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.lock, size: 16, color: Colors.white54),
                        const SizedBox(width: 6),
                        Text(
                          _cameraRunning
                              ? 'Camera Body Tracking • ON (${_isFront ? 'Front' : 'Back'})'
                              : 'No snooze. Finish to stop the alarm.',
                          style: const TextStyle(
                              color: Colors.white54, fontSize: 13),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Orange skeleton overlay, like the reference screenshot: orange
/// lines between joints, white-ringed dots on each landmark.
/// Front camera preview is mirrored, so x is flipped for display
/// (counting geometry is unaffected — angles and distances do not
/// care about mirroring).
class _SkeletonPainter extends CustomPainter {
  final PoseFrame frame;
  final bool mirror;
  const _SkeletonPainter({required this.frame, required this.mirror});

  static const _bones = [
    ['leftShoulder', 'rightShoulder'],
    ['leftShoulder', 'leftElbow'],
    ['leftElbow', 'leftWrist'],
    ['rightShoulder', 'rightElbow'],
    ['rightElbow', 'rightWrist'],
    ['leftShoulder', 'leftHip'],
    ['rightShoulder', 'rightHip'],
    ['leftHip', 'rightHip'],
    ['leftHip', 'leftKnee'],
    ['leftKnee', 'leftAnkle'],
    ['rightHip', 'rightKnee'],
    ['rightKnee', 'rightAnkle'],
    ['nose', 'leftShoulder'],
    ['nose', 'rightShoulder'],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final lm = frame.allLandmarks;
    Offset? pt(String key) {
      final p = lm[key];
      if (p == null) return null;
      final x = mirror ? 1 - p.x : p.x;
      return Offset(x * size.width, p.y * size.height);
    }

    final linePaint = Paint()
      ..color = const Color(0xFFF2500E)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final bone in _bones) {
      final a = pt(bone[0]);
      final b = pt(bone[1]);
      if (a != null && b != null) canvas.drawLine(a, b, linePaint);
    }
    final dotFill = Paint()..color = const Color(0xFFF2500E);
    final dotRing = Paint()
      ..color = Colors.white
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (final entry in lm.entries) {
      final p = pt(entry.key);
      if (p == null) continue;
      canvas.drawCircle(p, 7, dotFill);
      canvas.drawCircle(p, 7, dotRing);
      canvas.drawCircle(p, 3, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant _SkeletonPainter old) =>
      old.frame != frame || old.mirror != mirror;
}
