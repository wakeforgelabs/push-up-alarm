import 'dart:async';
import 'package:flutter/material.dart';
import '../models/alarm.dart';
import '../services/pushup_counter.dart';
import '../services/storage_service.dart';

/// The ringing screen. No snooze, no dismiss button until the
/// push-ups are done — that is the whole point of the app.
///
/// Counting: TAP (primary). Put the phone on the floor, face up,
/// under your chest. Tap the big area with your nose, chin or hand
/// for every push-up. One tap = one rep.
/// Optional accelerometer counting can be switched on from Stats;
/// it is off by default because it can miscount.
///
/// Layout: dark, sparse, one dominant number — the reps left.
///   Huge count (96sp) → circular progress ring → "X of Y" →
///   one huge tap area filling the bottom half. The back button is
///   blocked (PopScope). Nothing else competes with the count.
class AlarmRingingScreen extends StatefulWidget {
  final AlarmItem alarm;
  const AlarmRingingScreen({super.key, required this.alarm});

  @override
  State<AlarmRingingScreen> createState() => _AlarmRingingScreenState();
}

class _AlarmRingingScreenState extends State<AlarmRingingScreen> {
  late PushUpCounter _counter;
  bool _sensorMode = false;
  bool _done = false;
  bool _finishing = false;
  int _streak = 0;
  DateTime _startedAt = DateTime.now();
  Duration _elapsed = Duration.zero;
  Timer? _ticker;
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
        if (_counter.isDone) _finish();
      },
    );
    _init();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _elapsed = DateTime.now().difference(_startedAt));
    });
  }

  Future<void> _init() async {
    final sensor = await StorageService().loadSensorMode();
    if (!mounted) return;
    if (sensor) {
      _counter.sensorEnabled = true;
      _counter.startSensor();
    }
    setState(() => _sensorMode = sensor);
  }

  Future<void> _finish() async {
    if (_finishing) return;
    _finishing = true;
    _done = true;
    _ticker?.cancel();
    await _counter.dispose();
    final streak =
        await StorageService().recordCompletion(widget.alarm.pushUpCount);
    if (!mounted) return;
    setState(() => _streak = streak);
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        icon: const Icon(Icons.check_circle, color: Colors.green, size: 48),
        title: const Text('Done — good morning'),
        content: Text(
          'You did ${widget.alarm.pushUpCount} push-ups in ${_formatDuration(_elapsed)}.\n'
          'Streak: $streak day${streak == 1 ? '' : 's'}.',
        ),
        actions: [
          FilledButton(
            onPressed: () {
              Navigator.pop(context); // close dialog
              Navigator.pop(context); // close ringing screen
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
    if (_done) return;
    setState(() => _tapScale = 0.97);
    Future.delayed(const Duration(milliseconds: 90), () {
      if (mounted) setState(() => _tapScale = 1.0);
    });
    _counter.tap();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _counter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final remaining = widget.alarm.pushUpCount - _counter.count;
    final progress =
        _counter.count / widget.alarm.pushUpCount.toDouble();

    return PopScope(
      // Back button must not dismiss the alarm.
      canPop: false,
      child: Scaffold(
        backgroundColor: const Color(0xFF0B0B0F),
        body: SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 16),
              Text(
                widget.alarm.timeLabel,
                style: theme.textTheme.headlineLarge?.copyWith(
                  color: Colors.white,
                  fontSize: 28,
                ),
              ),
              Text(
                widget.alarm.label.isNotEmpty
                    ? widget.alarm.label
                    : 'Wake up',
                style: const TextStyle(color: Colors.white54, fontSize: 15),
              ),
              const SizedBox(height: 24),
              // The dominant number: reps left.
              Text(
                _done ? '0' : '$remaining',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 96,
                  fontWeight: FontWeight.w700,
                  height: 1.0,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                _done ? 'push-ups left — done' : 'push-ups left',
                style: const TextStyle(
                  color: Color(0xFFFFB300),
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 20),
              // Progress ring + count + elapsed, one row.
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 56,
                    height: 56,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CircularProgressIndicator(
                          value: progress,
                          strokeWidth: 6,
                          backgroundColor: Colors.white12,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                              Color(0xFFFFB300)),
                          strokeCap: StrokeCap.round,
                        ),
                        Text(
                          '${(progress * 100).round()}%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 24),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_counter.count} / ${widget.alarm.pushUpCount} done',
                        style: const TextStyle(
                            color: Colors.white, fontSize: 16),
                      ),
                      Text(
                        'Elapsed ${_formatDuration(_elapsed)}',
                        style: const TextStyle(
                            color: Colors.white54, fontSize: 13),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 24),
              // Big tap area — this is the counter.
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: AnimatedScale(
                    scale: _tapScale,
                    duration: const Duration(milliseconds: 90),
                    child: GestureDetector(
                      onTap: _onTapArea,
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFB300),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.touch_app,
                                size: 56, color: Color(0xFF1A1200)),
                            SizedBox(height: 12),
                            Text(
                              'TAP HERE',
                              style: TextStyle(
                                color: Color(0xFF1A1200),
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.0,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'for every push-up',
                              style: TextStyle(
                                color: Color(0xFF1A1200),
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            SizedBox(height: 12),
                            Text(
                              'Phone on the floor, tap with\nnose / chin / hand',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  color: Color(0x991A1200), fontSize: 14),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.fromLTRB(24, 4, 24, 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.lock, size: 16, color: Colors.white54),
                    const SizedBox(width: 6),
                    Text(
                      _sensorMode
                          ? 'Sensor mode on — movement also counts reps.'
                          : 'No snooze. No skip. Finish to stop the alarm.',
                      style: const TextStyle(
                          color: Colors.white54, fontSize: 13),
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
