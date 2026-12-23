import 'dart:math';

class QuickExercise {
  const QuickExercise({
    required this.id,
    required this.equipment,
    required this.muscleGroups,
  });

  final String id;
  final String equipment;
  final Set<String> muscleGroups;
}

/// Builds a timed workout that fits the minutes available. Pure, so the
/// promises it makes (length, equipment, variety) are tested directly.
abstract final class QuickWorkoutPlanner {
  static const workSeconds = 40;
  static const restSeconds = 20;
  static const prepareSeconds = 10;
  static const bodyweight = 'bodyweight';

  /// Exercises in order with their set counts; empty if nothing qualifies.
  ///
  /// Uses as many different exercises as it can before repeating any, leaves
  /// [recent] ones until last, and avoids training the same muscles twice in
  /// a row where the pool allows.
  static List<({String id, int sets})> plan({
    required List<QuickExercise> pool,
    required int minutes,
    Set<String> equipment = const {},
    Set<String> hidden = const {},
    Set<String> recent = const {},
    Random? random,
  }) {
    final usable = [
      for (final e in pool)
        if (!hidden.contains(e.id) &&
            (e.equipment == bodyweight || equipment.contains(e.equipment)))
          e,
    ]..shuffle(random);
    if (usable.isEmpty) return const [];

    // The last set has no rest after it.
    final sets = max(
      1,
      (minutes * 60 - prepareSeconds + restSeconds) ~/
          (workSeconds + restSeconds),
    );
    final count = min(sets, usable.length);
    final waiting = [
      ...usable.where((e) => !recent.contains(e.id)),
      ...usable.where((e) => recent.contains(e.id)),
    ].take(count).toList();

    final picked = <QuickExercise>[];
    while (waiting.isNotEmpty) {
      final previous = picked.isEmpty ? const <String>{} : picked.last.muscleGroups;
      final fresh = [
        for (final e in waiting)
          if (e.muscleGroups.intersection(previous).isEmpty) e,
      ];
      // Start with the busiest muscles, or they pile up at the end.
      int rivals(QuickExercise e) => waiting
          .where((o) => o.muscleGroups.intersection(e.muscleGroups).isNotEmpty)
          .length;
      var next = fresh.isEmpty ? waiting.first : fresh.first;
      for (final e in fresh) {
        if (rivals(e) > rivals(next)) next = e;
      }
      waiting.remove(next);
      picked.add(next);
    }
    return [
      for (var i = 0; i < count; i++)
        (id: picked[i].id, sets: sets ~/ count + (i < sets % count ? 1 : 0)),
    ];
  }
}
