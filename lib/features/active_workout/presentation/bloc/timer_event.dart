import 'package:fitvoice/features/active_workout/domain/services/workout_timer_engine.dart';
import 'package:fitvoice/features/active_workout/domain/entities/script_segment.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'timer_event.freezed.dart';

@freezed
sealed class TimerEvent with _$TimerEvent {
  /// Start a compiled session (active workout, flows §4).
  const factory TimerEvent.startRequested(SessionScript script) =
      TimerStartRequested;

  /// Quick timer: dynamic duration → single-segment script (TDD §5,
  /// "set timer five minutes"). Voice and keypad both land here.
  const factory TimerEvent.durationSubmitted(Duration duration) =
      TimerDurationSubmitted;

  const factory TimerEvent.pauseRequested() = TimerPauseRequested;
  const factory TimerEvent.resumeRequested() = TimerResumeRequested;
  const factory TimerEvent.skipRequested() = TimerSkipRequested;
  const factory TimerEvent.stopRequested() = TimerStopRequested;

  /// Add time to the current rest or timed set.
  const factory TimerEvent.extendRequested(Duration by) =
      TimerExtendRequested;

  /// "Done" by voice: the set was performed. The screen logs it, then the
  /// timer moves on like a skip.
  const factory TimerEvent.setDoneRequested() = TimerSetDoneRequested;

  /// Internal: engine → bloc bridge. Voice commands and buttons dispatch
  /// the public events above — identical path (TDD §6).
  const factory TimerEvent.engineEventReceived(EngineEvent engineEvent) =
      TimerEngineEventReceived;
}
