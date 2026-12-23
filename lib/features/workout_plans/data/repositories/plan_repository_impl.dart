import 'package:drift/drift.dart' show Value;
import 'package:injectable/injectable.dart';

import '../../../../core/database/app_database.dart' as db;
import '../../../../core/database/tables.dart';
import '../../../../core/error/error_mapper.dart';
import '../../../../core/services/clock_service.dart';
import '../../../../core/services/entitlement_service.dart';
import '../../../../core/sync/sync_outbox.dart';
import '../../../../core/sync/sync_time.dart';
import '../../../../core/utils/result.dart';
import '../../domain/entities/plan.dart';
import '../../domain/entities/plan_item.dart';
import '../../domain/repositories/plan_repository.dart';
import '../datasources/plan_remote_data_source.dart';

/// Offline-first [PlanRepository] (TDD §1/§4). Reads stream from drift; writes
/// hit drift + the sync queue in one transaction; the only network read is the
/// one-way-down catalog refresh, whose premium slice is gated solely by the
/// injected [EntitlementService].
@LazySingleton(as: PlanRepository)
class PlanRepositoryImpl implements PlanRepository {
  PlanRepositoryImpl(
    this._db,
    this._remote,
    this._entitlement,
    this._clock,
    this._outbox,
  );

  final db.AppDatabase _db;
  final PlanRemoteDataSource _remote;
  final EntitlementService _entitlement;
  final ClockService _clock;
  final SyncOutbox _outbox;

  static const _checkpointKey = 'catalog.checkpoint';

  @override
  Stream<List<Plan>> watchPlans() => _db.plansDao
      .watchPlans()
      .map((rows) => [for (final r in rows) _toDomainPlan(r)]);

  @override
  Stream<Plan?> watchPlanDetail(String id) =>
      _db.plansDao.watchPlanDetail(id).map((tuple) => tuple == null
          ? null
          : _toDomainPlan(tuple.$1)
              .copyWith(items: [for (final r in tuple.$2) _toDomainItem(r)]));

  @override
  Future<Result<void>> refreshCatalog() async {
    try {
      final since =
          DateTime.tryParse(await _db.settingsDao.getValue(_checkpointKey) ?? '') ??
              DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      final delta = await _remote.fetchCatalogSince(
        since,
        includePremium: await _entitlement.isPremium,
      );
      if (!delta.isEmpty) {
        await _db.transaction(() async {
          if (delta.exercises.isNotEmpty) {
            await _db.exercisesDao.upsertAll(delta.exercises);
          }
          if (delta.plans.isNotEmpty) {
            await _db.plansDao.upsertPlans(delta.plans);
          }
          if (delta.planItems.isNotEmpty) {
            await _db.plansDao.upsertPlanItems(delta.planItems);
          }
        });
      }
      if (delta.maxUpdatedAt != null) {
        await _db.settingsDao
            .setValue(_checkpointKey, delta.maxUpdatedAt!.toUtc().toIso8601String());
      }
      return const Ok(null);
    } catch (e) {
      return Err(ErrorMapper.fromObject(e));
    }
  }

  @override
  Future<Result<void>> saveCustomPlan(Plan plan) async {
    try {
      final now = _clock.now();
      await _db.transaction(() async {
        final existing = await _db.plansDao.itemIdsForPlan(plan.id);
        final desiredIds = [for (final it in plan.items) it.id];
        final removed = [
          for (final id in existing)
            if (!desiredIds.contains(id)) id
        ];

        await _db.plansDao.upsertPlans([_planCompanion(plan, now)]);
        if (plan.items.isNotEmpty) {
          await _db.plansDao
              .upsertPlanItems([for (final it in plan.items) _itemCompanion(it, now)]);
        }
        await _db.plansDao.softDeleteItemsNotIn(plan.id, desiredIds, now: now);

        await _outbox.enqueueUpsert('plans', plan.id, _planPayload(plan, now));
        for (final it in plan.items) {
          await _outbox.enqueueUpsert('plan_items', it.id, _itemPayload(it, now));
        }
        for (final id in removed) {
          await _outbox.enqueueDelete('plan_items', id, now: now);
        }
      });
      return const Ok(null);
    } catch (e) {
      return Err(ErrorMapper.fromObject(e));
    }
  }

