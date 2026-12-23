import 'package:equatable/equatable.dart';

/// Mirrors plan_items.scheme_type (TDD §3): reps | time | amrap.
enum SchemeType { reps, time, amrap }

/// One set of one exercise, by position in the workout.
typedef SetSlot = ({int exercise, int set});

/// Compiler input. In Phase 2 the workout_plans data layer maps drift
/// `plan_items` rows into these; the engine side never sees drift types.
class ExercisePrescription extends Equatable {
  ExercisePrescription({
    required this.exerciseName,
    required this.scheme,
    required this.sets,
    this.reps,
    this.workSeconds,
    required this.restSeconds,
    this.supersetGroup,
    this.restAfter,
  }) {
    if (sets < 1) throw ArgumentError('sets must be >= 1');
    if ((scheme == SchemeType.time || scheme == SchemeType.amrap) &&
        (workSeconds == null || workSeconds! <= 0)) {
      throw ArgumentError('$scheme prescriptions require workSeconds > 0');
    }
  }

  final String exerciseName;
  final SchemeType scheme;
  final int sets;
  final int? reps;
  final int? workSeconds;
  final int restSeconds;

  /// After the last set, before another exercise. [restSeconds] if null.
  final int? restAfter;

  /// Neighbouring exercises sharing a group alternate set by set.
  final int? supersetGroup;

  @override
  List<Object?> get props =>
      [exerciseName, scheme, sets, reps, workSeconds, restSeconds, supersetGroup, restAfter];
}
