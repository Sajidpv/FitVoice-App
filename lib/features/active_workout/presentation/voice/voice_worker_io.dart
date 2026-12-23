import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'keyword_detector.dart';
import 'voice_engine.dart' as sherpa;
import 'voice_profile.dart';

/// Runs the [KeywordDetector] off the UI thread.
class VoiceWorker {
  VoiceWorker._(this._isolate, this._send, this._replies, this.heard);

  static Future<VoiceWorker> start() async {
    final folder = await _unpackModels();
    final replies = ReceivePort();
    final isolate = await Isolate.spawn(
      _run,
      (replies.sendPort, folder),
      onError: replies.sendPort,
      debugName: 'voice',
    );
    final heard = StreamController<VoiceEvent>.broadcast();
    final ready = Completer<SendPort>();
    replies.listen((message) {
      switch (message) {
        case SendPort():
          ready.complete(message);
        case VoiceEvent():
          heard.add(message);
        case List():
          // [error, stack] from the isolate.
          if (!ready.isCompleted) ready.completeError('${message.first}');
      }
    });
    try {
      final send = await ready.future.timeout(const Duration(seconds: 20));
      return VoiceWorker._(isolate, send, replies, heard);
    } catch (_) {
      isolate.kill();
      replies.close();
      rethrow;
    }
  }

  final Isolate _isolate;
  final SendPort _send;
  final ReceivePort _replies;
  final StreamController<VoiceEvent> heard;

  /// 16-bit mono PCM at 16 kHz.
  void feed(Uint8List pcm) => _send.send(pcm);
  void setProfile(VoiceProfile? profile) =>
      _send.send(('profile', profile?.encode()));

  /// Collects attempts at one phrase; null goes back to commands.
  void teach(int? phrase) => _send.send(('teach', phrase));

  /// The voice learnt from those attempts, or null if there were too few.
  Future<VoiceProfile?> finishTeaching() async {
    final answer = ReceivePort();
    _send.send(('finish', answer.sendPort));
    final bytes = await answer.first as Uint8List?;
    return bytes == null ? null : VoiceProfile.decode(bytes);
  }

  void reset() => _send.send('reset');
  void coachSpeaks(bool speaking) => _send.send(('coach', speaking));

  void dispose() {
    _isolate.kill();
    _replies.close();
    heard.close();
  }

  /// The engine reads files, not assets, so they are copied out once per
  /// app version.
  static Future<String> _unpackModels() async {
    final support = await getApplicationSupportDirectory();
    final folder = Directory('${support.path}/voice');
    await folder.create(recursive: true);
    for (final name in VoiceModelPaths.files) {
      final data = await rootBundle.load('assets/voice/$name');
      final file = File('${folder.path}/$name');
      // keywords.txt is small and may change without changing size.
      if (name != 'keywords.txt' &&
          file.existsSync() &&
          file.lengthSync() == data.lengthInBytes) {
        continue;
      }
      await file.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
    }
    return folder.path;
  }

  static void _run((SendPort, String) start) {
    final (reply, folder) = start;
    sherpa.initBindings();
    final detector = KeywordDetector(VoiceModelPaths(folder));
    final inbox = ReceivePort();
    inbox.listen((message) {
      switch (message) {
        case Uint8List():
          detector.feed(pcmToFloat(message)).forEach(reply.send);
        case ('profile', final Uint8List? bytes):
          detector.profile = bytes == null ? null : VoiceProfile.decode(bytes);
        case ('teach', final int? phrase):
          detector.teach(phrase);
        case ('finish', final SendPort answer):
          answer.send(detector.finishTeaching()?.encode());
        case ('coach', final bool speaking):
          detector.coachSpeaks(speaking);
        case 'reset':
          detector.reset();
      }
    });
    reply.send(inbox.sendPort);
  }

  static Float32List pcmToFloat(Uint8List pcm) {
    final data = ByteData.sublistView(pcm);
    return Float32List.fromList([
      for (var i = 0; i + 1 < pcm.length; i += 2)
        data.getInt16(i, Endian.little) / 32768,
    ]);
  }
}
