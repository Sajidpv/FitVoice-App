import 'package:equatable/equatable.dart';

import 'exercise_prescription.dart' show SchemeType;

/// An exercise as the *running session* sees it (TDD §4 set logging).
///
/// Distinct from [ExercisePrescription] (the compiler's input) because
/// logging a set needs the real `exerciseId` — a required FK on `set_logs`
/// that the prescription doesn't carry. The launch flow builds these from a
/// plan's `plan_items` (which have `exerciseId`/`planItemId`) alongside the
/// prescriptions it feeds the compiler; the timer's `segment.exerciseIndex`
/// indexes into this list.
class ActiveExercise extends Equatable {
  const ActiveExercise({
    required this.exerciseId,
    required this.name,
    required this.scheme,
    required this.sets,
    this.planItemId,
    this.targetReps,
    this.workSeconds,
    this.restSeconds = 0,
    this.supersetGroup,
    this.videoLocalPath,
    this.videoUrl,
    this.lastReps,
    this.lastWeight,
    this.insteadOf,
    this.restAfter,
  });

  final String exerciseId;
  final String? planItemId;
  final String name;
  final SchemeType scheme;
  final int sets;

  /// Prefills the log sheet's reps field for reps-based work.
  final int? targetReps;
  final int? workSeconds;
  final int restSeconds;
  final int? supersetGroup;

  /// Cached/remote demo clip for the media view; null → placeholder.
  final String? videoLocalPath;
  final String? videoUrl;

  /// The most recent logged set of this exercise, as a loading guide.
  final int? lastReps;
  final double? lastWeight;

  /// Time to change over to the next exercise.
  final int? restAfter;

  /// The plan's own exercise, if this one took its place because of the
  /// equipment there is.
  final String? insteadOf;

  ActiveExercise withLast({int? reps, double? weight}) => ActiveExercise(
        exerciseId: exerciseId,
        planItemId: planItemId,
        name: name,
        insteadOf: insteadOf,
        restAfter: restAfter,
        scheme: scheme,
        sets: sets,
        targetReps: targetReps,
        workSeconds: workSeconds,
        restSeconds: restSeconds,
        supersetGroup: supersetGroup,
        videoLocalPath: videoLocalPath,
        videoUrl: videoUrl,
        lastReps: reps ?? lastReps,
        lastWeight: weight ?? lastWeight,
      );

  bool get isReps => scheme == SchemeType.reps;

  @override
  List<Object?> get props => [
        exerciseId,
        planItemId,
        name,
        scheme,
        sets,
        targetReps,
        workSeconds,
        restSeconds,
        supersetGroup,
        videoLocalPath,
        videoUrl,
        lastReps,
        lastWeight,
      ];
}
