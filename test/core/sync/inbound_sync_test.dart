import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fitvoice/core/database/app_database.dart';
import 'package:fitvoice/core/database/tables.dart';
import 'package:fitvoice/core/services/connectivity_service.dart';
import 'package:fitvoice/core/sync/sync_engine.dart';
import 'package:fitvoice/core/sync/sync_remote.dart';
import 'package:fitvoice/core/sync/sync_time.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeRemote implements SyncRemote {
  _FakeRemote(this.byTable);
  final Map<String, List<RemoteChange>> byTable;

  @override
  Future<void> push(SyncQueueData entry) async {}

  @override
  Future<List<RemoteChange>> changesSince(String table, DateTime? since) async {
    final all = byTable[table] ?? const [];
    final filtered =
        since == null ? all : all.where((c) => c.cursor.isAfter(since));
    return filtered.toList()
      ..sort((a, b) => a.cursor.compareTo(b.cursor));
  }

  @override
  Stream<void> watchRemoteChanges() => const Stream.empty();
}

class _OnlineConn implements ConnectivityService {
  @override
  Future<bool> get isOnline async => true;
  @override
  Stream<bool> get onStatusChange => const Stream.empty();
}

RemoteChange _session(
  String id,
  DateTime updatedAt, {
  required String status,
  String? startedAt,
  double? totalVolume,
  bool deleted = false,
}) =>
    RemoteChange(
      rowId: id,
      updatedAt: updatedAt,
      isDeleted: deleted,
      data: {
        'id': id,
        'status': status,
        'updatedAt': updatedAt.toIso8601String(),
        'deleted': deleted,
        if (startedAt != null) 'startedAt': startedAt,
        if (totalVolume != null) 'totalVolume': totalVolume,
      },
    );

void main() {
  late AppDatabase db;
  final t1 = DateTime(2024, 2, 1, 10);
  final t2 = DateTime(2024, 2, 1, 11);

  Future<void> insertLocalSession(
    String id,
    SessionStatus status,
    DateTime updatedAt, {
    double? totalVolume,
  }) =>
      db.sessionsDao.insertSession(
        WorkoutSessionsCompanion.insert(
          id: id,
          startedAt: DateTime(2024, 2, 1, 9),
          status: status,
          updatedAt: updatedAt,
          totalVolume: Value(totalVolume),
        ),
      );

  SyncEngine engineWith(Map<String, List<RemoteChange>> remote) =>
      SyncEngine(db, _FakeRemote(remote), _OnlineConn());

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() async => db.close());

  test('insertRemote materialises a new session and advances checkpoint',
      () async {
    final engine = engineWith({
      'workout_sessions': [
        _session('S', t1,
            status: 'inProgress', startedAt: '2024-02-01T09:00:00.000'),
      ],
    });

    final conflicts = await engine.pullUserData();

    final row = await db.sessionsDao.getById('S');
    expect(row, isNotNull);
    expect(row!.status, SessionStatus.inProgress);
    expect(conflicts, isEmpty);
    expect(
        await db.settingsDao.getValue('sync.pull.workout_sessions'), isNotNull);
  });

  test('applyRemote: a strictly-newer remote wins (LWW)', () async {
    await insertLocalSession('S', SessionStatus.inProgress, t1);
    final engine = engineWith({
      'workout_sessions': [
        _session('S', t2, status: 'completed', totalVolume: 1000),
      ],
    });

    await engine.pullUserData();

    final row = await db.sessionsDao.getById('S');
    expect(row!.status, SessionStatus.completed);
    expect(row.totalVolume, 1000);
  });

  test('an older remote is ignored', () async {
    await insertLocalSession('S', SessionStatus.inProgress, t2);
    final engine = engineWith({
      'workout_sessions': [
        _session('S', t1, status: 'completed', totalVolume: 1000),
      ],
    });

    await engine.pullUserData();

    final row = await db.sessionsDao.getById('S');
    expect(row!.status, SessionStatus.inProgress); // unchanged
    expect(row.totalVolume, isNull);
  });

  test('a completed session is immutable and reports a conflict', () async {
    await insertLocalSession('S', SessionStatus.completed, t1,
        totalVolume: 500);
    final engine = engineWith({
      'workout_sessions': [
        // A newer remote tries to overwrite the completed snapshot.
        _session('S', t2, status: 'completed', totalVolume: 9999),
      ],
    });

    final conflicts = await engine.pullUserData();

    final row = await db.sessionsDao.getById('S');
    expect(row!.totalVolume, 500); // local snapshot preserved
    expect(
      conflicts.any(
          (c) => c.tableName == 'workout_sessions' && c.rowId == 'S'),
      isTrue,
    );
  });

  test('an old edit that reaches the server late is still pulled', () async {
    final remote = <String, List<RemoteChange>>{
      'workout_sessions': [
        _session('new', t2,
            status: 'completed', startedAt: '2024-02-01T09:00:00.000Z'),
      ],
    };
    final engine = engineWith(remote);
    await engine.pullUserData();

    // Edited offline at t1, uploaded only after the pull above.
    final delayed = _session('late', t1,
        status: 'completed', startedAt: '2024-02-01T09:00:00.000Z');
    remote['workout_sessions']!.add(RemoteChange(
      rowId: delayed.rowId,
      data: delayed.data,
      updatedAt: delayed.updatedAt,
      isDeleted: false,
      syncedAt: t2.add(const Duration(hours: 1)),
    ));
    await engine.pullUserData();

    expect(await db.sessionsDao.getById('late'), isNotNull);
  });

  test('pulling back our own completed session is not a conflict', () async {
    final finishedAt = DateTime(2024, 2, 1, 10, 0, 0, 456);
    await insertLocalSession('S', SessionStatus.completed, finishedAt,
        totalVolume: 500);
    final engine = engineWith({
      'workout_sessions': [
        _session('S', DateTime.parse(syncIso(finishedAt)),
            status: 'completed', totalVolume: 500),
      ],
    });
    expect(await engine.pullUserData(), isEmpty);
  });
}
