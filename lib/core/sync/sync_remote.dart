import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:injectable/injectable.dart';

import '../database/app_database.dart';

/// One remote row pulled down during inbound sync.
class RemoteChange {
  const RemoteChange({
    required this.rowId,
    required this.data,
    required this.updatedAt,
    required this.isDeleted,
    this.syncedAt,
  });

  final String rowId;
  final Map<String, dynamic> data;
  final DateTime updatedAt;
  final bool isDeleted;

  /// Server receive time. Pulls page on this, not on [updatedAt]: an edit made
  /// offline can arrive long after devices have moved past its edit time.
  final DateTime? syncedAt;

  DateTime get cursor => (syncedAt ?? updatedAt).toUtc();
}

/// The remote side of two-way user-data sync (TDD §4): pushes drained
/// sync_queue entries up to `users/{uid}/...` and pulls peer changes back
/// down. Behind an interface so the SyncEngine is unit-testable with a fake
/// and never touches Firebase outside integration tests.
abstract class SyncRemote {
  /// User-data tables that sync two-way. (Catalog tables sync one-way down
  /// through a separate path.)
  /// Parents come before children so foreign keys resolve on apply.
  static const List<String> syncedTables = [
    'plans',
    'plan_items',
    'workout_sessions',
    'set_logs',
  ];

  /// Pushes one queued operation. Throws on failure so the engine can bump
  /// attempts / record the error and retry later.
  Future<void> push(SyncQueueData entry);

  /// All rows of [table] with a [RemoteChange.cursor] strictly after [since] (null = from
  /// the beginning), ordered oldest-first so the caller can advance a
  /// checkpoint and stop cleanly on the first apply failure.
  Future<List<RemoteChange>> changesSince(String table, DateTime? since);

  /// Emits whenever any synced collection changes remotely, so the engine can
  /// run a checkpointed pull. The tick carries no data — [changesSince] does
  /// the work.
  Stream<void> watchRemoteChanges();
}

/// Firestore-backed implementation.
///
/// Firebase is touched lazily (never in the constructor) so resolving this
/// from DI doesn't require `Firebase.initializeApp()` to have run yet.
@LazySingleton(as: SyncRemote)
class FirestoreSyncRemote implements SyncRemote {
  FirestoreSyncRemote();

  CollectionReference<Map<String, dynamic>> _collection(String table) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      // Anonymous auth is created at startup (flows §1); a null uid means auth
      // isn't ready — surface it so the entry is retried, not dropped.
      throw StateError('Cannot sync: no authenticated user.');
    }
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection(table);
  }

  @override
  Future<void> push(SyncQueueData entry) async {
    final doc = _collection(entry.targetTable).doc(entry.rowId);

    // Upsert as last-write-wins by `updatedAt`, inside a transaction, so an
    // out-of-order push of an older local row can never clobber a newer remote
    // one (which would break convergence). The pull side enforces the same
    // rule locally; together they guarantee both ends settle on the newest
    // write regardless of delivery order.
    final payload = jsonDecode(entry.payloadJson) as Map<String, dynamic>;
    final incoming = payload['updatedAt'] as String?;
    await FirebaseFirestore.instance.runTransaction((tx) async {
      final snap = await tx.get(doc);
      if (snap.exists) {
        final remote = snap.data()?['updatedAt'] as String?;
        if (remote != null && incoming != null && remote.compareTo(incoming) > 0) {
          return; // remote is newer — keep it.
        }
      }
      tx.set(
        doc,
        {...payload, 'syncedAt': FieldValue.serverTimestamp()},
        SetOptions(merge: true),
      );
    });
  }

  @override
  Future<List<RemoteChange>> changesSince(String table, DateTime? since) async {
    Query<Map<String, dynamic>> query = _collection(table);
    if (since != null) {
      query = query.where('syncedAt',
          isGreaterThan: Timestamp.fromDate(since));
    }
    query = query.orderBy('syncedAt');

    final snapshot = await query.get();
    return [
      for (final doc in snapshot.docs)
        if (doc.data()['updatedAt'] is String)
          RemoteChange(
            rowId: doc.id,
            data: doc.data(),
            updatedAt: DateTime.parse(doc.data()['updatedAt'] as String),
            isDeleted: doc.data()['deleted'] == true,
            syncedAt: (doc.data()['syncedAt'] as Timestamp?)?.toDate(),
          ),
    ];
  }

  @override
  Stream<void> watchRemoteChanges() {
    final String uid;
    try {
      uid = FirebaseAuth.instance.currentUser!.uid;
    } catch (_) {
      return const Stream.empty();
    }
    final base = FirebaseFirestore.instance.collection('users').doc(uid);

    final controller = StreamController<void>.broadcast();
    final subs = <StreamSubscription>[];
    controller.onListen = () {
      for (final table in SyncRemote.syncedTables) {
        subs.add(base.collection(table).snapshots().listen(
              (_) => controller.add(null),
              onError: controller.addError,
            ));
      }
    };
    controller.onCancel = () async {
      for (final s in subs) {
        await s.cancel();
      }
      subs.clear();
    };
    return controller.stream;
  }
}
