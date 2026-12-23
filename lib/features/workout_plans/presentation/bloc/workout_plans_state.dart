import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/plan.dart';
import 'plan_filter.dart';

part 'workout_plans_state.freezed.dart';

@freezed
sealed class WorkoutPlansState with _$WorkoutPlansState {
  const factory WorkoutPlansState.initial() = WorkoutPlansInitial;

  /// First load, before any drift snapshot has arrived.
  const factory WorkoutPlansState.loading() = WorkoutPlansLoading;

  /// Cached plans are on screen.
  ///
  /// [isRefreshing] drives a non-blocking spinner/pull indicator.
  /// [refreshError] is the non-blocking "couldn't refresh" flag: it is set on
  /// a refresh failure WITHOUT dropping [plans] (TDD §4; flows §10 — a toast
  /// + Settings ▸ Sync, never a blocking dialog). A loaded state with data
  /// never degrades into [WorkoutPlansFailure].
  /// [filter] is the active facet, so the UI can highlight the selected chip.
  const factory WorkoutPlansState.loaded({
    required List<Plan> plans,
    @Default(false) bool isRefreshing,
    Failure? refreshError,
    @Default(PlanFilter.all) PlanFilter filter,
  }) = WorkoutPlansLoaded;

  /// Hard failure with NO cached data to fall back on (e.g. the drift read
  /// itself failed before any snapshot). Refresh failures never land here.
  const factory WorkoutPlansState.failure(Failure failure) =
      WorkoutPlansFailure;
}
