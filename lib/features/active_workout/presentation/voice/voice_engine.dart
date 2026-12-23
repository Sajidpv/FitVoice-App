/// The speech engine. sherpa_onnx leaves keyword spotting out of its own web
/// support, so the web has a thin version of the same classes.
library;

export 'package:sherpa_onnx/sherpa_onnx.dart'
    if (dart.library.js_interop) 'voice_engine_web.dart';
