import 'dart:js_interop';
import 'dart:typed_data';

import 'keyword_detector.dart';
import 'voice_profile.dart';
import 'voice_worker_web.dart';

@JS('onmessage')
external set _onMessage(JSFunction handler);

@JS('postMessage')
external void _post(JSAny? message);

/// The web worker's side of [VoiceWorker]. Compiled on its own by
/// `tool/build_web.py`; `web/voice/worker.js` loads the engine first.
void main() {
  final detector = KeywordDetector(
    const VoiceModelPaths('/voice'),
    tellsVoicesApart: false,
  );

  void send(VoiceEvent event) => _post(encodeEvent(event));

  _onMessage = (WorkerMessage event) {
    final message = event.data;
    switch (message.type) {
      case 'audio':
        detector.feed(pcmToFloat(message.bytes!.toDart)).forEach(send);
      case 'profile':
        final bytes = message.bytes?.toDart;
        detector.profile = bytes == null ? null : VoiceProfile.decode(bytes);
      case 'teach':
        detector.teach(message.number);
      case 'finish':
        _post(
          WorkerNote(
            type: 'learnt',
            bytes: detector.finishTeaching()?.encode().toJS,
          ),
        );
      case 'reset':
        detector.reset();
    }
  }.toJS;
  _post(WorkerNote(type: 'ready'));
}

Float32List pcmToFloat(Uint8List pcm) {
  final data = ByteData.sublistView(pcm);
  return Float32List.fromList([
    for (var i = 0; i + 1 < pcm.length; i += 2)
      data.getInt16(i, Endian.little) / 32768,
  ]);
}
