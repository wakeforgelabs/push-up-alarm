import 'dart:math' as math;

/// Push-up rep evaluator v4 — pure Dart, no camera / ML dependency.
///
/// WHY v3 DID NOT COUNT AT ALL (research, 2026-12-04):
///   v3 only worked in SIDE view with the BACK camera, and it demanded
///   all 6 landmarks (shoulder, elbow, wrist, hip, knee, ankle) at
///   likelihood >= 0.5. Jeetu uses the phone the way the reference
///   screenshot shows: phone on the floor IN FRONT of him, FRONT
///   camera, facing the phone. In that view the knees/ankles are
///   usually out of frame or low-confidence, so `inFrame` was false
///   on almost every frame and the evaluator returned "paused"
///   forever — zero reps, no matter how perfect the push-ups were.
///   The back camera also meant the user could not see himself at all.
///
/// v4 fixes, in order:
///   1. FRONT view is a first-class mode. The view is detected from
///      the landmarks themselves (both shoulders visible + wide
///      shoulder span = front; one side dominant = side). In front
///      view a rep is: elbow angle bends (both arms averaged) AND
///      the shoulders DROP toward the floor (shoulder Y vs a
///      calibrated top position, or shoulder–wrist distance
///      shrinking). No form check on the back in front view — the
///      back angle is not visible face-on, and demanding it blocked
///      every rep (FitToll/Spotter do the same: front view counts
///      reps only, side view adds the form check).
///   2. Only the landmarks a rep actually needs are required: at
///      least one complete arm (shoulder+elbow+wrist) and a shoulder.
///      Knees/ankles are optional. Likelihood floor is 0.3, not 0.5
///      (Spotter uses 0.3 — ML Kit side-on joints routinely report
///      0.3–0.6).
///   3. Thresholds loosened with hysteresis, like real rep counters:
///      down at elbow < 100° (was 90°), up at elbow > 150° (was
///      160°), chest-lowered at 90% of top arm distance (was 85%).
///      A phase change needs 2 consecutive frames, so one jittery
///      frame cannot start or finish a rep.
///   4. Elbow angle is smoothed (EMA, alpha 0.35) — raw ML Kit
///      landmarks jitter frame to frame, and the v3 raw angle could
///      bounce across a threshold and miss the down state entirely.
///   5. CALIBRATION: the user holds the top position for ~2 s
///      (the ringing screen does this during Get Ready). The
///      evaluator records top arm distance / top shoulder Y / top
///      shoulder width, and the "lowered" test is measured against
///      THAT body, not against a magic constant. Without a baseline
///      the first rep was often lost.
///   6. DEBUG data on every evaluation (landmarks found, view,
///      smoothed elbow angle, phase, calibrated?) so the ringing
///      screen can show Jeetu WHY it is not counting instead of a
///      silent 0/20.
///
/// A rep still counts +1 ONLY on a full cycle: top -> down -> top.
/// Half reps never enter the down state, so they can never count.
class PoseLandmark {
  final double x;
  final double y;
  final double likelihood;
  const PoseLandmark(this.x, this.y, [this.likelihood = 1.0]);
}

enum PoseView { front, side, unknown }

class PoseFrame {
  final PoseLandmark? leftShoulder;
  final PoseLandmark? rightShoulder;
  final PoseLandmark? leftElbow;
  final PoseLandmark? rightElbow;
  final PoseLandmark? leftWrist;
  final PoseLandmark? rightWrist;
  final PoseLandmark? leftHip;
  final PoseLandmark? rightHip;
  final PoseLandmark? leftKnee;
  final PoseLandmark? rightKnee;
  final PoseLandmark? leftAnkle;
  final PoseLandmark? rightAnkle;
  final PoseLandmark? nose;

