import 'dart:async';

import 'package:fitvoice/features/active_workout/domain/entities/script_segment.dart';

/// ─── Engine output events (plain sealed Dart — no codegen) ───────────────

sealed class EngineEvent {
  const EngineEvent();
}

final class SegmentChanged extends EngineEvent {
  const SegmentChanged(this.index, this.segment);
  final int index;
  final ScriptSegment segment;
}

final class EngineTick extends EngineEvent {
  const EngineTick({
    required this.index,
    required this.segment,
    required this.elapsed,
    this.remaining,
    this.progress,
  });
  final int index;
  final ScriptSegment segment;
  final Duration elapsed;

  /// null for open-ended (reps) segments.
  final Duration? remaining;

  /// 0..1 for timed segments, null for open-ended.
  final double? progress;
}

final class EnginePaused extends EngineEvent {
  const EnginePaused();
}

final class EngineResumed extends EngineEvent {
  const EngineResumed();
}

final class EngineCompleted extends EngineEvent {
  const EngineCompleted();
}

final class EngineStopped extends EngineEvent {
  const EngineStopped();
}

enum EngineStatus { idle, running, paused, completed, stopped }

/// Pure Dart timer engine (TDD §5). Zero Flutter imports.
///
/// Time model: every computation derives from `now()` against the wall-clock
/// timestamp at which the current segment started. Ticks are stateless
/// "recompute" signals, so:
/// - backgrounding loses nothing — the next tick catches up, advancing
///   through as many timed segments as wall time dictates;
/// - tick jitter/drift cannot accumulate (no Timer.periodic arithmetic).
class WorkoutTimerEngine {
  WorkoutTimerEngine(this.script, {DateTime Function()? now})
      : _now = now ?? DateTime.now;

  final SessionScript script;
  final DateTime Function() _now;

  final _events = StreamController<EngineEvent>.broadcast();
  Stream<EngineEvent> get events => _events.stream;

  EngineStatus _status = EngineStatus.idle;
  EngineStatus get status => _status;

  int _index = -1;
  int get currentIndex => _index;
  ScriptSegment? get currentSegment =>
      (_index >= 0 && _index < script.segments.length)
          ? script.segments[_index]
          : null;

  DateTime? _segmentStartedAt;
  Duration _extra = Duration.zero;
  DateTime? _pausedAt;

  void start() {
    if (_status != EngineStatus.idle) return;
    _status = EngineStatus.running;
    _enterSegment(0, _now());
    if (_status == EngineStatus.running) _emitTick(_now());
  }

  /// Heartbeat: recompute from wall clock, advancing past any timed
  /// segments whose end has passed (catch-up after backgrounding).
  void tick() {
    if (_status != EngineStatus.running) return;
    final now = _now();
    _advancePastExpired(now);
    if (_status == EngineStatus.running) _emitTick(now);
  }

  void pause() {
    if (_status != EngineStatus.running) return;
    // Settle segment position before freezing time.
    _advancePastExpired(_now());
    if (_status != EngineStatus.running) return;
    _pausedAt = _now();
    _status = EngineStatus.paused;
    _events.add(const EnginePaused());
  }

  void resume() {
    if (_status != EngineStatus.paused) return;
    final now = _now();
    // Shift the segment's start forward by exactly the paused span, so
    // elapsed/remaining are identical to the moment of pause.
    _segmentStartedAt = _segmentStartedAt!.add(now.difference(_pausedAt!));
    _pausedAt = null;
    _status = EngineStatus.running;
    _events.add(const EngineResumed());
    _emitTick(now);
  }

  /// Skip current segment / complete an open-ended (reps) segment.
  void skip() {
    if (_status != EngineStatus.running) return;
    final now = _now();
    _enterSegment(_index + 1, now);
    if (_status == EngineStatus.running) _emitTick(now);
  }

  /// Adds time to the current timed segment ("+20 sec" while resting).
  void extend(Duration by) {
    if (_status != EngineStatus.running) return;
    if (script.segments[_index].duration == null) return;
    _extra += by;
    _emitTick(_now());
  }

  /// User abort → partial session (flows §4 "stop"). Terminal.
  void stop() {
    if (_status == EngineStatus.completed ||
        _status == EngineStatus.stopped ||
        _status == EngineStatus.idle) {
      return;
    }
    _status = EngineStatus.stopped;
    _events.add(const EngineStopped());
  }

  void dispose() {
    _events.close();
  }

  // ── internals ──────────────────────────────────────────────────────────

  void _enterSegment(int index, DateTime at) {
    if (index >= script.segments.length) {
      _status = EngineStatus.completed;
      _events.add(const EngineCompleted());
      return;
    }
    _index = index;
    _segmentStartedAt = at;
    _extra = Duration.zero;
    _events.add(SegmentChanged(index, script.segments[index]));
  }

  void _advancePastExpired(DateTime now) {
    while (_status == EngineStatus.running) {
      final seg = script.segments[_index];
      final duration = seg.duration;
      if (duration == null) return; // open-ended: never auto-advance
      final end = _segmentStartedAt!.add(duration + _extra);
      if (now.isBefore(end)) return;
      // Carry overflow: next segment starts exactly when this one ended.
      _enterSegment(_index + 1, end);
    }
  }

  void _emitTick(DateTime now) {
    final seg = script.segments[_index];
    var elapsed = now.difference(_segmentStartedAt!);
    if (elapsed.isNegative) elapsed = Duration.zero;
    Duration? remaining;
    double? progress;
    final planned = seg.duration;
    if (planned != null) {
      final duration = planned + _extra;
      if (elapsed > duration) elapsed = duration;
      remaining = duration - elapsed;
      progress = duration.inMilliseconds == 0
          ? 1
          : elapsed.inMilliseconds / duration.inMilliseconds;
    }
    _events.add(EngineTick(
      index: _index,
      segment: seg,
      elapsed: elapsed,
      remaining: remaining,
      progress: progress,
    ));
  }
}
