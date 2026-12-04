import 'dart:math' as math;

/// Pure-Dart push-up rep evaluator — no camera / ML dependency, so it
/// can be unit-checked without a phone.
///
/// Input: one pose frame (side view, phone on the floor 1.5–2 m away,
/// full body in frame). Landmarks are normalised 0..1 coordinates
/// (x right, y down) with a 0..1 likelihood each.
///
/// A rep counts +1 ONLY on a full, correct push-up:
///   down: elbow angle < 90° AND chest lowered (shoulder y drops
///         below the shoulder y seen at the top of the rep)
///   up:   elbow angle > 160° AND back straight (shoulder–hip–knee
///         angle > 150°)
/// A half rep (elbow never goes below 90°) never enters the "down"
/// state, so it can never count. If the body leaves the frame the
/// evaluator reports paused and counting stops until it returns.
class PoseLandmark {
  final double x;
  final double y;
  final double likelihood;
  const PoseLandmark(this.x, this.y, [this.likelihood = 1.0]);
}

class PoseFrame {
  final PoseLandmark? shoulder;
  final PoseLandmark? elbow;
  final PoseLandmark? wrist;
  final PoseLandmark? hip;
  final PoseLandmark? knee;
  final PoseLandmark? ankle;

  const PoseFrame({
    this.shoulder,
    this.elbow,
    this.wrist,
    this.hip,
    this.knee,
    this.ankle,
  });

  /// In frame only when every landmark we need is present and confident.
  bool get inFrame {
    for (final l in [shoulder, elbow, wrist, hip, knee, ankle]) {
      if (l == null || l.likelihood < 0.5) return false;
    }
    return true;
  }
}

enum RepPhase { up, down }

class PoseEvaluation {
  /// True when this frame completed a rep.
  final bool repCompleted;
  final bool paused; // body out of frame — counting is paused.
  final String feedback; // "Good form" / "Go lower" / "Back straight rakho" …
  final double elbowAngleDeg;
  final RepPhase phase;

  const PoseEvaluation({
    required this.repCompleted,
    required this.paused,
    required this.feedback,
    required this.elbowAngleDeg,
    required this.phase,
  });
}

class PoseEvaluator {
  static const double downElbowDeg = 90;
  static const double upElbowDeg = 160;
  static const double straightBackDeg = 150;
  static const Duration minRepInterval = Duration(milliseconds: 400);

  RepPhase _phase = RepPhase.up;
  double? _topShoulderY; // shoulder y at the top of the current rep.
  DateTime _lastRepAt = DateTime.fromMillisecondsSinceEpoch(0);
  String _feedback = 'Position yourself in camera view to start';

  RepPhase get phase => _phase;

  /// Angle (degrees) at [b] between a–b and c–b. 180° = straight arm.
  static double angleAt(
      PoseLandmark a, PoseLandmark b, PoseLandmark c) {
    final v1x = a.x - b.x;
    final v1y = a.y - b.y;
    final v2x = c.x - b.x;
    final v2y = c.y - b.y;
    final dot = v1x * v2x + v1y * v2y;
    final mag1 = math.sqrt(v1x * v1x + v1y * v1y);
    final mag2 = math.sqrt(v2x * v2x + v2y * v2y);
    if (mag1 == 0 || mag2 == 0) return 180;
    final cos = (dot / (mag1 * mag2)).clamp(-1.0, 1.0);
    return math.acos(cos) * 180 / math.pi;
  }

  PoseEvaluation evaluate(PoseFrame frame, {DateTime? now}) {
    final at = now ?? DateTime.now();
    if (!frame.inFrame) {
      _feedback = 'Body frame me lao — counting paused';
      return PoseEvaluation(
        repCompleted: false,
        paused: true,
        feedback: _feedback,
        elbowAngleDeg: 180,
        phase: _phase,
      );
    }
    final shoulder = frame.shoulder!;
    final elbow = frame.elbow!;
    final wrist = frame.wrist!;
    final hip = frame.hip!;
    final knee = frame.knee!;

    final elbowAngle = angleAt(shoulder, elbow, wrist);
    final backAngle = angleAt(shoulder, hip, knee);
    _topShoulderY ??= shoulder.y;

    var rep = false;
    if (_phase == RepPhase.up) {
      // Chest lowered = shoulder y clearly below the top position.
      final lowered = shoulder.y > (_topShoulderY! + 0.04);
      if (elbowAngle < downElbowDeg && lowered) {
        _phase = RepPhase.down;
        _feedback = 'Good form — ab upar jao';
      } else if (elbowAngle < 130) {
        _feedback = 'Go lower';
      } else {
        _feedback = 'Good form';
      }
    } else {
      // Down phase: only a full rise with a straight back counts.
      if (elbowAngle > upElbowDeg) {
        if (backAngle > straightBackDeg &&
            at.difference(_lastRepAt) >= minRepInterval) {
          rep = true;
          _lastRepAt = at;
          _phase = RepPhase.up;
          _topShoulderY = shoulder.y;
          _feedback = 'Good form';
        } else if (backAngle <= straightBackDeg) {
          _feedback = 'Back straight rakho';
        }
      } else {
        _feedback = 'Go lower';
      }
    }
    return PoseEvaluation(
      repCompleted: rep,
      paused: false,
      feedback: _feedback,
      elbowAngleDeg: elbowAngle,
      phase: _phase,
    );
  }

  void reset() {
    _phase = RepPhase.up;
    _topShoulderY = null;
    _lastRepAt = DateTime.fromMillisecondsSinceEpoch(0);
    _feedback = 'Position yourself in camera view to start';
  }
}
