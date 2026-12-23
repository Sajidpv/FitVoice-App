import 'package:flutter/services.dart';
import 'package:injectable/injectable.dart';

import '../domain/step_analysis.dart';

class StepSupport {
  const StepSupport({
    this.allDay = false,
    this.live = false,
    this.permission = false,
  });

  /// Can count while the app is closed.
  final bool allDay;

  /// Has a step sensor for walks the user starts.
  final bool live;
  final bool permission;
}

/// The phone's step sensor.
abstract class StepSource {
  Future<StepSupport> support();
  Future<bool> askPermission();
  Future<void> startRecording();
  Future<void> stopRecording();
  Future<List<StepMinute>> read(DateTime from, DateTime to);

  /// Sleep, noticed from the phone lying still in the dark.
  Future<void> startSleep();
  Future<void> stopSleep();

  /// Nights noticed since last asked.
  Future<List<Span>> takeSleep();

  /// Steps since the phone last started.
  Stream<int> liveCount();
}

@LazySingleton(as: StepSource)
class PhoneStepSource implements StepSource {
  static const _methods = MethodChannel('fitvoice/activity');
  static const _events = EventChannel('fitvoice/steps');

  @override
  Future<StepSupport> support() async {
    try {
      final map = await _methods.invokeMapMethod<String, bool>('status');
      return StepSupport(
        allDay: map?['allDay'] ?? false,
        live: map?['live'] ?? false,
        permission: map?['permission'] ?? false,
      );
    } catch (_) {
      return const StepSupport(); // iOS and tests: not built
    }
  }

  @override
  Future<bool> askPermission() async =>
      await _methods.invokeMethod<bool>('requestPermission') ?? false;

  @override
  Future<void> startRecording() => _methods.invokeMethod<void>('subscribe');

  @override
  Future<void> stopRecording() => _methods.invokeMethod<void>('unsubscribe');

  @override
  Future<List<StepMinute>> read(DateTime from, DateTime to) async {
    final rows = await _methods.invokeListMethod<List<Object?>>('read', {
      'from': from.millisecondsSinceEpoch ~/ 1000,
      'to': to.millisecondsSinceEpoch ~/ 1000,
    });
    return [
      for (final row in rows ?? const <List<Object?>>[])
        (
          at: DateTime.fromMillisecondsSinceEpoch((row[0]! as int) * 1000),
          steps: row[1]! as int,
        ),
    ];
  }

  @override
  Future<void> startSleep() => _methods.invokeMethod<void>('startSleep');

  @override
  Future<void> stopSleep() => _methods.invokeMethod<void>('stopSleep');

  @override
  Future<List<Span>> takeSleep() async {
    final rows =
        await _methods.invokeListMethod<List<Object?>>('takeSleep') ?? const [];
    return [
      for (final r in rows)
        (
          from: DateTime.fromMillisecondsSinceEpoch(r[0]! as int),
          to: DateTime.fromMillisecondsSinceEpoch(r[1]! as int),
        ),
    ];
  }

  @override
  Stream<int> liveCount() =>
      _events.receiveBroadcastStream().map((count) => count as int);
}
