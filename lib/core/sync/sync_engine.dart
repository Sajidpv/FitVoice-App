import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:injectable/injectable.dart';

import '../database/app_database.dart';
import '../database/tables.dart';
import '../services/connectivity_service.dart';
import 'merge_resolver.dart';
import 'sync_remote.dart';

/// Outcome of one drain pass over the outbound queue.
class DrainReport {
  const DrainReport({required this.pushed, this.stoppedAtSeq});

  /// Number of queue entries successfully pushed and removed.
  final int pushed;

  /// The seq of the entry that failed, if the pass stopped early to preserve
  /// ordering; null if the queue drained cleanly (or was empty).
  final int? stoppedAtSeq;

  bool get drainedCleanly => stoppedAtSeq == null;
}

/// A sync conflict to surface (flows §10: a toast + Settings ▸ Sync detail,
/// never a blocking dialog). The only source is the immutable-completed-
/// session rule: a remote tried to change a session this device already
/// completed.
class MergeConflict {
  const MergeConflict({required this.tableName, required this.rowId});

  final String tableName;
  final String rowId;
}

/// Coordinates two-way user-data sync (TDD §4).
///
/// **Outbound** ([drainOnce]) drains the append-only sync_queue in `seq`
/// order, pushing each entry via [SyncRemote] (last-write-wins by updatedAt)
/// and removing it on success. A failure bumps the entry's attempts and stops
/// the pass so causal order (create-before-update) is preserved.
///
/// **Inbound** ([pullUserData]) pulls every `updated_at > checkpoint` row per
/// synced table, runs each through [MergeResolver] (last-write-wins, with the
/// immutable-completed-session override), writes the winners into drift, and
/// advances the per-table checkpoint. Conflicts are returned for the UI.
///
/// Triggered three ways: on reconnect ([start]), on any remote change
/// ([startRealtimeSync]), and by a WorkManager periodic task in the
/// background. All three call the same coalesced methods.
@lazySingleton
class SyncEngine {
  SyncEngine(this._db, this._remote, this._connectivity);

  final AppDatabase _db;
  final SyncRemote _remote;
  final ConnectivityService _connectivity;
  final MergeResolver _resolver = const MergeResolver();

  StreamSubscription<bool>? _connSub;
  StreamSubscription<void>? _remoteSub;
  bool _draining = false;
  bool _pulling = false;

  /// React to connectivity: drain + pull whenever the device comes online.
  /// Idempotent.
  void start() {
    _connSub ??= _connectivity.onStatusChange.listen((online) {
      if (online) {
        unawaited(drainOnce());
        unawaited(pullUserData());
      }
    });
  }

  /// Subscribe to remote changes and run a checkpointed pull on each. The
  /// listener is just a trigger; [pullUserData] does the merge. Idempotent.
  void startRealtimeSync() {
    _remoteSub ??= _remote.watchRemoteChanges().listen((_) {
      unawaited(pullUserData());
    });
  }

  /// Drains the outbound queue once. Overlapping calls are coalesced.
  Future<DrainReport> drainOnce() async {
    if (_draining) return const DrainReport(pushed: 0);
    if (!await _connectivity.isOnline) return const DrainReport(pushed: 0);

    _draining = true;
    var pushed = 0;
    try {
      final batch = await _db.syncQueueDao.nextBatch();
      for (final entry in batch) {
        try {
          await _remote.push(entry);
          await _db.syncQueueDao.remove(entry.seq);
          pushed++;
        } catch (e) {
          await _db.syncQueueDao.markFailure(entry.seq, e.toString());
          return DrainReport(pushed: pushed, stoppedAtSeq: entry.seq);
        }
      }
    } finally {
      _draining = false;
    }
    return DrainReport(pushed: pushed);
  }

  /// Single entry point for the merge decision, so the pull (and its tests)
  /// resolve every row through one place.
  MergeDecision resolveMerge({required RemoteMeta remote, LocalMeta? local}) =>
      _resolver.decide(remote: remote, local: local);

