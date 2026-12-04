import 'dart:async';
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart'
    hide PoseLandmark;
import 'pose_evaluator.dart';

/// Camera body-tracking v4 — on-device only, nothing uploaded/saved.
///
/// WHAT WAS WRONG IN v3 (why counting never worked on Jeetu's phone):
///   1. BACK camera only. The reference screenshot — and how Jeetu
///      actually uses it — is FRONT camera, phone on the floor in
///      front of him, facing him. With the back camera he could not
///      even see himself, and the evaluator was built for a side view
///      he never used.
///   2. YUV → NV21 was WRONG. The camera gives YUV420 planar frames
///      (Y, U, V planes, each with its own bytesPerRow stride, which
///      is often wider than the image). v3 concatenated the raw plane
///      bytes and told ML Kit the format was NV21 (Y + interleaved
///      VU). That is a different layout — the detector was reading
///      garbage, so it returned NO poses on many phones. v4 converts
///      YUV420 → NV21 properly, row by row, respecting bytesPerRow,
///      and interleaves V/U. If the camera already gives NV21, the
///      planes are used as-is.
///   3. PoseDetector was created with default options (single-image
///      mode). v4 uses STREAM mode, which is what ML Kit documents
///      for a live camera feed — lower latency, sequential frames.
///
/// v4:
///   * FRONT camera by default (matches the reference screenshot),
///     with a live flip button to the back camera (side view).
///   * Full landmark set (both sides + nose) so the evaluator can
///     detect front vs side view and the skeleton overlay can draw
///     the whole body.
///   * Likelihood floor 0.3 (see PoseEvaluator) — v3's 0.5 dropped
///     most side-on joints.
///   * `onFrame` streams the latest PoseFrame for the orange skeleton
///     overlay; `onDebug` streams a live status line so the user can
///     see why a rep is not counting.
class CameraPoseService {
  final PoseEvaluator evaluator = PoseEvaluator();

  void Function(PoseEvaluation evaluation)? onEvaluation;
  void Function()? onRep;
  void Function(String message)? onError;

  /// Latest frame for the skeleton overlay (normalised 0..1 coords).
  void Function(PoseFrame frame, bool isFrontCamera)? onFrame;

  /// Live debug line: detection rate, landmarks, view, phase.
  void Function(String debug)? onDebug;

  CameraController? _controller;
  PoseDetector? _detector;
  bool _busy = false;
  bool _running = false;
  int _sensorOrientation = 0;
  DateTime _lastPoseAt = DateTime.now();
  CameraLensDirection _lens = CameraLensDirection.front;
  int _framesSeen = 0;
  int _posesSeen = 0;
  DateTime _statsSince = DateTime.now();

  CameraController? get controller => _controller;
  bool get isRunning => _running;
  bool get isInitialized => _controller?.value.isInitialized ?? false;
  bool get isFrontCamera => _lens == CameraLensDirection.front;
  CameraLensDirection get lensDirection => _lens;

  Future<bool> start({bool front = true}) async {
    _lens =
        front ? CameraLensDirection.front : CameraLensDirection.back;
    return _startWithLens(_lens);
  }