  const PoseFrame({
    this.leftShoulder,
    this.rightShoulder,
    this.leftElbow,
    this.rightElbow,
    this.leftWrist,
    this.rightWrist,
    this.leftHip,
    this.rightHip,
    this.leftKnee,
    this.rightKnee,
    this.leftAnkle,
    this.rightAnkle,
    this.nose,
  });

  /// Backwards-compatible single-side accessors (side view).
  PoseLandmark? get shoulder => leftShoulder ?? rightShoulder;
  PoseLandmark? get elbow => leftElbow ?? rightElbow;
  PoseLandmark? get wrist => leftWrist ?? rightWrist;
  PoseLandmark? get hip => leftHip ?? rightHip;
  PoseLandmark? get knee => leftKnee ?? rightKnee;
  PoseLandmark? get ankle => leftAnkle ?? rightAnkle;

  static const double minLikelihood = 0.3;

  bool _ok(PoseLandmark? l) => l != null && l.likelihood >= minLikelihood;

  /// How many of the 13 landmarks are present and confident enough.
  int get landmarksFound {
    var n = 0;
    for (final l in [
      leftShoulder, rightShoulder, leftElbow, rightElbow, leftWrist,
      rightWrist, leftHip, rightHip, leftKnee, rightKnee, leftAnkle,
      rightAnkle, nose,
    ]) {
      if (_ok(l)) n++;
    }
    return n;
  }

  /// A complete arm = shoulder + elbow + wrist, all confident.
  bool get _leftArmOk =>
      _ok(leftShoulder) && _ok(leftElbow) && _ok(leftWrist);
  bool get _rightArmOk =>
      _ok(rightShoulder) && _ok(rightElbow) && _ok(rightWrist);

  /// v4: only an arm + a shoulder are required. Knees/ankles are
  /// optional — in front view they are usually out of frame, and
  /// demanding them was the main reason v3 never counted.
  bool get inFrame => _leftArmOk || _rightArmOk;

  /// Front view: both shoulders visible with a real span between
  /// them. Side view: one side dominates. Unknown: not enough data.
  PoseView get view {
    if (_ok(leftShoulder) && _ok(rightShoulder)) {
      final span = (leftShoulder!.x - rightShoulder!.x).abs();
      if (span > 0.08) return PoseView.front;
    }
    if (inFrame) return PoseView.side;
    return PoseView.unknown;
  }

  /// All landmarks, for the skeleton overlay. Keys are the landmark
  /// names; values are normalised 0..1 coordinates.
  Map<String, PoseLandmark> get allLandmarks {
    final m = <String, PoseLandmark>{};
    void put(String k, PoseLandmark? v) {
      if (_ok(v)) m[k] = v!;
    }

    put('leftShoulder', leftShoulder);
    put('rightShoulder', rightShoulder);
    put('leftElbow', leftElbow);
    put('rightElbow', rightElbow);
    put('leftWrist', leftWrist);
    put('rightWrist', rightWrist);
    put('leftHip', leftHip);
    put('rightHip', rightHip);
    put('leftKnee', leftKnee);
    put('rightKnee', rightKnee);
    put('leftAnkle', leftAnkle);
    put('rightAnkle', rightAnkle);
    put('nose', nose);
    return m;
  }
}

enum RepPhase { up, down }

class PoseEvaluation {
  final bool repCompleted;
  final bool paused; // body out of frame — counting is paused.
  final String feedback;
  final double elbowAngleDeg; // smoothed elbow angle.
  final RepPhase phase;
  // v4 debug — shown live on the ringing screen so the user can see
  // WHY a rep is / is not counting.
  final PoseView view;
  final int landmarksFound;
  final bool calibrated;
  final String debug; // e.g. "Front • 9 landmarks • elbow 142°"

  const PoseEvaluation({
    required this.repCompleted,
    required this.paused,
    required this.feedback,
    required this.elbowAngleDeg,
    required this.phase,
    this.view = PoseView.unknown,
    this.landmarksFound = 0,
    this.calibrated = false,
    this.debug = '',
  });
}

