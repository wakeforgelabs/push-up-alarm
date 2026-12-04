import 'dart:async';
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart'
    hide PoseLandmark;
import 'pose_evaluator.dart';

/// Camera body-tracking for the ringing screen.
///
/// Pipeline (all on-device, nothing is uploaded or saved):
///   back camera (side view) -> image stream -> ML Kit pose detector
///   (33 landmarks, on-device model) -> [PoseEvaluator] -> rep / feedback.
///
/// The phone must be on the floor to the side, 1.5–2 m away, full body
/// in frame, good light. If no pose is found for a while the service
/// reports paused (counting stops) instead of guessing reps.
/// Frames are processed one at a time (a busy flag drops frames while
/// the detector is running) so the stream never queues up.
///
/// Honest limit: ML Kit needs a real camera and decent light. In a dark
/// room, or if the camera permission is denied, [start] fails and the
/// ringing screen falls back to the tap-counting backup only if that
/// backup is on for the alarm — otherwise it offers a manual tap
/// override (see AlarmRingingScreen) instead of blocking the alarm.
/// Camera rotation: the real sensor orientation is passed to ML Kit
/// (see [_sensorOrientation]), never hardcoded to 0°.
class CameraPoseService {
  final PoseEvaluator evaluator = PoseEvaluator();

  /// Called with the current count feedback after every processed frame.
  void Function(PoseEvaluation evaluation)? onEvaluation;

  /// Called once per completed rep.
  void Function()? onRep;

  /// Called when the camera / detector cannot start.
  void Function(String message)? onError;

  CameraController? _controller;
  PoseDetector? _detector;
  bool _busy = false;
  bool _running = false;
  // FAIL 3 fix: real sensor orientation of the camera in use
  // (e.g. 90° for the back camera on most phones), captured in
  // start(). Previously rotation was hardcoded to 0°, so in the
  // intended side placement the landmarks came back in a rotated
  // frame and the "chest lowered" check could never trigger.
  int _sensorOrientation = 0;
  DateTime _lastPoseAt = DateTime.now();

  CameraController? get controller => _controller;
  bool get isRunning => _running;
  bool get isInitialized => _controller?.value.isInitialized ?? false;

  /// Auto-on: called by the ringing screen as soon as the alarm rings.
  Future<bool> start() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        onError?.call('Camera not found on this phone.');
        return false;
      }
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      _detector = PoseDetector(options: PoseDetectorOptions());
      _sensorOrientation = back.sensorOrientation;
      _controller = CameraController(
        back,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      await _controller!.initialize();
      _running = true;
      _lastPoseAt = DateTime.now();
      await _controller!.startImageStream(_onImage);
      return true;
    } catch (e) {
      onError?.call('Camera could not start: $e');
      await stop();
      return false;
    }
  }

  Future<void> _onImage(CameraImage image) async {
    if (!_running || _busy || _detector == null) return;
    _busy = true;
    try {
      final inputImage = _toInputImage(image);
      if (inputImage == null) return;
      final poses = await _detector!.processImage(inputImage);
      if (poses.isEmpty) {
        // No body in frame for >2s -> paused, do not count.
        if (DateTime.now().difference(_lastPoseAt) >
            const Duration(seconds: 2)) {
          final ev = evaluator.evaluate(const PoseFrame());
          onEvaluation?.call(ev);
        }
        return;
      }
      _lastPoseAt = DateTime.now();
      // ML Kit returns landmarks in the upright (rotation-corrected)
      // image space, so for a 90°/270° sensor rotation the upright
      // frame's width/height are swapped relative to the raw sensor
      // frame. Normalise against the upright dimensions, or the
      // landmarks would be stretched and the evaluator's geometry
      // would be wrong.
      final rotated =
          _sensorOrientation == 90 || _sensorOrientation == 270;
      final frame = _poseToFrame(
        poses.first,
        rotated ? image.height : image.width,
        rotated ? image.width : image.height,
      );
      final ev = evaluator.evaluate(frame);
      onEvaluation?.call(ev);
      if (ev.repCompleted) onRep?.call();
    } catch (_) {
      // A single bad frame must never kill counting.
    } finally {
      _busy = false;
    }
  }

  /// ML Kit's own example pattern: concatenate the YUV planes and let
  /// the native detector read them with the image's own format/rotation.
  /// FAIL 3 fix: pass the camera's real sensor orientation through
  /// InputImageRotationValue.fromRawValue(...) instead of hardcoding
  /// rotation0deg. The elbow/back angle checks in the evaluator are
  /// rotation-invariant, but the landmark coordinates themselves are
  /// only correct if ML Kit knows the true rotation.
  InputImage? _toInputImage(CameraImage image) {
    try {
      final builder = BytesBuilder();
      for (final plane in image.planes) {
        builder.add(plane.bytes);
      }
      final bytes = builder.takeBytes();
      final format = InputImageFormatValue.fromRawValue(image.format.raw) ??
          InputImageFormat.nv21;
      final rotation =
          InputImageRotationValue.fromRawValue(_sensorOrientation) ??
              InputImageRotation.rotation0deg;
      final metadata = InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: image.planes.first.bytesPerRow,
      );
      return InputImage.fromBytes(bytes: bytes, metadata: metadata);
    } catch (_) {
      return null;
    }
  }

  PoseFrame _poseToFrame(Pose pose, int width, int height) {
    PoseLandmark? lm(PoseLandmarkType type) {
      final p = pose.landmarks[type];
      if (p == null) return null;
      return PoseLandmark(
        p.x / width,
        p.y / height,
        p.likelihood,
      );
    }

    // Side view: use the left side (the side facing the camera).
    // Fall back to the right side if the left side is not detected.
    PoseLandmark? pick(PoseLandmarkType left, PoseLandmarkType right) {
      final l = lm(left);
      if (l != null && l.likelihood >= 0.5) return l;
      return lm(right);
    }

    return PoseFrame(
      shoulder: pick(PoseLandmarkType.leftShoulder, PoseLandmarkType.rightShoulder),
      elbow: pick(PoseLandmarkType.leftElbow, PoseLandmarkType.rightElbow),
      wrist: pick(PoseLandmarkType.leftWrist, PoseLandmarkType.rightWrist),
      hip: pick(PoseLandmarkType.leftHip, PoseLandmarkType.rightHip),
      knee: pick(PoseLandmarkType.leftKnee, PoseLandmarkType.rightKnee),
      ankle: pick(PoseLandmarkType.leftAnkle, PoseLandmarkType.rightAnkle),
    );
  }

  Future<void> stop() async {
    _running = false;
    try {
      await _controller?.stopImageStream();
    } catch (_) {}
    try {
      await _controller?.dispose();
    } catch (_) {}
    try {
      await _detector?.close();
    } catch (_) {}
    _controller = null;
    _detector = null;
    _busy = false;
    evaluator.reset();
  }
}
