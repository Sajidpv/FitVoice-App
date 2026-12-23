/// Read model for the history feature (flows §7). Sessions are immutable once
/// completed, so these are plain query results.
abstract class HistoryRepository {
  /// Every workout with something done in it, newest first. Ones that were
  /// ended early count too.
  Stream<List<WorkoutHistoryEntry>> watchHistory();

  /// One session's full set breakdown, grouped by exercise.
  Future<SessionDetail> loadDetail(String sessionId);
}

class WorkoutHistoryEntry {
  const WorkoutHistoryEntry({
    required this.sessionId,
    required this.startedAt,
    this.endedAt,
    this.totalVolume,
    this.name = 'Workout',
    this.sets = 0,
    this.completed = true,
  });

  final String sessionId;
  final DateTime startedAt;
  final DateTime? endedAt;
  final double? totalVolume;
  final String name;
  final int sets;

  /// False when it was ended before the last set.
  final bool completed;

  Duration? get duration => endedAt?.difference(startedAt);
}

class SessionDetail {
  const SessionDetail({
    required this.sessionId,
    required this.startedAt,
    this.endedAt,
    this.totalVolume,
    required this.exercises,
  });

  final String sessionId;
  final DateTime startedAt;
  final DateTime? endedAt;
  final double? totalVolume;
  final List<ExerciseLog> exercises;
}

class ExerciseLog {
  const ExerciseLog({required this.name, required this.sets});

  final String name;
  final List<LoggedSet> sets;
}

class LoggedSet {
  const LoggedSet({
    required this.setIndex,
    this.reps,
    this.weight,
    this.durationSeconds,
  });

  final int setIndex;
  final int? reps;
  final double? weight;
  final int? durationSeconds;
}
