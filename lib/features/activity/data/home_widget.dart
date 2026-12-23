import 'dart:async';

import 'package:flutter/services.dart';
import 'package:injectable/injectable.dart';

/// The Android home screen widgets. They read a small set of numbers that
/// the app leaves for them, and can add water while the app is closed.
abstract class HomeWidgets {
  Future<void> show({
    required String day,
    required int steps,
    required int stepGoal,
    required int activeMinutes,
    required int water,
    required int waterGoal,
  });

  /// Millilitres added from a widget since last asked, by day.
  Future<Map<String, int>> takeWater();

  /// Screens asked for by tapping a widget.
  Stream<String> get opened;
}

@LazySingleton(as: HomeWidgets)
class AndroidHomeWidgets implements HomeWidgets {
  AndroidHomeWidgets() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'open') _opened.add(call.arguments as String);
    });
    unawaited(_first());
  }

  static const _channel = MethodChannel('fitvoice/widget');

  /// Holds the request until the app is ready to listen.
  final _opened = StreamController<String>();

  Future<void> _first() async {
    try {
      final route = await _channel.invokeMethod<String>('launchRoute');
      if (route != null) _opened.add(route);
    } catch (_) {
      // No widgets on this platform.
    }
  }

  @override
  Stream<String> get opened => _opened.stream;

  @override
  Future<void> show({
    required String day,
    required int steps,
    required int stepGoal,
    required int activeMinutes,
    required int water,
    required int waterGoal,
  }) async {
    try {
      await _channel.invokeMethod<void>('show', {
        'day': day,
        'steps': steps,
        'stepGoal': stepGoal,
        'activeMinutes': activeMinutes,
        'water': water,
        'waterGoal': waterGoal,
      });
    } catch (_) {}
  }

  @override
  Future<Map<String, int>> takeWater() async {
    try {
      return await _channel.invokeMapMethod<String, int>('takeWater') ??
          const {};
    } catch (_) {
      return const {};
    }
  }
}
