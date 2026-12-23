import 'dart:math' as math;

import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:injectable/injectable.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/tables.dart';
import '../../../../core/services/clock_service.dart';
import '../../domain/repositories/workout_stats_repository.dart';

@LazySingleton(as: WorkoutStatsRepository)
class WorkoutStatsRepositoryImpl implements WorkoutStatsRepository {
  WorkoutStatsRepositoryImpl(this._db, this._clock);

  final AppDatabase _db;
  final ClockService _clock;

  @override
  Future<SessionSummary> summarize(String sessionId) async {
    final session = await _db.sessionsDao.getById(sessionId);
    if (session == null) {
      throw const CacheFailure('This workout is no longer here.');
    }
    final logs = await _db.sessionsDao.watchSetLogsForSession(sessionId).first;
    final end = session.endedAt ?? _clock.now();
    var volume = 0.0;
    for (final l in logs) {
      final reps = l.reps;
      final weight = l.weight;
      if (reps != null && weight != null) volume += reps * weight;
    }
    return SessionSummary(
      duration: end.difference(session.startedAt),
      totalVolume: volume,
      totalSets: logs.length,
      completed: session.status == SessionStatus.completed,
    );
  }

  @override
  Future<List<PrAchievement>> personalRecords(String sessionId) async {
    final session = await _db.sessionsDao.getById(sessionId);
    if (session == null) return const [];

    final sessionLogs =
        await _db.sessionsDao.watchSetLogsForSession(sessionId).first;
    if (sessionLogs.isEmpty) return const [];

    // Ids of completed sessions that ended strictly before this one started.
    final sessions = await (_db.select(_db.workoutSessions)
          ..where((t) => t.deleted.equals(false)))
        .get();
    final priorIds = sessions
        .where((s) =>
            s.id != sessionId &&
            s.status == SessionStatus.completed &&
            s.endedAt != null &&
            s.endedAt!.isBefore(session.startedAt))
        .map((s) => s.id)
        .toSet();

    final byExercise = <String, List<SetLog>>{};
    for (final l in sessionLogs) {
      (byExercise[l.exerciseId] ??= []).add(l);
    }

    final records = <PrAchievement>[];
    for (final entry in byExercise.entries) {
      final exerciseId = entry.key;
      final current = _Bests.from(entry.value);

      final history = await (_db.select(_db.setLogs)
            ..where((t) =>
                t.exerciseId.equals(exerciseId) & t.deleted.equals(false)))
          .get();
      final prior = _Bests.from(
        history.where((l) => priorIds.contains(l.sessionId)).toList(),
      );

      final name = (await _db.exercisesDao.getById(exerciseId))?.name ?? 'Exercise';

      void check(PrKind kind, num? now, num? before) {
        if (now == null) return;
        if (before == null || now > before) {
          records.add(PrAchievement(
            exerciseId: exerciseId,
            exerciseName: name,
            kind: kind,
            value: now,
            previousBest: before,
          ));
        }
      }

      check(PrKind.maxWeight, current.maxWeight, prior.maxWeight);
      check(PrKind.maxReps, current.maxReps, prior.maxReps);
      check(PrKind.bestSetVolume, current.bestSetVolume, prior.bestSetVolume);
    }
    return records;
  }
}

/// Per-exercise bests over a set of logs; null when no set carried the metric.
class _Bests {
  const _Bests(this.maxWeight, this.maxReps, this.bestSetVolume);

  final double? maxWeight;
  final int? maxReps;
  final double? bestSetVolume;

  factory _Bests.from(List<SetLog> logs) {
    double? maxW;
    int? maxR;
    double? maxV;
    for (final l in logs) {
      final w = l.weight;
      final r = l.reps;
      if (w != null) maxW = maxW == null ? w : math.max(maxW, w);
      if (r != null) maxR = maxR == null ? r : math.max(maxR, r);
      if (w != null && r != null) {
        final v = w * r;
        maxV = maxV == null ? v : math.max(maxV, v);
      }
    }
    return _Bests(maxW, maxR, maxV);
  }
}