  /// Inbound merge. Pulls each synced table's changes since its checkpoint,
  /// applies the winners, advances the checkpoint, and returns any conflicts.
  /// Overlapping calls are coalesced.
  Future<List<MergeConflict>> pullUserData() async {
    if (_pulling) return const <MergeConflict>[];
    if (!await _connectivity.isOnline) return const <MergeConflict>[];

    _pulling = true;
    final conflicts = <MergeConflict>[];
    try {
      for (final table in SyncRemote.syncedTables) {
        final checkpointKey = _checkpointKey(table);
        final sinceStr = await _db.settingsDao.getValue(checkpointKey);
        final since = sinceStr == null ? null : DateTime.tryParse(sinceStr);

        final List<RemoteChange> changes;
        try {
          changes = await _remote.changesSince(table, since);
        } catch (_) {
          continue; // transient; retry this table next pass
        }

        DateTime? watermark = since;
        for (final change in changes) {
          final local = await _localMeta(table, change.rowId);
          final decision = _resolver.decide(
            remote: RemoteMeta(
                updatedAt: change.updatedAt, isDeleted: change.isDeleted),
            local: local,
          );

          var advanced = true;
          switch (decision) {
            case MergeDecision.insertRemote:
            case MergeDecision.applyRemote:
              try {
                // A deletion of a row this device never had needs no work.
                if (local != null || !change.isDeleted) {
                  await _applyRemote(table, change, exists: local != null);
                }
              } catch (_) {
                advanced = false; // don't skip past a row we couldn't write
              }
            case MergeDecision.keepLocal:
              break;
            case MergeDecision.keepLocalConflict:
              conflicts.add(
                  MergeConflict(tableName: table, rowId: change.rowId));
          }

          if (!advanced) break; // preserve order; retry from watermark
          watermark = change.cursor;
        }

        if (watermark != null && watermark != since) {
          await _db.settingsDao
              .setValue(checkpointKey, watermark.toIso8601String());
        }
      }
    } finally {
      _pulling = false;
    }
    return conflicts;
  }

  String _checkpointKey(String table) => 'sync.pull.$table';

  Future<LocalMeta?> _localMeta(String table, String rowId) async {
    switch (table) {
      case 'plans':
        final row = await _db.plansDao.getById(rowId);
        if (row == null) return null;
        return LocalMeta(updatedAt: row.updatedAt, isDeleted: row.deleted);
      case 'plan_items':
        final row = await (_db.select(_db.planItems)
              ..where((t) => t.id.equals(rowId)))
            .getSingleOrNull();
        if (row == null) return null;
        return LocalMeta(updatedAt: row.updatedAt, isDeleted: row.deleted);
      case 'workout_sessions':
        final row = await _db.sessionsDao.getById(rowId);
        if (row == null) return null;
        return LocalMeta(
          updatedAt: row.updatedAt,
          isDeleted: row.deleted,
          isImmutable: row.status == SessionStatus.completed,
        );
      case 'set_logs':
        final row = await (_db.select(_db.setLogs)
              ..where((t) => t.id.equals(rowId)))
            .getSingleOrNull();
        if (row == null) return null;
        return LocalMeta(updatedAt: row.updatedAt, isDeleted: row.deleted);
      default:
        return null;
    }
  }

