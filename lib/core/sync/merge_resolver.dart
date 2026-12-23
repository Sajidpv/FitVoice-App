/// Pure merge logic for two-way sync (TDD §4). No drift, no Firestore — just
/// the decision, so the rules are exhaustively unit-testable. The SyncEngine
/// feeds it row metadata and acts on the returned [MergeDecision].
library;

/// Minimal metadata the merge needs from an incoming remote row.
class RemoteMeta {
  const RemoteMeta({required this.updatedAt, this.isDeleted = false});

  final DateTime updatedAt;

  /// Remote tombstone — a delete is just another write (TDD §4).
  final bool isDeleted;
}

/// Minimal metadata the merge needs from the existing local row.
class LocalMeta {
  const LocalMeta({
    required this.updatedAt,
    this.isDeleted = false,
    this.isImmutable = false,
  });

  final DateTime updatedAt;
  final bool isDeleted;

  /// True when the local row must never be overwritten by sync — namely a
  /// completed workout session (TDD §4: "a completed session is immutable").
  /// The SyncEngine sets this per-table; the resolver stays table-agnostic.
  final bool isImmutable;
}

enum MergeDecision {
  /// No local row exists — insert the remote one (including a tombstone,
  /// which materialises as an already-deleted row).
  insertRemote,

  /// Overwrite the local row with the remote one (covers remote tombstones
  /// winning by recency).
  applyRemote,

  /// Keep the local row; remote is older, a tie, or local is immutable and
  /// remote did not diverge.
  keepLocal,

  /// Keep the local row but surface a conflict notice: the remote tried to
  /// change an immutable (completed) session. Local wins, user is told
  /// (flows §10: a toast + Settings ▸ Sync detail, never a blocking dialog).
  keepLocalConflict,
}

/// Last-write-wins by `updatedAt`, with the immutable-completed-session
/// override taking precedence over recency.
class MergeResolver {
  const MergeResolver();

  MergeDecision decide({required RemoteMeta remote, LocalMeta? local}) {
    if (local == null) return MergeDecision.insertRemote;

    if (local.isImmutable) {
      // A completed session is never overwritten. Only flag a conflict when
      // the remote actually diverges (strictly newer); an older/equal remote
      // is silently ignored to avoid noisy notices on benign re-syncs.
      return remote.updatedAt.isAfter(local.updatedAt)
          ? MergeDecision.keepLocalConflict
          : MergeDecision.keepLocal;
    }

    // Last-write-wins. A tie takes the remote: the server copy is the one
    // every device can agree on. An older remote keeps local.
    return remote.updatedAt.isBefore(local.updatedAt)
        ? MergeDecision.keepLocal
        : MergeDecision.applyRemote;
  }
}
