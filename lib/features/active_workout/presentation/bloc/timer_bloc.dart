import 'dart:async';

import 'package:fitvoice/core/services/clock_service.dart';
import 'package:fitvoice/core/services/ticker_service.dart';
import 'package:fitvoice/features/active_workout/domain/entities/script_segment.dart';
import 'package:fitvoice/features/active_workout/domain/services/session_script_compiler.dart';
import 'package:fitvoice/features/active_workout/domain/services/workout_timer_engine.dart';
import 'package:fitvoice/features/active_workout/presentation/bloc/timer_event.dart';
import 'package:fitvoice/features/active_workout/presentation/bloc/timer_state.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

/// ViewModel for any timed run: active workout segments AND the standalone
/// quick timer (same bloc/engine, different script — TDD §§5,8).
///
/// Side effects (TTS cues, haptics, wakelock) are NOT here: they attach as
/// BlocListeners in Phase 4, per TDD §5 "side-effect listeners, not in the
/// engine".
@injectable
class TimerBloc extends Bloc<TimerEvent, TimerState> {
  TimerBloc(this._clock, this._ticker, this._compiler)
      : super(const TimerState.initial()) {
    on<TimerStartRequested>(_onStartRequested);
    on<TimerDurationSubmitted>(_onDurationSubmitted);
    on<TimerPauseRequested>((_, __) => _engine?.pause());
    on<TimerResumeRequested>((_, __) => _engine?.resume());
    on<TimerSkipRequested>((_, __) => _engine?.skip());
    on<TimerSetDoneRequested>((_, __) => _engine?.skip());
    on<TimerExtendRequested>((e, _) => _engine?.extend(e.by));
    on<TimerStopRequested>((_, __) => _engine?.stop());
    on<TimerEngineEventReceived>(_onEngineEvent);
  }

  static const tickInterval = Duration(milliseconds: 200);

  final ClockService _clock;
  final TickerService _ticker;
  final SessionScriptCompiler _compiler;

  WorkoutTimerEngine? _engine;
  StreamSubscription<EngineEvent>? _engineSub;
  StreamSubscription<void>? _tickerSub;

  // Last-known snapshot so pause/resume can re-emit without a fresh tick.
  ScriptSegment? _segment;
  int _segmentIndex = 0;
  Duration _elapsed = Duration.zero;
  Duration? _remaining;
  double? _progress;

  void _onStartRequested(TimerStartRequested event, Emitter<TimerState> emit) {
    // Starting over: tell listeners the old run is gone, so its unfinished
    // set is not mistaken for a completed one.
    if (_engine != null) emit(const TimerState.initial());
    _teardown();
    final engine = WorkoutTimerEngine(event.script, now: _clock.now);
    _engine = engine;
    _engineSub = engine.events
        .listen((e) => add(TimerEvent.engineEventReceived(e)));
    engine.start();
    _tickerSub =
        _ticker.tick(tickInterval).listen((_) => _engine?.tick());
  }

  void _onDurationSubmitted(
      TimerDurationSubmitted event, Emitter<TimerState> emit) {
    add(TimerEvent.startRequested(_compiler.singleTimer(event.duration)));
  }

  void _onEngineEvent(
      TimerEngineEventReceived event, Emitter<TimerState> emit) {
    switch (event.engineEvent) {
      case SegmentChanged(:final index, :final segment):
        _segmentIndex = index;
        _segment = segment;
        _elapsed = Duration.zero;
        _remaining = segment.duration;
        _progress = segment.isOpenEnded ? null : 0;
        // Emit every segment, including ones passed while backgrounded, so
        // the set logger sees each timed set. An identical first tick is
        // dropped by the bloc.
        emit(_runningSnapshot());
      case EngineTick(
          :final index,
          :final segment,
          :final elapsed,
          :final remaining,
          :final progress
        ):
        _segmentIndex = index;
        _segment = segment;
        _elapsed = elapsed;
        _remaining = remaining;
        _progress = progress;
        emit(_runningSnapshot());
      case EnginePaused():
        if (_segment != null) {
          emit(TimerState.runPaused(
            segment: _segment!,
            segmentIndex: _segmentIndex,
            elapsed: _elapsed,
            remaining: _remaining,
            progress: _progress,
          ));
        }
      case EngineResumed():
        // Engine emits a tick right after; nothing to emit here.
        break;
      case EngineCompleted():
        _cancelTicker();
        emit(const TimerState.runCompleted());
      case EngineStopped():
        _cancelTicker();
        emit(const TimerState.runStopped());
    }
  }

  TimerState _runningSnapshot() => TimerState.runInProgress(
        segment: _segment!,
        segmentIndex: _segmentIndex,
        elapsed: _elapsed,
        remaining: _remaining,
        progress: _progress,
      );

  void _cancelTicker() {
    _tickerSub?.cancel();
    _tickerSub = null;
  }

  void _teardown() {
    _cancelTicker();
    _engineSub?.cancel();
    _engineSub = null;
    _engine?.dispose();
    _engine = null;
  }

  @override
  Future<void> close() {
    _teardown();
    return super.close();
  }
}
