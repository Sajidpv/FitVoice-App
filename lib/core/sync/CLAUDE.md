# CLAUDE.md — core/sync

Two-way, offline-first sync (TDD §4). drift is the source of truth; Firestore is just a
transport. **These invariants are easy to break and hard to notice — preserve them.**

## Components
- `sync_outbox.dart` — `enqueueUpsert/enqueueDelete`; called **inside the repo's drift
  transaction** so the local write and the queue row commit atomically.
- `sync_engine.dart` — `drainOnce()` (push, in `seq` order, stop on first failure to keep
  causal order) and `pullUserData()` (checkpointed inbound merge). Triggered on reconnect
  (`start()`), on remote change (`startRealtimeSync()`), and by the WorkManager job.
- `sync_remote.dart` — Firestore boundary. **Push is last-write-wins by `updatedAt` inside
  a transaction** (read remote `updatedAt`; write only if the incoming is newer). Do NOT
  revert this to a plain `set(merge)` — that's last-writer-by-arrival and **diverges**.
- `merge_resolver.dart` — pure decision: LWW, except a **completed session is immutable**
  (a strictly-newer remote for a locally-completed session → keep local + report a conflict).
- `sync_scheduler.dart` — WorkManager periodic job; the dispatcher runs in a **fresh
  isolate** and must re-init binding + Firebase + DI itself.

## Invariants (do not violate)
1. **Payload timestamps go through `syncIso()`**: UTC, whole seconds. Local-time strings
   sort wrongly across time zones; milliseconds make our own rows look newer on return.
2. **Push is transactional last-write-wins** by `updatedAt`. Equal timestamps overwrite.
3. **Pull pages on `syncedAt`** (server receive time), never `updatedAt`. An offline edit can
   arrive after other devices have passed its edit time; paging on `updatedAt` loses it.
4. **Ties take the remote copy**, so devices settle on the server's version.
5. **Deletes are tombstones** (`deleted: true`), never `doc.delete()`.
6. **`syncedTables` lists parents before children** (foreign keys).
7. **Completed sessions never change**, in `MergeResolver` and in `firestore.rules`.

## Tests
- `test/core/sync/inbound_sync_test.dart` — pure-ish (in-memory drift + fake remote):
  insertRemote, LWW apply, older-remote ignored, immutable conflict. CI-safe.
- `integration_test/sync_convergence_test.dart` — needs the **emulators** + a device;
  run via `scripts/run_sync_emulator_test.sh`. Not runnable in plain CI.
