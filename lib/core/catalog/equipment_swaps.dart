import 'exercise_trait.dart';
import 'exercise_traits.dart';

/// Fits a ready-made plan to what somebody owns. An exercise is exchanged,
/// never added, so the workout stays as long as it was. Pure.
abstract final class EquipmentSwaps {
  /// Exercises that do the same job, the one that builds most first.
  static const _families = [
    // Squatting
    [
      'ex-barbellsquat-0001',
      'ex-legpress-0001',
      'ex-kbgoblet-0001',
      'ex-goblet-0001',
      'ex-squat-0001',
    ],
    ['ex-dbsumo-0001', 'ex-sumosquat-0001'],
    ['ex-dblunge-0001', 'ex-lunge-0001'],
    // Back of the legs
    [
      'ex-deadlift-0001',
      'ex-kbdeadlift-0001',
      'ex-rdl-0001',
      'ex-superman-0001',
    ],
    ['ex-dbbridge-0001', 'ex-legcurl-0001', 'ex-bridge-0001'],
    ['ex-bandwalk-0001', 'ex-sideleg-0001', 'ex-clam-0001'],
    // Pushing
    [
      'ex-benchpress-0001',
      'ex-chestpress-0001',
      'ex-floorpress-0001',
      'ex-bandpress-0001',
      'ex-pushup-0001',
      'ex-kneepush-0001',
      'ex-inclinepush-0001',
      'ex-wallpush-0001',
    ],
    [
      'ex-barbellpress-0001',
      'ex-shoulderpress-0001',
      'ex-press-0001',
      'ex-pikepush-0001',
    ],
    ['ex-pushdown-0001', 'ex-tricepsext-0001', 'ex-dip-0001'],
    // Pulling
    [
      'ex-barbellrow-0001',
      'ex-cablerow-0001',
      'ex-row-0001',
      'ex-supportedrow-0001',
      'ex-bandrow-0001',
      'ex-squeeze-0001',
    ],
    ['ex-latpulldown-0001', 'ex-bandapart-0001', 'ex-snowangel-0001'],
  ];

  /// Weeks after a birth, and with Kegels, load comes later or not at all;
  /// stretching and posture need none.
  static const _asWritten = {
    'postnatal',
    'flexibility',
    'posture',
    // Done at work, where there is none.
    'desk_break',
  };

  /// The exercise to do in place of each of [exercises], in order.
  ///
  /// Never one that is harder on knees, back or heart than what the plan
  /// chose, nor more than one level above it, nor one [allowed] refuses.
  /// [allowed] is ExerciseSafety for the profile, which holds lists that
  /// traits cannot express, such as what is fine in pregnancy.
  static List<String> fit(
    List<String> exercises, {
    required Map<String, String> equipmentOf,
    required Set<String> owned,
    required String goal,
    Set<String> hidden = const {},
    int maxLevel = 3,
    Set<ExerciseTrait> avoid = const {},
    bool Function(String id)? allowed,
  }) {
    if (_asWritten.contains(goal)) return exercises;
    bool has(String id) =>
        equipmentOf[id] == 'bodyweight' || owned.contains(equipmentOf[id]);
    final taken = {...exercises};
    return [
      for (final id in exercises)
        () {
          final family = _families.where((f) => f.contains(id)).firstOrNull;
          final own = exerciseTraits[id];
          // Loaded exercises the user can do stay as the plan has them.
          final fine = has(id) && equipmentOf[id] != 'bodyweight';
          if (family == null || own == null || fine) return id;
          final missing = !has(id);
          for (final other in family) {
            if (other == id) {
              if (has(id)) return id;
              continue;
            }
            final t = exerciseTraits[other];
            if (t == null ||
                !equipmentOf.containsKey(other) ||
                !has(other) ||
                hidden.contains(other) ||
                taken.contains(other) ||
                t.level > own.level + (missing ? 0 : 1) ||
                t.level > maxLevel ||
                // Nobody should meet a barbell in a beginners' plan.
                equipmentOf[other] == 'barbell' && own.level < 2 ||
                t.traits.any((x) => !own.traits.contains(x)) &&
                    !(missing && t.traits.every((x) => x == ExerciseTrait.floor)) ||
                t.traits.any(avoid.contains) ||
                !(allowed?.call(other) ?? true)) {
              continue;
            }
            taken.add(other);
            return other;
          }
          return id;
        }(),
    ];
  }
}
