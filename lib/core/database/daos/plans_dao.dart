import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'plans_dao.g.dart';

@DriftAccessor(tables: [Plans, PlanItems])
class PlansDao extends DatabaseAccessor<AppDatabase> with _$PlansDaoMixin {
  PlansDao(super.db);

  /// Built-in catalog plans (free + premium-badged), tombstones excluded.
  Stream<List<Plan>> watchCatalogPlans() => (select(plans)
        ..where((t) => t.isCustom.equals(false) & t.deleted.equals(false))
        ..orderBy([(t) => OrderingTerm.asc(t.name)]))
      .watch();

  /// User-built plans (premium feature, but the query is entitlement-
  /// agnostic — gating happens in the repository via EntitlementService).
  Stream<List<Plan>> watchMyPlans(String ownerUid) => (select(plans)
        ..where((t) =>
            t.isCustom.equals(true) &
            t.ownerUid.equals(ownerUid) &
            t.deleted.equals(false)))
      .watch();

  Future<Plan?> getById(String id) =>
      (select(plans)..where((t) => t.id.equals(id))).getSingleOrNull();

  Stream<List<PlanItem>> watchItemsForPlan(String planId) =>
      (select(planItems)
            ..where((t) => t.planId.equals(planId) & t.deleted.equals(false))
            ..orderBy([
              (t) => OrderingTerm.asc(t.dayIndex),
              (t) => OrderingTerm.asc(t.orderIndex),
            ]))
          .watch();

  Future<void> upsertPlans(List<PlansCompanion> rows) =>
      batch((b) => b.insertAllOnConflictUpdate(plans, rows));

  Future<void> upsertPlanItems(List<PlanItemsCompanion> rows) =>
      batch((b) => b.insertAllOnConflictUpdate(planItems, rows));

  /// All non-deleted plans (catalog + custom), name-ordered. Items are not
  /// hydrated — list cards don't need them (see [watchPlanDetail]).
  Stream<List<Plan>> watchPlans() => (select(plans)
        ..where((t) => t.deleted.equals(false))
        ..orderBy([(t) => OrderingTerm.asc(t.name)]))
      .watch();

  /// A single plan with its (non-deleted) items, day/order-sorted, as a live
  /// stream. Emits null when the plan is absent or tombstoned. One left-outer
  /// join so a plan with zero items still resolves to `(plan, [])`.
  Stream<(Plan, List<PlanItem>)?> watchPlanDetail(String id) {
    final query = select(plans).join([
      leftOuterJoin(
        planItems,
        planItems.planId.equalsExp(plans.id) & planItems.deleted.equals(false),
      ),
    ])
      ..where(plans.id.equals(id) & plans.deleted.equals(false))
      ..orderBy([
        OrderingTerm.asc(planItems.dayIndex),
        OrderingTerm.asc(planItems.orderIndex),
      ]);
    return query.watch().map((rows) {
      if (rows.isEmpty) return null;
      final plan = rows.first.readTable(plans);
      final items = rows
          .map((r) => r.readTableOrNull(planItems))
          .whereType<PlanItem>()
          .toList();
      return (plan, items);
    });
  }

  Future<int> countPlans() async {
    final c = plans.id.count();
    final row = await (selectOnly(plans)..addColumns([c])).getSingle();
    return row.read(c) ?? 0;
  }

  /// Soft delete (TDD §3 tombstones): plan + its items, one transaction.
  /// Sync-queue enqueueing is the repository's job, not the DAO's.
  Future<void> softDeletePlan(String planId, {required DateTime now}) =>
      transaction(() async {
        final tombstone = PlansCompanion(
          deleted: const Value(true),
          updatedAt: Value(now),
          syncStatus: Value(SyncStatus.pending),
        );
        await (update(plans)..where((t) => t.id.equals(planId)))
            .write(tombstone);
        await (update(planItems)..where((t) => t.planId.equals(planId))).write(
          PlanItemsCompanion(
            deleted: const Value(true),
            updatedAt: Value(now),
            syncStatus: Value(SyncStatus.pending),
          ),
        );
      });

  /// Ids of a plan's live (non-deleted) items — lets the repository compute
  /// which items a save removed.
  Future<List<String>> itemIdsForPlan(String planId) async {
    final rows = await (selectOnly(planItems)
          ..addColumns([planItems.id])
          ..where(
              planItems.planId.equals(planId) & planItems.deleted.equals(false)))
        .get();
    return rows.map((r) => r.read(planItems.id)!).toList();
  }

  /// Tombstones a plan's items whose id is NOT in [keepIds] (the builder's
  /// removed items). Enqueueing is the repository's job, not the DAO's.
  Future<void> softDeleteItemsNotIn(
    String planId,
    List<String> keepIds, {
    required DateTime now,
  }) async {
    await (update(planItems)
          ..where((t) {
            final base = t.planId.equals(planId) & t.deleted.equals(false);
            return keepIds.isEmpty ? base : base & t.id.isNotIn(keepIds);
          }))
        .write(
      PlanItemsCompanion(
        deleted: const Value(true),
        updatedAt: Value(now),
        syncStatus: Value(SyncStatus.pending),
      ),
    );
  }
}
