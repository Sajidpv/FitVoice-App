import '../entities/active_exercise.dart';
import '../entities/exercise_prescription.dart' show SetSlot;

/// One persisted set, reduced to what resume needs.
class LoggedSetRef {
  const LoggedSetRef({
    required this.exerciseId,
    required this.setIndex,
    this.planItemId,
  });
  final String exerciseId;
  final int setIndex;
  final String? planItemId;
}

/// Where to pick a killed workout back up.
class ResumePosition {
  const ResumePosition({required this.exerciseIndex, required this.setIndex});
  final int exerciseIndex;
  final int setIndex;
}

/// A restorable in-progress session (TDD §4 / flows §4 "Resume where you left
/// off?").
class ResumableSession {
  const ResumableSession({
    required this.sessionId,
    required this.startedAt,
    required this.planId,
    required this.exercises,
    required this.position,
    required this.loggedSets,
    required this.volume,
    this.done = const {},
  });
  final String sessionId;
  final DateTime startedAt;
  final String planId;
  final List<ActiveExercise> exercises;
  final ResumePosition position;
  final int loggedSets;
  final double volume;

  /// Sets already logged, by position in [exercises].
  final Set<SetSlot> done;
}

/// Loads a plan into the id-bearing exercises a running session needs.
abstract class WorkoutSessionLoader {
  Future<List<ActiveExercise>> loadPlanExercises(String planId);
}

/// Finds a killed workout to resume (TDD §4), or null if there's none.
abstract class SessionResumer {
  Future<ResumableSession?> findResumable();

  /// Re-evaluates whenever the open session changes, for the Home banner.
  Stream<ResumableSession?> watchResumable();
}

/// First set not yet logged, scanning exercises in order. Returns null when
/// every prescribed set already has a log (nothing left to resume).
///
/// Keyed by `planItemId` (falling back to `exerciseId`) so a plan that uses
/// the same exercise in two slots still resumes the correct one.
ResumePosition? computeResumePosition({
  required List<ActiveExercise> exercises,
  required List<LoggedSetRef> loggedSets,
}) {
  final done = <String, int>{};
  for (final s in loggedSets) {
    final key = s.planItemId ?? s.exerciseId;
    done[key] = (done[key] ?? 0) + 1;
  }
  for (var i = 0; i < exercises.length; i++) {
    final e = exercises[i];
    final key = e.planItemId ?? e.exerciseId;
    final logged = done[key] ?? 0;
    if (logged < e.sets) {
      return ResumePosition(exerciseIndex: i, setIndex: logged);
    }
  }
  return null;
}
