import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'keyword_detector.dart';
import 'voice_command.dart';
import 'voice_profile.dart';

/// Everything sent either way.
extension type WorkerNote._(JSObject _) implements JSObject {
  external WorkerNote({
    String type,
    JSUint8Array? bytes,
    int? number,
    int? takes,
    bool? accepted,
  });
  external String get type;
  external JSUint8Array? get bytes;
  external int? get number;
  external int? get takes;
  external bool? get accepted;
}

extension type WorkerMessage._(JSObject _) implements JSObject {
  external WorkerNote get data;
}

@JS('Worker')
extension type _Worker._(JSObject _) implements JSObject {
  external _Worker(String url);
  external void postMessage(JSAny? message);
  external void terminate();
  external set onmessage(JSFunction handler);
  external set onerror(JSFunction handler);
}

WorkerNote encodeEvent(VoiceEvent event) => switch (event) {
      HeardCommand(:final command) =>
        WorkerNote(type: 'command', number: command.index),
      HeardTake(:final phrase, :final takes, :final accepted) => WorkerNote(
          type: 'take',
          number: phrase,
          takes: takes,
          accepted: accepted,
        ),
    };

/// Runs the detector in a web worker. The audio never leaves the browser.
class VoiceWorker {
  VoiceWorker._(this._worker);

  /// Changes whenever the voice files do, so that browsers can keep them for
  /// good. Set by `tool/build_web.py`.
  static const _version = String.fromEnvironment('FILES_VERSION');

  static Future<VoiceWorker> start() async {
    final worker = VoiceWorker._(_Worker('voice/worker.js?v=$_version'));
    final ready = Completer<void>();
    worker._worker
      ..onerror = (JSAny? _) {
        if (!ready.isCompleted) ready.completeError('voice worker failed');
      }.toJS
      ..onmessage = (WorkerMessage event) {
        final note = event.data;
        switch (note.type) {
          case 'ready':
            if (!ready.isCompleted) ready.complete();
          case 'failed':
            if (!ready.isCompleted) ready.completeError('voice files');
          case 'command':
            worker.heard.add(HeardCommand(VoiceCommand.values[note.number!]));
          case 'take':
            worker.heard.add(
              HeardTake(
                phrase: note.number!,
                takes: note.takes!,
                accepted: note.accepted!,
              ),
            );
          case 'learnt':
            final bytes = note.bytes?.toDart;
            worker._learnt?.complete(
              bytes == null ? null : VoiceProfile.decode(bytes),
            );
            worker._learnt = null;
        }
      }.toJS;
    try {
      // The first time, the files have to be downloaded.
      await ready.future.timeout(const Duration(minutes: 3));
      return worker;
    } catch (_) {
      worker.dispose();
      rethrow;
    }
  }

  final _Worker _worker;
  final heard = StreamController<VoiceEvent>.broadcast();
  Completer<VoiceProfile?>? _learnt;

  void feed(Uint8List pcm) =>
      _worker.postMessage(WorkerNote(type: 'audio', bytes: pcm.toJS));

  void setProfile(VoiceProfile? profile) => _worker.postMessage(
        WorkerNote(type: 'profile', bytes: profile?.encode().toJS),
      );

  void teach(int? phrase) =>
      _worker.postMessage(WorkerNote(type: 'teach', number: phrase));

  Future<VoiceProfile?> finishTeaching() {
    final learnt = _learnt = Completer<VoiceProfile?>();
    _worker.postMessage(WorkerNote(type: 'finish'));
    return learnt.future;
  }

  /// Browsers cannot tell the coach from the user, so the audio is held back
  /// instead. See [ContinuousSttService].
  void coachSpeaks(bool speaking) {}

  void reset() => _worker.postMessage(WorkerNote(type: 'reset'));

  void dispose() {
    _worker.terminate();
    heard.close();
  }
}
