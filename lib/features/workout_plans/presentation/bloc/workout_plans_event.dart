import 'package:freezed_annotation/freezed_annotation.dart';

import '../../domain/entities/plan.dart';
import 'plan_filter.dart';

part 'workout_plans_event.freezed.dart';

@freezed
sealed class WorkoutPlansEvent with _$WorkoutPlansEvent {
  /// Screen opened: subscribe to the repository's plan stream (an offline-
  /// first read off drift).
  const factory WorkoutPlansEvent.started() = WorkoutPlansStarted;

  /// User asked to refresh: check the Firestore catalog version and
  /// delta-pull. Cached plans keep showing throughout (TDD §4).
  const factory WorkoutPlansEvent.refreshRequested() =
      WorkoutPlansRefreshRequested;

  /// Facet changed (all / free / premium / custom). Applied client-side over
  /// the cached list.
  const factory WorkoutPlansEvent.filterChanged(PlanFilter filter) =
      WorkoutPlansFilterChanged;

  /// Internal: a fresh snapshot arrived from the drift stream — initial load,
  /// a refresh landing, or a background-sync write. The UI never dispatches
  /// this (mirrors TimerBloc's engine→bloc bridge).
  const factory WorkoutPlansEvent.streamUpdated(List<Plan> plans) =
      PlansStreamUpdated;

  /// Internal: the drift stream errored. Only clobbers state when no cached
  /// data exists yet (see bloc).
  const factory WorkoutPlansEvent.streamFailed(Object error) =
      PlansStreamFailed;
}
