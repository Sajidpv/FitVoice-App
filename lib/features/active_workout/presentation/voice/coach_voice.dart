import 'coach_voice_phone.dart' if (dart.library.js_interop) 'coach_voice_web.dart';

/// The device's text-to-speech.
abstract class CoachVoice {
  factory CoachVoice(void Function(bool speaking) onSpeaking) = PlatformVoice;

  /// Interrupts anything being said. Ends when [text] has been spoken.
  Future<void> speak(String text);
  Future<void> stop();
  Future<void> setVolume(double value);
}
