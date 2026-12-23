import 'package:injectable/injectable.dart';

import '../../../core/error/failures.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/tables.dart';
import '../domain/history_repository.dart';

@LazySingleton(as: HistoryRepository)
class HistoryRepositoryImpl implements HistoryRepository {
  HistoryRepositoryImpl(this._db);

  final AppDatabase _db;

  @override
  Stream<List<WorkoutHistoryEntry>> watchHistory() =>
      _db.sessionsDao.watchHistory().asyncMap((rows) async {
        final sets = await _db.sessionsDao.setCounts();
        final names = {
          for (final p in await _db.select(_db.plans).get()) p.id: p.name,
        };
        return [
          for (final s in rows)
            if (s.status == SessionStatus.completed || (sets[s.id] ?? 0) > 0)
              WorkoutHistoryEntry(
                sessionId: s.id,
                startedAt: s.startedAt,
                endedAt: s.endedAt,
                totalVolume: s.totalVolume,
                name: names[s.planId] ?? 'Workout',
                sets: sets[s.id] ?? 0,
                completed: s.status == SessionStatus.completed,
              ),
        ];
      });

  @override
  Future<SessionDetail> loadDetail(String sessionId) async {
    final session = await _db.sessionsDao.getById(sessionId);
    if (session == null) {
      throw const CacheFailure('This workout is no longer here.');
    }
    final logs = await _db.sessionsDao.watchSetLogsForSession(sessionId).first;

    final order = <String>[];
    final grouped = <String, List<LoggedSet>>{};
    for (final l in logs) {
      if (!grouped.containsKey(l.exerciseId)) {
        grouped[l.exerciseId] = [];
        order.add(l.exerciseId);
      }
      grouped[l.exerciseId]!.add(
        LoggedSet(
          setIndex: l.setIndex,
          reps: l.reps,
          weight: l.weight,
          durationSeconds: l.durationSeconds,
        ),
      );
    }

    final exercises = <ExerciseLog>[];
    for (final exerciseId in order) {
      final name =
          (await _db.exercisesDao.getById(exerciseId))?.name ?? 'Exercise';
      exercises.add(ExerciseLog(name: name, sets: grouped[exerciseId]!));
    }

    return SessionDetail(
      sessionId: sessionId,
      startedAt: session.startedAt,
      endedAt: session.endedAt,
      totalVolume: session.totalVolume,
      exercises: exercises,
    );
  }
}