class PoseEvaluator {
  // Loosened v4 thresholds (see header). Hysteresis: a phase change
  // needs 2 consecutive frames past the threshold.
  static const double downElbowDeg = 100;
  static const double upElbowDeg = 150;
  static const double straightBackDeg = 140; // side view only.
  static const double loweredRatio = 0.90; // arm dist < 90% of top.
  static const double shoulderDrop = 0.025; // front view, normalised Y.
  static const Duration minRepInterval = Duration(milliseconds: 400);
  static const double emaAlpha = 0.35;

  RepPhase _phase = RepPhase.up;
  // Per-alarm difficulty: Easy loosens the angles, Hard tightens them.
  // Set from the ringing screen before counting starts.
  double downElbow = downElbowDeg;
  double upElbow = upElbowDeg;
  double? _topArmDist;
  double? _topShoulderY;
  bool _calibrated = false;
  double? _smoothedElbow;
  int _downFrames = 0;
  int _upFrames = 0;
  DateTime _lastRepAt = DateTime.fromMillisecondsSinceEpoch(0);
  String _feedback = 'Position yourself in camera view to start';

  RepPhase get phase => _phase;
  bool get calibrated => _calibrated;

  static double distance(PoseLandmark a, PoseLandmark b) {
    final dx = a.x - b.x;
    final dy = a.y - b.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  static double angleAt(PoseLandmark a, PoseLandmark b, PoseLandmark c) {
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

  /// Calibration: call while the user holds the TOP position
  /// (arms straight, chest up). Records this body's baseline so
  /// "lowered" is measured against the real user, not a constant.
  void calibrate(PoseFrame frame) {
    if (!frame.inFrame) return;
    final arm = _armDistance(frame);
    if (arm != null) _topArmDist = arm;
    final shoulders = _shoulderMidY(frame);
    if (shoulders != null) _topShoulderY = shoulders;
    _calibrated = true;
    _phase = RepPhase.up;
    _downFrames = 0;
    _upFrames = 0;
  }

  double? _armDistance(PoseFrame frame) {
    // Average of both arms when both are visible — steadier than one.
    final ds = <double>[];
    if (frame._leftArmOk) {
      ds.add(distance(frame.leftShoulder!, frame.leftWrist!));
    }
    if (frame._rightArmOk) {
      ds.add(distance(frame.rightShoulder!, frame.rightWrist!));
    }
    if (ds.isEmpty) return null;
    return ds.reduce((a, b) => a + b) / ds.length;
  }

  double? _shoulderMidY(PoseFrame frame) {
    final ys = <double>[];
    if (frame._ok(frame.leftShoulder)) ys.add(frame.leftShoulder!.y);
    if (frame._ok(frame.rightShoulder)) ys.add(frame.rightShoulder!.y);
    if (ys.isEmpty) return null;
    return ys.reduce((a, b) => a + b) / ys.length;
  }

  double _elbowAngle(PoseFrame frame) {
    final angles = <double>[];
    if (frame._leftArmOk) {
      angles.add(angleAt(
          frame.leftShoulder!, frame.leftElbow!, frame.leftWrist!));
    }
    if (frame._rightArmOk) {
      angles.add(angleAt(
          frame.rightShoulder!, frame.rightElbow!, frame.rightWrist!));
    }
    if (angles.isEmpty) return 180;
    return angles.reduce((a, b) => a + b) / angles.length;
  }

  PoseEvaluation evaluate(PoseFrame frame, {DateTime? now}) {
    final at = now ?? DateTime.now();
    final view = frame.view;
    if (!frame.inFrame) {
      _feedback = 'Body frame me lao — counting paused';
      return PoseEvaluation(
        repCompleted: false,
        paused: true,
        feedback: _feedback,
        elbowAngleDeg: _smoothedElbow ?? 180,
        phase: _phase,
        view: view,
        landmarksFound: frame.landmarksFound,
        calibrated: _calibrated,
        debug: 'Body nahi dikh raha • ${frame.landmarksFound}/13 landmarks',
      );
    }

    // Smooth the elbow angle — one jittery frame must not flip a phase.
    final rawElbow = _elbowAngle(frame);
    _smoothedElbow = _smoothedElbow == null
        ? rawElbow
        : emaAlpha * rawElbow + (1 - emaAlpha) * _smoothedElbow!;
    final elbowAngle = _smoothedElbow!;

    // Back angle is only meaningful in side view, where the spine is
    // visible. In front view it is skipped — demanding it blocked
    // every front-view rep in v3.
    double? backAngle;
    if (view == PoseView.side &&
        frame.hip != null &&
        frame.knee != null &&
        frame.shoulder != null) {
      backAngle = angleAt(frame.shoulder!, frame.hip!, frame.knee!);
    }

    // "Chest lowered" — two independent signals, either is enough:
    // (a) shoulder–wrist distance shrinks vs the calibrated top, or
    // (b) the shoulders drop in the image vs the calibrated top Y.
    // Without calibration, fall back to the first frame seen.
    final armDist = _armDistance(frame);
    _topArmDist ??= armDist;
    final shoulderY = _shoulderMidY(frame);
    _topShoulderY ??= shoulderY;
    var lowered = false;
    if (armDist != null && _topArmDist != null && _topArmDist! > 0) {
      lowered = armDist < _topArmDist! * loweredRatio;
    }
    if (!lowered && shoulderY != null && _topShoulderY != null) {
      lowered = shoulderY > _topShoulderY! + shoulderDrop;
    }

    var rep = false;
    if (_phase == RepPhase.up) {
      if (elbowAngle < downElbow && lowered) {
        _downFrames++;
        if (_downFrames >= 2) {
          _phase = RepPhase.down;
          _downFrames = 0;
          _feedback = 'Good form — ab upar jao';
        }
      } else {
        _downFrames = 0;
        _feedback = elbowAngle < 140 ? 'Go lower' : 'Good form';
      }
      _upFrames = 0;
    } else {
      // Down phase: a full rise counts. Side view also needs a
      // straight back; front view counts on the rise alone.
      if (elbowAngle > upElbow) {
        _upFrames++;
        if (_upFrames >= 2) {
          final backOk =
              backAngle == null || backAngle > straightBackDeg;
          if (backOk &&
              at.difference(_lastRepAt) >= minRepInterval) {
            rep = true;
            _lastRepAt = at;
            _phase = RepPhase.up;
            _upFrames = 0;
            _topArmDist = armDist;
            _topShoulderY = shoulderY;
            _feedback = 'Good form';
          } else if (!backOk) {
            _feedback = 'Back straight rakho';
            _upFrames = 0;
          }
        }
      } else {
        _upFrames = 0;
        _feedback = 'Go lower';
      }
    }

    final viewName =
        view == PoseView.front ? 'Front' : view == PoseView.side ? 'Side' : '?';
    return PoseEvaluation(
      repCompleted: rep,
      paused: false,
      feedback: _feedback,
      elbowAngleDeg: elbowAngle,
      phase: _phase,
      view: view,
      landmarksFound: frame.landmarksFound,
      calibrated: _calibrated,
      debug:
          '$viewName • ${frame.landmarksFound}/13 landmarks • elbow ${elbowAngle.round()}°'
          '${_calibrated ? '' : ' • calibrate karo'}',
    );
  }

  void reset() {
    _phase = RepPhase.up;
    _topArmDist = null;
    _topShoulderY = null;
    _calibrated = false;
    _smoothedElbow = null;
    _downFrames = 0;
    _upFrames = 0;
    _lastRepAt = DateTime.fromMillisecondsSinceEpoch(0);
    _feedback = 'Position yourself in camera view to start';
  }
}