  Future<bool> _startWithLens(CameraLensDirection lens) async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        onError?.call('Camera not found on this phone.');
        return false;
      }
      final chosen = cameras.firstWhere(
        (c) => c.lensDirection == lens,
        orElse: () => cameras.first,
      );
      _lens = chosen.lensDirection;
      _detector ??= PoseDetector(
        options: PoseDetectorOptions(
          mode: PoseDetectionMode.stream,
          model: PoseDetectionModel.base,
        ),
      );
      _sensorOrientation = chosen.sensorOrientation;
      _controller = CameraController(
        chosen,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      await _controller!.initialize();
      _running = true;
      _lastPoseAt = DateTime.now();
      _framesSeen = 0;
      _posesSeen = 0;
      _statsSince = DateTime.now();
      await _controller!.startImageStream(_onImage);
      return true;
    } catch (e) {
      onError?.call('Camera could not start: $e');
      await stop();
      return false;
    }
  }

  /// Flip front <-> back while counting. The detector and the
  /// evaluator survive the flip; the evaluator is reset because the
  /// view (front vs side) and the baseline change with the camera.
  Future<bool> switchCamera() async {
    if (!_running) return start(front: !isFrontCamera);
    final next = isFrontCamera
        ? CameraLensDirection.back
        : CameraLensDirection.front;
    try {
      await _controller?.stopImageStream();
    } catch (_) {}
    try {
      await _controller?.dispose();
    } catch (_) {}
    _controller = null;
    evaluator.reset();
    return _startWithLens(next);
  }

  /// Calibrate against the top position: call while the user holds
  /// arms straight at the top. The evaluator records this body's
  /// baseline (arm distance / shoulder height).
  void calibrate(PoseFrame frame) => evaluator.calibrate(frame);

  Future<void> _onImage(CameraImage image) async {
    if (!_running || _busy || _detector == null) return;
    _busy = true;
    try {
      _framesSeen++;
      final inputImage = _toInputImage(image);
      if (inputImage == null) return;
      final poses = await _detector!.processImage(inputImage);
      if (poses.isEmpty) {
        if (DateTime.now().difference(_lastPoseAt) >
            const Duration(seconds: 2)) {
          final ev = evaluator.evaluate(const PoseFrame());
          onEvaluation?.call(ev);
        }
        _emitDebug();
        return;
      }
      _lastPoseAt = DateTime.now();
      _posesSeen++;
      final rotated =
          _sensorOrientation == 90 || _sensorOrientation == 270;
      final frame = _poseToFrame(
        poses.first,
        rotated ? image.height : image.width,
        rotated ? image.width : image.height,
      );
      onFrame?.call(frame, isFrontCamera);
      final ev = evaluator.evaluate(frame);
      onEvaluation?.call(ev);
      if (ev.repCompleted) onRep?.call();
      _emitDebug();
    } catch (_) {
      // A single bad frame must never kill counting.
    } finally {
      _busy = false;
    }
  }

  void _emitDebug() {
    final secs = DateTime.now().difference(_statsSince).inSeconds;
    if (secs >= 2 && _framesSeen > 0) {
      final rate = _posesSeen / _framesSeen;
      onDebug?.call(
          'Pose ${(rate * 100).round()}% frames • ${_framesSeen} frames');
      _framesSeen = 0;
      _posesSeen = 0;
      _statsSince = DateTime.now();
    }
  }

  /// YUV420 (planar, strided) -> NV21 (Y + interleaved VU), which is
  /// what ML Kit expects when we declare InputImageFormat.nv21.
  /// The v3 bug was concatenating the raw planes: with a bytesPerRow
  /// wider than the image width, and U/V as separate planes instead
  /// of interleaved VU, the detector saw a scrambled image and
  /// returned no poses. This conversion copies row by row and
  /// interleaves V then U per NV21.
  Uint8List _yuv420ToNv21(CameraImage image) {
    final width = image.width;
    final height = image.height;
    final yPlane = image.planes[0];
    final uPlane = image.planes[1];
    final vPlane = image.planes[2];
    final out = Uint8List(width * height * 3 ~/ 2);
    // Y plane, row by row (skip stride padding).
    var outPos = 0;
    for (var row = 0; row < height; row++) {
      final src = row * yPlane.bytesPerRow;
      out.setRange(outPos, outPos + width,
          yPlane.bytes.sublist(src, src + width));
      outPos += width;
    }
    // Chroma: NV21 interleaves V,U per 2x2 block. U/V planes are
    // half resolution; copy row by row, interleaving V then U.
    final chromaHeight = height ~/ 2;
    final chromaWidth = width ~/ 2;
    for (var row = 0; row < chromaHeight; row++) {
      for (var col = 0; col < chromaWidth; col++) {
        final u = uPlane.bytes[row * uPlane.bytesPerRow + col];
        final v = vPlane.bytes[row * vPlane.bytesPerRow + col];
        out[outPos++] = v;
        out[outPos++] = u;
      }
    }
    return out;
  }

  InputImage? _toInputImage(CameraImage image) {
    try {
      final format =
          InputImageFormatValue.fromRawValue(image.format.raw);
      final Uint8List bytes;
      final InputImageFormat outFormat;
      if (format == InputImageFormat.nv21) {
        // Already NV21: planes are Y + interleaved VU.
        final builder = BytesBuilder();
        for (final plane in image.planes) {
          builder.add(plane.bytes);
        }
        bytes = builder.takeBytes();
        outFormat = InputImageFormat.nv21;
      } else {
        bytes = _yuv420ToNv21(image);
        outFormat = InputImageFormat.nv21;
      }
      final rotation =
          InputImageRotationValue.fromRawValue(_sensorOrientation) ??
              InputImageRotation.rotation0deg;
      final metadata = InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: outFormat,
        bytesPerRow: image.width,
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
      return PoseLandmark(p.x / width, p.y / height, p.likelihood);
    }

    return PoseFrame(
      leftShoulder: lm(PoseLandmarkType.leftShoulder),
      rightShoulder: lm(PoseLandmarkType.rightShoulder),
      leftElbow: lm(PoseLandmarkType.leftElbow),
      rightElbow: lm(PoseLandmarkType.rightElbow),
      leftWrist: lm(PoseLandmarkType.leftWrist),
      rightWrist: lm(PoseLandmarkType.rightWrist),
      leftHip: lm(PoseLandmarkType.leftHip),
      rightHip: lm(PoseLandmarkType.rightHip),
      leftKnee: lm(PoseLandmarkType.leftKnee),
      rightKnee: lm(PoseLandmarkType.rightKnee),
      leftAnkle: lm(PoseLandmarkType.leftAnkle),
      rightAnkle: lm(PoseLandmarkType.rightAnkle),
      nose: lm(PoseLandmarkType.nose),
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