  /// Writes a remote winner into drift. Only fields present in the payload are
  /// written, so a partial document keeps the rest of the local row. Existing
  /// rows are updated rather than upserted, because drift rejects an insert
  /// that is missing required columns even when it would hit a conflict.
  Future<void> _applyRemote(
    String table,
    RemoteChange change, {
    required bool exists,
  }) async {
    final d = change.data;
    final id = change.rowId;
    final updatedAt = Value(change.updatedAt);
    final deleted = Value(change.isDeleted);
    const synced = Value(SyncStatus.synced);

    switch (table) {
      case 'plans':
        final row = PlansCompanion(
          id: Value(id),
          name: _field(d, 'name', _string),
          description: _field(d, 'description', _string),
          level: _field(d, 'level', _string),
          goal: _field(d, 'goal', _string),
          daysPerWeek: _field(d, 'daysPerWeek', _int),
          isPremium: _field(d, 'isPremium', _bool),
          isCustom: _field(d, 'isCustom', _bool),
          ownerUid: _field(d, 'ownerUid', _stringOrNull),
          scheduleJson: _field(d, 'scheduleJson', _stringOrNull),
          updatedAt: updatedAt,
          syncStatus: synced,
          deleted: deleted,
        );
        exists
            ? await (_db.update(_db.plans)..where((t) => t.id.equals(id)))
                .write(row)
            : await _db.into(_db.plans).insert(row);
      case 'plan_items':
        final row = PlanItemsCompanion(
          id: Value(id),
          planId: _field(d, 'planId', _string),
          dayIndex: _field(d, 'dayIndex', _int),
          orderIndex: _field(d, 'orderIndex', _int),
          exerciseId: _field(d, 'exerciseId', _string),
          schemeType: _field(
              d, 'schemeType', (v) => SchemeType.values.byName(v as String)),
          sets: _field(d, 'sets', _intOrNull),
          reps: _field(d, 'reps', _intOrNull),
          workSeconds: _field(d, 'workSeconds', _intOrNull),
          restSeconds: _field(d, 'restSeconds', _intOrNull),
          supersetGroup: _field(d, 'supersetGroup', _intOrNull),
          notes: _field(d, 'notes', _stringOrNull),
          updatedAt: updatedAt,
          syncStatus: synced,
          deleted: deleted,
        );
        exists
            ? await (_db.update(_db.planItems)..where((t) => t.id.equals(id)))
                .write(row)
            : await _db.into(_db.planItems).insert(row);
      case 'workout_sessions':
        final row = WorkoutSessionsCompanion(
          id: Value(id),
          planId: _field(d, 'planId', _stringOrNull),
          startedAt: _field(d, 'startedAt', _date),
          endedAt: _field(d, 'endedAt', _dateOrNull),
          status: _field(
              d, 'status', (v) => SessionStatus.values.byName(v as String)),
          totalVolume: _field(d, 'totalVolume', _doubleOrNull),
          notes: _field(d, 'notes', _stringOrNull),
          updatedAt: updatedAt,
          syncStatus: synced,
          deleted: deleted,
        );
        exists
            ? await (_db.update(_db.workoutSessions)
                  ..where((t) => t.id.equals(id)))
                .write(row)
            : await _db.into(_db.workoutSessions).insert(row);
      case 'set_logs':
        final row = SetLogsCompanion(
          id: Value(id),
          sessionId: _field(d, 'sessionId', _string),
          planItemId: _field(d, 'planItemId', _stringOrNull),
          exerciseId: _field(d, 'exerciseId', _string),
          setIndex: _field(d, 'setIndex', _int),
          reps: _field(d, 'reps', _intOrNull),
          weight: _field(d, 'weight', _doubleOrNull),
          durationSeconds: _field(d, 'durationSeconds', _intOrNull),
          completedAt: _field(d, 'completedAt', _date),
          updatedAt: updatedAt,
          syncStatus: synced,
          deleted: deleted,
        );
        exists
            ? await (_db.update(_db.setLogs)..where((t) => t.id.equals(id)))
                .write(row)
            : await _db.into(_db.setLogs).insert(row);
    }
  }

  static Value<T> _field<T>(
    Map<String, dynamic> data,
    String key,
    T Function(Object? raw) read,
  ) =>
      data.containsKey(key) ? Value<T>(read(data[key])) : Value<T>.absent();

  static String _string(Object? v) => v! as String;
  static String? _stringOrNull(Object? v) => v as String?;
  static bool _bool(Object? v) => v == true;
  static int _int(Object? v) => (v! as num).toInt();
  static int? _intOrNull(Object? v) => (v as num?)?.toInt();
  static double? _doubleOrNull(Object? v) => (v as num?)?.toDouble();
  static DateTime _date(Object? v) => DateTime.parse(v! as String);
  static DateTime? _dateOrNull(Object? v) =>
      v == null ? null : DateTime.parse(v as String);

  @disposeMethod
  Future<void> stop() async {
    await _connSub?.cancel();
    await _remoteSub?.cancel();
    _connSub = null;
    _remoteSub = null;
  }
}
