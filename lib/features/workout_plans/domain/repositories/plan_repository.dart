import '../../../../core/utils/result.dart';
import '../entities/plan.dart';

/// Offline-first plan access (TDD §1/§4).
///
/// Reads are always served from drift as live streams — they never block on
/// the network. [refreshCatalog] is the only network-touching read, and it
/// only ever *feeds* drift; the UI keeps rendering from the streams while it
/// runs. Premium gating is decided inside the implementation via the
/// injected `EntitlementService`; there is deliberately no `isPremium`
/// parameter anywhere on this surface.
abstract class PlanRepository {
  /// All non-deleted plans (catalog + the user's custom plans), as a live
  /// stream off drift. Items are not hydrated here.
  Stream<List<Plan>> watchPlans();

  /// A single plan with its items hydrated, or null if it doesn't exist /
  /// is tombstoned. Live off drift.
  Stream<Plan?> watchPlanDetail(String id);

  /// Checks the Firestore `catalog/meta` version and delta-pulls any newer
  /// catalog plans/exercises into drift via the Firestore SDK. No-op when
  /// already up to date. The premium slice is pulled only when entitled.
  Future<Result<void>> refreshCatalog();

  /// Persists a user-created/edited custom plan: writes to drift and appends
  /// a sync_queue entry in one transaction (TDD §4). Returns immediately;
  /// the SyncEngine drains the queue in the background.
  Future<Result<void>> saveCustomPlan(Plan plan);

  /// Soft-deletes a custom plan (tombstone, TDD §3) and enqueues the delete
  /// for sync. Catalog plans are not user-owned and cannot be deleted here.
  Future<Result<void>> deleteCustomPlan(String id);
}
