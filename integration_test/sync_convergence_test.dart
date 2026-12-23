// Two-client convergence test for two-way sync (TDD §4).
//
// HOW TO RUN — this needs a live environment and CANNOT run in a bare CI shell:
//   1. Firebase emulators (auth:9099, firestore:8080) — see firebase.json.
//   2. A device/emulator target, because the firebase plugins use platform
//      channels (`flutter test` alone has no platform side).
//   Use scripts/run_sync_emulator_test.sh, which wraps `firebase emulators:exec`.
//
// MODEL: two "devices" of the SAME user = two in-memory drift databases, each
// with its own SyncEngine, both talking to one shared anonymous uid in the
// emulator. Each makes an offline edit to the same in-progress session, then
// reconnects. The assertion is that both databases settle on the newest write
// regardless of the order the queues drain — which only holds because push is
// last-write-wins by updatedAt (an older push can't clobber a newer remote).
//
// NOTE: a *completed* session is intentionally NOT used here — it is immutable,
// so it would (correctly) refuse to converge and raise a conflict instead.
// That path is covered by test/core/sync/inbound_sync_test.dart.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fitvoice/core/database/app_database.dart';
import 'package:fitvoice/core/database/tables.dart';
import 'package:fitvoice/core/services/connectivity_service.dart';
import 'package:fitvoice/core/sync/sync_engine.dart';
import 'package:fitvoice/core/sync/sync_outbox.dart';
import 'package:fitvoice/core/sync/sync_remote.dart';
import 'package:fitvoice/core/sync/sync_time.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

class _AlwaysOnline implements ConnectivityService {
  @override
  Future<bool> get isOnline async => true;
  @override
  Stream<bool> get onStatusChange => const Stream.empty();
}

/// One simulated device: its own local store + sync engine, sharing the
/// process-wide Firebase instances (and therefore the signed-in uid).
class _Client {
  _Client()
      : db = AppDatabase(NativeDatabase.memory());

  final AppDatabase db;
  late final SyncEngine _engine = _engineFor(db);

  static SyncEngine _engineFor(AppDatabase db) =>
      SyncEngine(db, FirestoreSyncRemote(), _AlwaysOnline());

  /// Offline edit: write locally + enqueue, but do NOT drain.
  Future<void> editSessionOffline(
    String id, {
    required double totalVolume,
    required DateTime updatedAt,
  }) async {
    final startedAt = DateTime(2024, 2, 1, 9);
    await db.transaction(() async {
      await db.into(db.workoutSessions).insertOnConflictUpdate(
            WorkoutSessionsCompanion(
              id: Value(id),
              startedAt: Value(startedAt),
              status: const Value(SessionStatus.inProgress),
              totalVolume: Value(totalVolume),
              updatedAt: Value(updatedAt),
              syncStatus: const Value(SyncStatus.pending),
              deleted: const Value(false),
            ),
          );
      await SyncOutbox(db).enqueueUpsert('workout_sessions', id, {
        'id': id,
        'startedAt': syncIso(startedAt),
        'status': 'inProgress',
        'totalVolume': totalVolume,
        'updatedAt': syncIso(updatedAt),
        'deleted': false,
      });
    });
  }

  Future<void> reconnectAndDrain() => _engine.drainOnce();
  Future<void> pull() => _engine.pullUserData();

  Future<double?> sessionVolume(String id) async =>
      (await db.sessionsDao.getById(id))?.totalVolume;

  Future<void> dispose() => db.close();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late String uid;
  const sessionId = 'session-convergence';
  final t1 = DateTime(2024, 2, 1, 10);
  final t2 = DateTime(2024, 2, 1, 11); // strictly newer

  setUpAll(() async {
    await Firebase.initializeApp();
    FirebaseFirestore.instance.useFirestoreEmulator('localhost', 8080);
    await FirebaseAuth.instance.useAuthEmulator('localhost', 9099);
    final cred = await FirebaseAuth.instance.signInAnonymously();
    uid = cred.user!.uid;
  });

  Future<void> clearRemote() async {
    final col = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('workout_sessions');
    for (final doc in (await col.get()).docs) {
      await doc.reference.delete();
    }
  }

  setUp(clearRemote);

  // Both drain orders must reach the same state. The newer write (t2 = 200)
  // must win on both devices.
  for (final newerDrainsLast in [true, false]) {
    test(
      'two offline edits converge to the newest write '
      '(newer drains ${newerDrainsLast ? 'last' : 'first'})',
      () async {
        final deviceA = _Client(); // older edit
        final deviceB = _Client(); // newer edit
        addTearDown(deviceA.dispose);
        addTearDown(deviceB.dispose);

        // Offline on both: A writes 100@t1, B writes 200@t2.
        await deviceA.editSessionOffline(sessionId,
            totalVolume: 100, updatedAt: t1);
        await deviceB.editSessionOffline(sessionId,
            totalVolume: 200, updatedAt: t2);

        // Reconnect and drain — order varied to prove order-independence.
        if (newerDrainsLast) {
          await deviceA.reconnectAndDrain();
          await deviceB.reconnectAndDrain();
        } else {
          await deviceB.reconnectAndDrain();
          await deviceA.reconnectAndDrain();
        }

        // Each device pulls peer changes.
        await deviceA.pull();
        await deviceB.pull();

        // Converged: both hold the newest write.
        expect(await deviceA.sessionVolume(sessionId), 200);
        expect(await deviceB.sessionVolume(sessionId), 200);

        // And the remote doc agrees.
        final remote = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .collection('workout_sessions')
            .doc(sessionId)
            .get();
        expect(remote.data()?['totalVolume'], 200);
        expect(remote.data()?['updatedAt'], syncIso(t2));
      },
    );
  }
}
