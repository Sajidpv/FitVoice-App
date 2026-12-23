import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../domain/services/rep_counter.dart';

/// Counts reps from the phone's movement during one set.
@lazySingleton
class RepSensor extends ChangeNotifier {
  StreamSubscription<AccelerometerEvent>? _sub;
  RepCounter _counter = RepCounter();

  int get count => _counter.count;

  void start() {
    stop();
    _counter = RepCounter();
    final clock = Stopwatch()..start();
    try {
      _sub = accelerometerEventStream(
        samplingPeriod: SensorInterval.gameInterval,
      ).listen(
        (e) {
          if (_counter.add(clock.elapsed, e.x, e.y, e.z)) notifyListeners();
        },
        onError: (Object _) {},
        cancelOnError: true,
      );
    } catch (_) {
      // No sensor: the user logs as before.
    }
  }

  /// The set is over; its count must not leak into the next one.
  void finish() {
    stop();
    _counter = RepCounter();
  }

  void stop() {
    unawaited(_sub?.cancel());
    _sub = null;
  }
}
