/// Runs the keyword detector off the UI thread: an isolate on phones, a web
/// worker in browsers.
library;

export 'voice_worker_io.dart' if (dart.library.js_interop) 'voice_worker_web.dart';
