import 'dart:js_interop';

@JS('navigator.storage.persist')
external JSPromise<JSBoolean> _persist();

/// Asks the browser not to clear the user's workouts when it needs space.
Future<void> keepBrowserData() async => _persist().toDart;
