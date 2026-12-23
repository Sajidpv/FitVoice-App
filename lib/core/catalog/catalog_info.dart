/// What to know about an exercise besides how to do it.
class ExerciseInfo {
  const ExerciseInfo({
    required this.why,
    required this.mistakes,
    required this.easier,
    required this.harder,
    this.care,
  });

  final String why;
  final List<String> mistakes;

  /// Another exercise or a change that makes it easier, or harder.
  final String easier;
  final String harder;

  /// Who should be careful, beyond what its traits already say.
  final String? care;
}

/// What to know about a plan before starting it.
class PlanInfo {
  const PlanInfo({
    required this.who,
    required this.week,
    required this.onward,
    this.care,
  });

  final String who;
  final String week;
  final String onward;
  final String? care;
}
