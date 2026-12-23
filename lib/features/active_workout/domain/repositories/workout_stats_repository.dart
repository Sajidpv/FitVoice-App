/// Derived workout stats for the Summary screen (flows §6). All values are
/// computed from set_logs/workout_sessions on demand (TDD §3: only
/// `total_volume` is ever stored; everything else is a query).
abstract class WorkoutStatsRepository {
  /// Duration, total volume, and set count for one (finished) session.
  Future<SessionSummary> summarize(String sessionId);

  /// New personal records this session set versus all prior *completed*
  /// sessions, per exercise. Empty when nothing was beaten.
  Future<List<PrAchievement>> personalRecords(String sessionId);
}

class SessionSummary {
  const SessionSummary({
    required this.duration,
    required this.totalVolume,
    required this.totalSets,
    this.completed = true,
  });

  final Duration duration;

  /// Σ(reps × weight) across logged sets that have both.
  final double totalVolume;
  final int totalSets;

  /// Done to the end, not stopped early.
  final bool completed;
}

enum PrKind { maxWeight, maxReps, bestSetVolume }

class PrAchievement {
  const PrAchievement({
    required this.exerciseId,
    required this.exerciseName,
    required this.kind,
    required this.value,
    this.previousBest,
  });

  final String exerciseId;
  final String exerciseName;
  final PrKind kind;

  /// The new record value set this session.
  final num value;

  /// The prior best, or null if this is the first record for the exercise.
  final num? previousBest;
}
