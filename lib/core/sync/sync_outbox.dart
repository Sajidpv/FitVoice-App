import 'dart:convert';

import 'package:injectable/injectable.dart';

import '../database/app_database.dart';
import 'sync_time.dart';

/// Appends outbound entries to the sync_queue (TDD §4). User-data repositories
/// call this *inside the same drift transaction* as the row write, so the
/// write and its queue entry commit atomically — the SyncEngine then drains
/// the queue in `seq` order.
///
/// Payloads are the row's Firestore shape (camelCase, ISO-8601 dates), which
/// is what [SyncRemote] replays with `set(merge)`.
@lazySingleton
class SyncOutbox {
  SyncOutbox(this._db);

  final AppDatabase _db;

  Future<void> enqueueUpsert(
    String table,
    String rowId,
    Map<String, Object?> payload,
  ) =>
      _db.syncQueueDao.enqueue(
        SyncQueueCompanion.insert(
          targetTable: table,
          rowId: rowId,
          op: 'upsert',
          payloadJson: jsonEncode(payload),
        ),
      );

  /// Queues a tombstone. The document is kept, marked deleted, so other
  /// devices learn about the deletion on their next pull.
  Future<void> enqueueDelete(
    String table,
    String rowId, {
    required DateTime now,
  }) =>
      _db.syncQueueDao.enqueue(
        SyncQueueCompanion.insert(
          targetTable: table,
          rowId: rowId,
          op: 'delete',
          payloadJson: jsonEncode({
            'id': rowId,
            'deleted': true,
            'updatedAt': syncIso(now),
          }),
        ),
      );
}
