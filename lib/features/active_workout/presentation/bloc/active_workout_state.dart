import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/active_exercise.dart';
import '../../domain/entities/script_segment.dart';
import '../../domain/repositories/session_repository.dart';

part 'active_workout_state.freezed.dart';

@freezed
sealed class ActiveWorkoutState with _$ActiveWorkoutState {
  const factory ActiveWorkoutState.initial() = ActiveWorkoutInitial;

  /// Session open and logging. [script] is the (possibly remaining-only, on
  /// resume) compiled script the screen hands to the TimerBloc; null until
  /// compiled. [error] is a non-blocking set-log write failure.
  const factory ActiveWorkoutState.inProgress({
    required String sessionId,
    required List<ActiveExercise> exercises,
    SessionScript? script,

    /// Goes up each time [script] must be played from its beginning.
    @Default(0) int run,
    @Default(0) int loggedSets,
    @Default(0) double volume,
    Failure? error,
  }) = ActiveWorkoutInProgress;

  const factory ActiveWorkoutState.done(SessionOutcome outcome) =
      ActiveWorkoutDone;

  const factory ActiveWorkoutState.failure(Failure failure) =
      ActiveWorkoutFailure;
}
