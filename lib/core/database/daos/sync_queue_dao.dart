import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'sync_queue_dao.g.dart';

/// Append-only outbound queue (TDD §4). The SyncEngine (phase 3) drains it
/// in `seq` order; this DAO is just the storage surface.
@DriftAccessor(tables: [SyncQueue])
class SyncQueueDao extends DatabaseAccessor<AppDatabase>
    with _$SyncQueueDaoMixin {
  SyncQueueDao(super.db);

  Future<void> enqueue(SyncQueueCompanion entry) =>
      into(syncQueue).insert(entry);

  Future<List<SyncQueueData>> nextBatch({int limit = 50}) => (select(syncQueue)
        ..orderBy([(t) => OrderingTerm.asc(t.seq)])
        ..limit(limit))
      .get();

  /// One round-trip: bump attempts and record the error.
  Future<void> markFailure(int seq, String error) => customUpdate(
        'UPDATE sync_queue SET attempts = attempts + 1, last_error = ? '
        'WHERE seq = ?',
        variables: [Variable.withString(error), Variable.withInt(seq)],
        updates: {syncQueue},
      );

  Future<void> remove(int seq) =>
      (delete(syncQueue)..where((t) => t.seq.equals(seq))).go();

  Stream<int> watchPendingCount() {
    final c = syncQueue.seq.count();
    return (selectOnly(syncQueue)..addColumns([c]))
        .watchSingle()
        .map((row) => row.read(c) ?? 0);
  }
}
