import 'package:flutter_tts/flutter_tts.dart';

import 'coach_voice.dart';

class PlatformVoice implements CoachVoice {
  PlatformVoice(void Function(bool speaking) onSpeaking) {
    _tts
      ..setStartHandler(() => onSpeaking(true))
      ..setCompletionHandler(() => onSpeaking(false))
      ..setCancelHandler(() => onSpeaking(false))
      ..setErrorHandler((_) => onSpeaking(false));
  }

  final FlutterTts _tts = FlutterTts();
  double _volume = 1;
  Future<void>? _configured;

  @override
  Future<void> speak(String text) async {
    await _ensureConfigured();
    await _tts.stop();
    await _tts.speak(text);
  }

  @override
  Future<void> stop() => _tts.stop();

  @override
  Future<void> setVolume(double value) async {
    _volume = value;
    await _ensureConfigured();
    await _tts.setVolume(value);
  }

  Future<void> _ensureConfigured() => _configured ??= _configure();

  Future<void> _configure() async {
    await _tts.awaitSpeakCompletion(true);
    await _tts.setLanguage('en-US');
    await _tts.setSpeechRate(0.5);
    await _tts.setVolume(_volume);
    await _tts.setPitch(1.0);
  }
}
