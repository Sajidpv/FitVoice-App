import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'sessions_dao.g.dart';

@DriftAccessor(tables: [WorkoutSessions, SetLogs])
class SessionsDao extends DatabaseAccessor<AppDatabase>
    with _$SessionsDaoMixin {
  SessionsDao(super.db);

  Future<void> insertSession(WorkoutSessionsCompanion session) =>
      into(workoutSessions).insert(session);

  Future<WorkoutSession?> getById(String id) =>
      (select(workoutSessions)..where((t) => t.id.equals(id)))
          .getSingleOrNull();

  /// The latest rep-based set logged for an exercise, in any workout.
  Future<SetLog?> lastSetFor(String exerciseId) => (select(setLogs)
        ..where((t) =>
            t.exerciseId.equals(exerciseId) &
            t.reps.isNotNull() &
            t.deleted.equals(false))
        ..orderBy([(t) => OrderingTerm.desc(t.completedAt)])
        ..limit(1))
      .getSingleOrNull();

  /// Sessions left open, e.g. after the app was killed mid-workout.
  Stream<List<WorkoutSession>> watchOpenSessions() => (select(workoutSessions)
        ..where((t) =>
            t.status.equalsValue(SessionStatus.inProgress) &
            t.deleted.equals(false)))
      .watch();

  /// History feed: finished sessions (completed or stopped-early), newest
  /// first. Tombstones excluded.
  Stream<List<WorkoutSession>> watchHistory() => (select(workoutSessions)
        ..where((t) =>
            t.status.equalsValue(SessionStatus.completed) |
            t.status.equalsValue(SessionStatus.incomplete))
        ..where((t) => t.deleted.equals(false))
        ..orderBy([(t) => OrderingTerm.desc(t.startedAt)]))
      .watch();

  /// A crashed/killed app leaves an inProgress session behind — flows §4:
  /// "Resume where you left off?" on reopen.
  Future<WorkoutSession?> findRestorableSession() => (select(workoutSessions)
        ..where((t) =>
            t.status.equalsValue(SessionStatus.inProgress) &
            t.deleted.equals(false))
        ..orderBy([(t) => OrderingTerm.desc(t.startedAt)])
        ..limit(1))
      .getSingleOrNull();

  /// How many sets were done in each session.
  Future<Map<String, int>> setCounts() async {
    final count = setLogs.id.count();
    final rows = await (selectOnly(setLogs)
          ..addColumns([setLogs.sessionId, count])
          ..where(setLogs.deleted.equals(false))
          ..groupBy([setLogs.sessionId]))
        .get();
    return {
      for (final r in rows) r.read(setLogs.sessionId)!: r.read(count) ?? 0,
    };
  }

  /// Every set ever logged, oldest first.
  Future<List<SetLog>> allSetLogs() => (select(setLogs)
        ..where((t) => t.deleted.equals(false))
        ..orderBy([(t) => OrderingTerm.asc(t.completedAt)]))
      .get();

  Future<void> insertSetLog(SetLogsCompanion log) =>
      into(setLogs).insert(log);

  Stream<List<SetLog>> watchSetLogsForSession(String sessionId) =>
      (select(setLogs)
            ..where(
                (t) => t.sessionId.equals(sessionId) & t.deleted.equals(false))
            ..orderBy([(t) => OrderingTerm.asc(t.completedAt)]))
          .watch();

  /// Closes a session. `totalVolume` is the one allowed derived-stat
  /// snapshot (TDD §3) — after this the session is immutable for sync
  /// conflict purposes (TDD §4).
  Future<void> closeSession({
    required String id,
    required SessionStatus status,
    required DateTime endedAt,
    required DateTime now,
    double? totalVolume,
  }) =>
      (update(workoutSessions)..where((t) => t.id.equals(id))).write(
        WorkoutSessionsCompanion(
          status: Value(status),
          endedAt: Value(endedAt),
          totalVolume: Value.absentIfNull(totalVolume),
          updatedAt: Value(now),
          syncStatus: const Value(SyncStatus.pending),
        ),
      );
}
