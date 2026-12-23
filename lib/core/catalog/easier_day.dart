import 'exercise_trait.dart';
import 'exercise_traits.dart';

/// Makes a workout lighter for a few days: during a period, after a bad
/// night, or when something is coming on. Pure.
abstract final class EasierDay {
  /// Steady and without jumping, for what is left out.
  static const _instead = [
    'ex-march-0001',
    'ex-steptouch-0001',
    'ex-stepjack-0001',
    'ex-kneedrive-0001',
  ];

  /// The exercises with nothing that jumps or races the heart. A stand-in
  /// is taken only if [allowed] says yes (ExerciseSafety, for the profile).
  static List<String> soften(
    List<String> exercises, {
    Set<String> hidden = const {},
    bool Function(String id)? allowed,
  }) {
    final taken = {...exercises};
    return [
      for (final id in exercises)
        if (!_hard(id))
          id
        else
          () {
            for (final other in _instead) {
              if (hidden.contains(other) ||
                  !(allowed?.call(other) ?? true) ||
                  !taken.add(other)) {
                continue;
              }
              return other;
            }
            return id;
          }(),
    ];
  }

  static bool _hard(String id) {
    final traits = exerciseTraits[id]?.traits ?? const <ExerciseTrait>{};
    return traits.contains(ExerciseTrait.impact) ||
        traits.contains(ExerciseTrait.intense);
  }

  /// One set fewer, but never none.
  static int sets(int planned) => planned > 1 ? planned - 1 : planned;

  /// Half as long again to rest.
  static int rest(int planned) => planned * 3 ~/ 2;
}
