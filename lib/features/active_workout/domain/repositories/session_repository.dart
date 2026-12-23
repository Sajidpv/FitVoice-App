import '../../../../core/utils/result.dart';

/// How a session ended (TDD §4). Maps to drift `SessionStatus` in the impl —
/// the domain doesn't import the database enum.
enum SessionOutcome { completed, abandoned }

/// One set to persist to `set_logs` (TDD §3).
class LoggedSetDraft {
  const LoggedSetDraft({
    required this.exerciseId,
    required this.setIndex,
    this.planItemId,
    this.reps,
    this.weight,
    this.durationSeconds,
  });

  final String exerciseId;
  final String? planItemId;
  final int setIndex;
  final int? reps;
  final double? weight;
  final int? durationSeconds;
}

/// Persists an active workout session and its set logs (TDD §3/§4).
///
/// All writes land in drift first (offline-first); the row is also queued for
/// background sync. Completed sessions become immutable for conflict
/// resolution once finished.
abstract class SessionRepository {
  /// Opens an in-progress session; returns its client-generated id.
  Future<Result<String>> startSession({
    String? planId,
    required DateTime startedAt,
  });

  /// Appends one set log to the open session.
  Future<Result<void>> logSet({
    required String sessionId,
    required LoggedSetDraft draft,
    required DateTime completedAt,
  });

  /// Closes the session, snapshotting [totalVolume] (the one allowed derived
  /// stat) and marking it completed or incomplete.
  Future<Result<void>> finishSession({
    required String sessionId,
    required SessionOutcome outcome,
    required DateTime endedAt,
    double? totalVolume,
  });
}
