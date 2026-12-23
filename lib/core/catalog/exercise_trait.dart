/// What an exercise trains, and where it belongs in a workout.
enum MoveKind {
  warmUp,
  cardio,
  legs,
  hinge,
  push,
  pull,
  core,

  /// Only for people who ask for it: Kegels do not suit everybody.
  pelvic,
  balance,
  coolDown,
}

/// What can make an exercise a poor choice for some people.
enum ExerciseTrait {
  /// Jumping or a hard landing.
  impact,

  /// Pushes the heart rate high.
  intense,

  /// A long still hold, which raises blood pressure.
  hold,

  /// Deep or loaded knee bend.
  kneeLoad,

  /// Bending over or loading the spine.
  backLoad,

  /// Done on the floor.
  floor,
}

class ExerciseTraits {
  const ExerciseTraits(
    this.kind, {
    required this.level,
    this.traits = const {},
    this.muscles = const [],
  });

  final MoveKind kind;

  /// 1 beginner, 2 intermediate, 3 advanced.
  final int level;
  final Set<ExerciseTrait> traits;

  /// The one that works hardest first.
  final List<String> muscles;
}
