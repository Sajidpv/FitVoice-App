import 'dart:async';

import 'package:web/web.dart' as web;

import 'coach_voice.dart';

/// Uses the browser directly. The plugin's web version loses a cue that
/// interrupts another, and never finishes after an error.
class PlatformVoice implements CoachVoice {
  PlatformVoice(this._onSpeaking);

  final void Function(bool speaking) _onSpeaking;
  double _volume = 1;

  /// Kept so that the browser does not drop it, and its events, half-way.
  web.SpeechSynthesisUtterance? _current;

  @override
  Future<void> speak(String text) {
    final synth = web.window.speechSynthesis..cancel();
    final done = Completer<void>();
    final line = _current = web.SpeechSynthesisUtterance(text)
      ..lang = 'en-US'
      ..volume = _volume;
    void end(web.Event _) {
      // A newer line may already be speaking.
      if (identical(_current, line)) {
        _current = null;
        _onSpeaking(false);
      }
      if (!done.isCompleted) done.complete();
    }

    line.onStart.listen((_) => _onSpeaking(true));
    line.onEnd.listen(end);
    line.onError.listen(end);
    synth.speak(line);
    return done.future;
  }

  @override
  Future<void> stop() async => web.window.speechSynthesis.cancel();

  @override
  Future<void> setVolume(double value) async => _volume = value;
}

extension on web.SpeechSynthesisUtterance {
  Stream<web.Event> get onStart =>
      const web.EventStreamProvider<web.Event>('start').forTarget(this);
  Stream<web.Event> get onEnd =>
      const web.EventStreamProvider<web.Event>('end').forTarget(this);
  Stream<web.Event> get onError =>
      const web.EventStreamProvider<web.Event>('error').forTarget(this);
}
