import 'package:freezed_annotation/freezed_annotation.dart';

import '../../domain/repositories/session_repository.dart';

part 'active_workout_event.freezed.dart';

@freezed
sealed class ActiveWorkoutEvent with _$ActiveWorkoutEvent {
  /// Begin a fresh session for [planId]: load the plan, compile its script,
  /// and open the session record.
  const factory ActiveWorkoutEvent.started({required String planId}) =
      ActiveWorkoutStarted;

  /// Restore a killed session (flows §4 "Resume where you left off?").
  const factory ActiveWorkoutEvent.resumed() = ActiveWorkoutResumed;

  /// Go back to the first set. Sets already done stay in history.
  const factory ActiveWorkoutEvent.restarted() = ActiveWorkoutRestarted;

  /// Log one set (reps flow, and timed sets when their segment completes).
  /// Indices come from the current timer segment.
  const factory ActiveWorkoutEvent.setLogged({
    required int exerciseIndex,
    required int setIndex,
    int? reps,
    double? weight,
    int? durationSeconds,
  }) = ActiveWorkoutSetLogged;

  /// Close the session (completed when the timer finishes, abandoned on stop).
  const factory ActiveWorkoutEvent.finished(SessionOutcome outcome) =
      ActiveWorkoutFinished;
}
