import 'dart:async';
import 'dart:ui';

import 'package:injectable/injectable.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Hears one free-form sentence. Workout commands use the on-phone engine
/// instead; this is for "start the fatty liver workout", which needs a full
/// vocabulary, so it uses the phone's own speech service.
abstract class AssistantEar {
  /// The sentence, or null if nothing was heard or listening is impossible.
  /// [onWords] shows what has been heard so far.
  Future<String?> listenOnce({required void Function(String) onWords});
  Future<void> cancel();
}

@LazySingleton(as: AssistantEar)
class PhoneAssistantEar implements AssistantEar {
  final SpeechToText _speech = SpeechToText();
  Completer<String?>? _pending;
  String _words = '';

  static const _longest = Duration(seconds: 12);

  /// Commands and plan names are English, whatever language the phone is in.
  static String get _locale =>
      PlatformDispatcher.instance.locale.countryCode == 'IN'
          ? 'en_IN'
          : 'en_US';

  @override
  Future<String?> listenOnce({required void Function(String) onWords}) async {
    await cancel();
    try {
      final available = await _speech.initialize(
        onStatus: (status) {
          if (status == 'done') _finish();
        },
        // Android reports silence as an error; either way listening is over.
        onError: (_) => _finish(),
        options: [SpeechToText.androidNoBluetooth],
      );
      if (!available) return null;
      final pending = _pending = Completer<String?>();
      _words = '';
      await _speech.listen(
        onResult: (result) {
          _words = result.recognizedWords;
          onWords(_words);
          if (result.finalResult) _finish();
        },
        listenOptions: SpeechListenOptions(
          listenMode: ListenMode.confirmation,
          localeId: _locale,
          listenFor: _longest,
        ),
      );
      return await pending.future.timeout(
        _longest + const Duration(seconds: 2),
        onTimeout: () => _words.isEmpty ? null : _words,
      );
    } catch (_) {
      return null;
    } finally {
      _pending = null;
    }
  }

  void _finish() {
    final pending = _pending;
    if (pending == null || pending.isCompleted) return;
    pending.complete(_words.trim().isEmpty ? null : _words);
  }

  @override
  Future<void> cancel() async {
    _finish();
    try {
      await _speech.cancel();
    } catch (_) {}
  }
}
