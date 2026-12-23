import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

// The package's main library needs Flutter, which a web worker does not have.
// ignore: implementation_imports
import 'package:sherpa_onnx/src/keyword_spotter_config.dart';
// ignore: implementation_imports
import 'package:sherpa_onnx/src/speaker_identification_config.dart';

// ignore: implementation_imports
export 'package:sherpa_onnx/src/keyword_spotter_config.dart';
// ignore: implementation_imports
export 'package:sherpa_onnx/src/online_recognizer_config.dart';
// ignore: implementation_imports
export 'package:sherpa_onnx/src/speaker_identification_config.dart';
// ignore: implementation_imports
export 'package:sherpa_onnx/src/web/vad.dart';

/// Put there by `web/voice/worker.js`.
@JS('Module')
external JSObject get _module;

@JS('Kws')
extension type _Kws._(JSObject _) implements JSObject {
  external _Kws(JSObject config, JSObject module);
  external _Stream createStream();
  external bool isReady(_Stream stream);
  external void decode(_Stream stream);
  external JSObject getResult(_Stream stream);
  external void free();
}

extension type _Stream._(JSObject _) implements JSObject {
  external void acceptWaveform(int sampleRate, JSFloat32Array samples);
  external void inputFinished();
  external void free();
}

class OnlineStream {
  OnlineStream._(this._js);
  final _Stream _js;

  void acceptWaveform({
    required Float32List samples,
    required int sampleRate,
  }) =>
      _js.acceptWaveform(sampleRate, samples.toJS);
  void inputFinished() => _js.inputFinished();
  void free() => _js.free();
}

class KeywordSpotter {
  KeywordSpotter(KeywordSpotterConfig config)
      : _js = _Kws(
          {
            'featConfig': {
              'samplingRate': config.feat.sampleRate,
              'featureDim': config.feat.featureDim,
            },
            'modelConfig': {
              'transducer': {
                'encoder': config.model.transducer.encoder,
                'decoder': config.model.transducer.decoder,
                'joiner': config.model.transducer.joiner,
              },
              'tokens': config.model.tokens,
              'provider': 'cpu',
              'numThreads': 1,
              'debug': 0,
            },
            'maxActivePaths': config.maxActivePaths,
            'numTrailingBlanks': config.numTrailingBlanks,
            'keywordsScore': config.keywordsScore,
            'keywordsThreshold': config.keywordsThreshold,
            'keywords': config.keywordsFile,
          }.jsify()! as JSObject,
          _module,
        );

  final _Kws _js;

  OnlineStream createStream() => OnlineStream._(_js.createStream());
  bool isReady(OnlineStream stream) => _js.isReady(stream._js);
  void decode(OnlineStream stream) => _js.decode(stream._js);
  KeywordResult getResult(OnlineStream stream) => KeywordResult(
        keyword: (_js.getResult(stream._js)['keyword'] as JSString?)?.toDart ??
            '',
      );
  void free() => _js.free();
}

/// The engine's web build cannot compare voices, so nothing uses this.
class SpeakerEmbeddingExtractor {
  SpeakerEmbeddingExtractor({
    required SpeakerEmbeddingExtractorConfig config,
  }) {
    throw UnsupportedError('Voices cannot be told apart on the web.');
  }

  OnlineStream createStream() => throw UnimplementedError();
  bool isReady(OnlineStream stream) => false;
  Float32List compute(OnlineStream stream) => Float32List(0);
  void free() {}
}
