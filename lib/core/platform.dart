import 'package:flutter/foundation.dart';

/// What a web page cannot do: count steps, notice sleep, read a pulse, feel
/// reps, or remind anyone while it is closed. Screens hide those on the web.
const bool hasPhoneSensors = !kIsWeb;

/// Where the user's data is kept, for sentences like "It stays on this phone".
const String onThisDevice = kIsWeb ? 'in this browser' : 'on this phone';

/// Where permissions are changed.
const String deviceSettings =
    kIsWeb ? 'your browser’s site settings' : 'your phone settings';
