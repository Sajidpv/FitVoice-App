import 'package:fitvoice/features/active_workout/domain/entities/exercise_prescription.dart';
import 'package:fitvoice/features/active_workout/domain/entities/script_segment.dart';
import 'package:injectable/injectable.dart';

/// Compiles prescriptions into a [SessionScript] (TDD §5) and builds the
/// single-segment script for the standalone quick timer (flows §5).
@lazySingleton
class SessionScriptCompiler {
  /// Rules:
  /// - one PREPARE segment opens the session ("First up: X", flows §4)
  /// - reps-based work => open-ended segment (advances on "Done — log set")
  /// - time/amrap work => timed segment
  /// - rest after every set EXCEPT after the final set of the session
  /// - neighbouring exercises in the same superset group alternate set by set,
  ///   resting only at the end of each round
  ///
  /// [done] lists sets to leave out when resuming. The remaining segments keep
  /// their original indices, so logging still lands on the right exercise.
  SessionScript compile(
    List<ExercisePrescription> items, {
    int prepareSeconds = 10,
    Set<SetSlot> done = const {},
  }) {
    if (items.isEmpty) {
      throw ArgumentError('Cannot compile an empty workout');
    }
    final order = [
      for (final step in _order(items))
        if (!done.contains(step.slot)) step,
    ];
    if (order.isEmpty) {
      throw ArgumentError('Every set is already done');
    }

    final segments = <ScriptSegment>[
      ScriptSegment(
        type: SegmentType.prepare,
        label: 'First up: ${items[order.first.slot.exercise].exerciseName}',
        duration: Duration(seconds: prepareSeconds),
      ),
    ];
    for (var n = 0; n < order.length; n++) {
      final (:slot, :rest) = order[n];
      final item = items[slot.exercise];
      segments.add(
        ScriptSegment(
          type: SegmentType.work,
          label: '${item.exerciseName} — set ${slot.set + 1} of ${item.sets}',
          duration: item.scheme == SchemeType.reps
              ? null
              : Duration(seconds: item.workSeconds!),
          exerciseIndex: slot.exercise,
          setIndex: slot.set,
          totalSets: item.sets,
        ),
      );
      if (n < order.length - 1 && rest > 0) {
        segments.add(
          ScriptSegment(
            type: SegmentType.rest,
            label: 'Rest',
            duration: Duration(seconds: rest),
            exerciseIndex: slot.exercise,
            setIndex: slot.set,
          ),
        );
      }
    }
    return SessionScript(segments);
  }

  /// Every set in the order it is performed, with the rest that follows it.
  List<({SetSlot slot, int rest})> _order(List<ExercisePrescription> items) {
    final out = <({SetSlot slot, int rest})>[];
    var i = 0;
    while (i < items.length) {
      final group = items[i].supersetGroup;
      var end = i + 1;
      while (group != null &&
          end < items.length &&
          items[end].supersetGroup == group) {
        end++;
      }
      final rounds = [for (var k = i; k < end; k++) items[k].sets]
          .reduce((a, b) => a > b ? a : b);
      for (var round = 0; round < rounds; round++) {
        final inRound = [
          for (var k = i; k < end; k++)
            if (round < items[k].sets) k,
        ];
        for (final k in inRound) {
          out.add((
            slot: (exercise: k, set: round),
            rest: k != inRound.last
                ? 0
                : round == rounds - 1
                    ? items[k].restAfter ?? items[k].restSeconds
                    : items[k].restSeconds,
          ));
        }
      }
      i = end;
    }
    return out;
  }

  /// Quick voice timer: "set timer five minutes" → standalone script
  /// (TDD §5, flows §5). Same engine, single timed segment.
  SessionScript singleTimer(Duration duration, {String label = 'Timer'}) {
    if (duration <= Duration.zero) {
      throw ArgumentError('Timer duration must be positive');
    }
    return SessionScript([
      ScriptSegment(type: SegmentType.work, label: label, duration: duration),
    ]);
  }
}
