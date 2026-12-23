import 'package:drift/drift.dart' show Value;
import 'package:injectable/injectable.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/tables.dart';
import '../../../../core/error/error_mapper.dart';
import '../../../../core/services/clock_service.dart';
import '../../../../core/sync/sync_outbox.dart';
import '../../../../core/sync/sync_time.dart';
import '../../../../core/utils/result.dart';
import '../../domain/repositories/session_repository.dart';

/// drift-backed [SessionRepository]. Writes are local-first into the offline
/// source of truth (TDD §1) and, in the same transaction, appended to the
/// sync_queue (TDD §4) — so a write and its outbound entry commit atomically.
@LazySingleton(as: SessionRepository)
class SessionRepositoryImpl implements SessionRepository {
  SessionRepositoryImpl(this._db, this._clock, this._outbox);

  final AppDatabase _db;
  final ClockService _clock;
  final SyncOutbox _outbox;
  final _uuid = const Uuid();

  static const _sessionsTable = 'workout_sessions';
  static const _setLogsTable = 'set_logs';

  @override
  Future<Result<String>> startSession({
    String? planId,
    required DateTime startedAt,
  }) async {
    try {
      final id = _uuid.v4();
      final now = _clock.now();
      await _db.transaction(() async {
        await _db.sessionsDao.insertSession(
          WorkoutSessionsCompanion.insert(
            id: id,
            startedAt: startedAt,
            status: SessionStatus.inProgress,
            updatedAt: now,
            planId: Value.absentIfNull(planId),
          ),
        );
        await _outbox.enqueueUpsert(_sessionsTable, id, {
          'id': id,
          'planId': planId,
          'startedAt': syncIso(startedAt),
          'status': SessionStatus.inProgress.name,
          'updatedAt': syncIso(now),
          'deleted': false,
        });
      });
      return Ok(id);
    } catch (e) {
      return Err(ErrorMapper.fromObject(e));
    }
  }

  @override
  Future<Result<void>> logSet({
    required String sessionId,
    required LoggedSetDraft draft,
    required DateTime completedAt,
  }) async {
    try {
      final id = _uuid.v4();
      final now = _clock.now();
      await _db.transaction(() async {
        await _db.sessionsDao.insertSetLog(
          SetLogsCompanion.insert(
            id: id,
            sessionId: sessionId,
            exerciseId: draft.exerciseId,
            setIndex: draft.setIndex,
            completedAt: completedAt,
            updatedAt: now,
            planItemId: Value.absentIfNull(draft.planItemId),
            reps: Value.absentIfNull(draft.reps),
            weight: Value.absentIfNull(draft.weight),
            durationSeconds: Value.absentIfNull(draft.durationSeconds),
          ),
        );
        await _outbox.enqueueUpsert(_setLogsTable, id, {
          'id': id,
          'sessionId': sessionId,
          'planItemId': draft.planItemId,
          'exerciseId': draft.exerciseId,
          'setIndex': draft.setIndex,
          'reps': draft.reps,
          'weight': draft.weight,
          'durationSeconds': draft.durationSeconds,
          'completedAt': syncIso(completedAt),
          'updatedAt': syncIso(now),
          'deleted': false,
        });
      });
      return const Ok(null);
    } catch (e) {
      return Err(ErrorMapper.fromObject(e));
    }
  }

  @override
  Future<Result<void>> finishSession({
    required String sessionId,
    required SessionOutcome outcome,
    required DateTime endedAt,
    double? totalVolume,
  }) async {
    try {
      final now = _clock.now();
      final status = _statusFor(outcome);
      await _db.transaction(() async {
        await _db.sessionsDao.closeSession(
          id: sessionId,
          status: status,
          endedAt: endedAt,
          now: now,
          totalVolume: totalVolume,
        );
        await _outbox.enqueueUpsert(_sessionsTable, sessionId, {
          'id': sessionId,
          'status': status.name,
          'endedAt': syncIso(endedAt),
          'totalVolume': totalVolume,
          'updatedAt': syncIso(now),
          'deleted': false,
        });
      });
      return const Ok(null);
    } catch (e) {
      return Err(ErrorMapper.fromObject(e));
    }
  }

  SessionStatus _statusFor(SessionOutcome outcome) => switch (outcome) {
        SessionOutcome.completed => SessionStatus.completed,
        SessionOutcome.abandoned => SessionStatus.incomplete,
      };
}
