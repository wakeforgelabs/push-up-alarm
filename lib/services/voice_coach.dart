import 'package:flutter_tts/flutter_tts.dart';

/// Voice coach: short spoken feedback during the challenge.
/// Hindi (hi-IN) first, English (en-IN) fallback. Speaks only when
/// [enabled] and throttles repeats of the same phrase so the alarm
/// does not talk over itself. All synthesis is on-device (system TTS).
class VoiceCoach {
  final FlutterTts _tts = FlutterTts();
  bool _ready = false;
  bool enabled = true;
  String _lastSpoken = '';
  DateTime _lastAt = DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> init() async {
    try {
      // hi-IN may not be installed on the device; the engine falls back.
      final lang = await _tts.setLanguage('hi-IN');
      if (lang != 1) await _tts.setLanguage('en-IN');
      await _tts.setSpeechRate(0.95);
      await _tts.setPitch(1.0);
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  /// Speak [text], at most once per [minGap] for the same phrase.
  Future<void> speak(String text,
      {Duration minGap = const Duration(seconds: 2)}) async {
    if (!enabled || !_ready || text.isEmpty) return;
    final now = DateTime.now();
    if (text == _lastSpoken && now.difference(_lastAt) < minGap) return;
    _lastSpoken = text;
    _lastAt = now;
    try {
      await _tts.speak(text);
    } catch (_) {
      // TTS unavailable — counting continues silently.
    }
  }

  /// Change the voice language at runtime (Settings: hi-IN / en-IN).
  Future<void> setLanguage(String lang) async {
    try {
      final ok = await _tts.setLanguage(lang);
      if (ok != 1) await _tts.setLanguage('en-IN');
    } catch (_) {}
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }

  Future<void> dispose() async {
    await stop();
  }
}
