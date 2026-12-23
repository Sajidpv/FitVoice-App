import 'package:fitvoice/features/active_workout/domain/entities/script_segment.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'timer_state.freezed.dart';

@freezed
sealed class TimerState with _$TimerState {
  const factory TimerState.initial() = TimerInitial;

  /// Engine running. Phase (preparing/working/resting) is `segment.type`.
  /// [remaining]/[progress] are null for open-ended reps segments.
  const factory TimerState.runInProgress({
    required ScriptSegment segment,
    required int segmentIndex,
    required Duration elapsed,
    Duration? remaining,
    double? progress,
  }) = TimerRunInProgress;

  /// Snapshot frozen at the moment of pause (TDD §5 paused(from)).
  const factory TimerState.runPaused({
    required ScriptSegment segment,
    required int segmentIndex,
    required Duration elapsed,
    Duration? remaining,
    double? progress,
  }) = TimerRunPaused;

  const factory TimerState.runCompleted() = TimerRunCompleted;

  /// User-aborted → partial session saved as incomplete (flows §4).
  const factory TimerState.runStopped() = TimerRunStopped;
}