  @override
  Future<Result<void>> deleteCustomPlan(String id) async {
    try {
      final now = _clock.now();
      await _db.transaction(() async {
        final itemIds = await _db.plansDao.itemIdsForPlan(id);
        await _db.plansDao.softDeletePlan(id, now: now);
        await _outbox.enqueueDelete('plans', id, now: now);
        for (final itemId in itemIds) {
          await _outbox.enqueueDelete('plan_items', itemId, now: now);
        }
      });
      return const Ok(null);
    } catch (e) {
      return Err(ErrorMapper.fromObject(e));
    }
  }

  // ---- mapping (drift row <-> domain) ----

  Plan _toDomainPlan(db.Plan r) => Plan(
        id: r.id,
        name: r.name,
        description: r.description,
        level: r.level,
        goal: r.goal,
        daysPerWeek: r.daysPerWeek,
        isPremium: r.isPremium,
        isCustom: r.isCustom,
        ownerUid: r.ownerUid,
        scheduleJson: r.scheduleJson,
      );

  PlanItem _toDomainItem(db.PlanItem r) => PlanItem(
        id: r.id,
        planId: r.planId,
        exerciseId: r.exerciseId,
        dayIndex: r.dayIndex,
        orderIndex: r.orderIndex,
        scheme: SetSchemeType.values.byName(r.schemeType.name),
        sets: r.sets,
        reps: r.reps,
        workSeconds: r.workSeconds,
        restSeconds: r.restSeconds,
        supersetGroup: r.supersetGroup,
        notes: r.notes,
      );

  SchemeType _driftScheme(SetSchemeType s) => SchemeType.values.byName(s.name);

  db.PlansCompanion _planCompanion(Plan p, DateTime now) => db.PlansCompanion(
        id: Value(p.id),
        name: Value(p.name),
        description: Value(p.description),
        level: Value(p.level),
        goal: Value(p.goal),
        daysPerWeek: Value(p.daysPerWeek),
        isPremium: const Value(false),
        isCustom: const Value(true),
        ownerUid: Value(p.ownerUid),
        scheduleJson: Value(p.scheduleJson),
        updatedAt: Value(now),
        syncStatus: Value(SyncStatus.pending),
        deleted: const Value(false),
      );

  db.PlanItemsCompanion _itemCompanion(PlanItem it, DateTime now) =>
      db.PlanItemsCompanion(
        id: Value(it.id),
        planId: Value(it.planId),
        dayIndex: Value(it.dayIndex),
        orderIndex: Value(it.orderIndex),
        exerciseId: Value(it.exerciseId),
        schemeType: Value(_driftScheme(it.scheme)),
        sets: Value(it.sets),
        reps: Value(it.reps),
        workSeconds: Value(it.workSeconds),
        restSeconds: Value(it.restSeconds),
        supersetGroup: Value(it.supersetGroup),
        notes: Value(it.notes),
        updatedAt: Value(now),
        syncStatus: Value(SyncStatus.pending),
        deleted: const Value(false),
      );

  Map<String, Object?> _planPayload(Plan p, DateTime now) => {
        'id': p.id,
        'name': p.name,
        'description': p.description,
        'level': p.level,
        'goal': p.goal,
        'daysPerWeek': p.daysPerWeek,
        'isPremium': false,
        'isCustom': true,
        'ownerUid': p.ownerUid,
        'scheduleJson': p.scheduleJson,
        'updatedAt': syncIso(now),
        'deleted': false,
      };

  Map<String, Object?> _itemPayload(PlanItem it, DateTime now) => {
        'id': it.id,
        'planId': it.planId,
        'dayIndex': it.dayIndex,
        'orderIndex': it.orderIndex,
        'exerciseId': it.exerciseId,
        'schemeType': it.scheme.name,
        'sets': it.sets,
        'reps': it.reps,
        'workSeconds': it.workSeconds,
        'restSeconds': it.restSeconds,
        'supersetGroup': it.supersetGroup,
        'notes': it.notes,
        'updatedAt': syncIso(now),
        'deleted': false,
      };
}
