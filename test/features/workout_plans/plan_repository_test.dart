import 'package:drift/native.dart';
import 'package:fitvoice/core/database/app_database.dart' hide Plan, PlanItem;
import 'package:fitvoice/core/services/clock_service.dart';
import 'package:fitvoice/core/services/entitlement_service.dart';
import 'package:fitvoice/core/sync/sync_outbox.dart';
import 'package:fitvoice/features/workout_plans/data/datasources/plan_remote_data_source.dart';
import 'package:fitvoice/features/workout_plans/data/repositories/plan_repository_impl.dart';
import 'package:fitvoice/features/workout_plans/domain/entities/plan.dart';
import 'package:fitvoice/features/workout_plans/domain/entities/plan_item.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeRemote implements PlanRemoteDataSource {
  @override
  Future<int?> fetchCatalogVersion() async => null;
  @override
  Future<CatalogDelta> fetchCatalogSince(DateTime checkpoint,
          {required bool includePremium}) async =>
      const CatalogDelta();
}

class _PremiumEntitlement implements EntitlementService {
  @override
  Future<bool> get isPremium async => true;
  @override
  Stream<bool> get changes => const Stream.empty();
  @override
  Future<void> configure() async {}
  @override
  Future<void> restore() async {}
  @override
  Future<void> dispose() async {}
}

class _FixedClock extends ClockService {
  _FixedClock(this.t);
  final DateTime t;
  @override
  DateTime now() => t;
}

PlanItem _item(String id, int order,
        {SetSchemeType scheme = SetSchemeType.reps}) =>
    PlanItem(
      id: id,
      planId: 'plan1',
      exerciseId: 'e1',
      dayIndex: 0,
      orderIndex: order,
      scheme: scheme,
      sets: 3,
      reps: scheme == SetSchemeType.reps ? 10 : null,
      workSeconds: scheme == SetSchemeType.reps ? null : 40,
      restSeconds: 60,
    );

Plan _plan(List<PlanItem> items) => Plan(
      id: 'plan1',
      name: 'My Plan',
      description: '',
      level: 'beginner',
      goal: 'general',
      daysPerWeek: 3,
      isPremium: false,
      isCustom: true,
      ownerUid: 'u1',
      items: items,
    );

void main() {
  late AppDatabase db;
  late PlanRepositoryImpl repo;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = PlanRepositoryImpl(
      db,
      _FakeRemote(),
      _PremiumEntitlement(),
      _FixedClock(DateTime(2024, 5, 1, 9)),
      SyncOutbox(db),
    );
    // Satisfy the plan_items -> exercises FK.
    await db.exercisesDao.upsertAll([
      ExercisesCompanion.insert(
        id: 'e1',
        name: 'Back Squat',
        muscleGroupsJson: '[]',
        equipment: '',
        difficulty: '',
        instructions: '',
        updatedAt: DateTime(2024, 5, 1, 9),
      ),
    ]);
  });

  tearDown(() async => db.close());

  test('saves a custom plan and reads it back with items + queue entries',
      () async {
    final result = await repo.saveCustomPlan(_plan([_item('i1', 0)]));
    expect(result.isOk, isTrue);

    final loaded = await repo.watchPlanDetail('plan1').first;
    expect(loaded, isNotNull);
    expect(loaded!.name, 'My Plan');
    expect(loaded.items.length, 1);
    expect(loaded.items.first.id, 'i1');
    expect(loaded.items.first.scheme, SetSchemeType.reps);

    // plan + item enqueued for sync.
    final pending = await db.syncQueueDao.watchPendingCount().first;
    expect(pending, greaterThanOrEqualTo(2));
  });

  test('re-saving with an item removed tombstones the dropped item', () async {
    await repo
        .saveCustomPlan(_plan([_item('i1', 0), _item('i2', 1, scheme: SetSchemeType.time)]));
    var loaded = await repo.watchPlanDetail('plan1').first;
    expect(loaded!.items.length, 2);

    await repo.saveCustomPlan(_plan([_item('i1', 0)])); // dropped i2
    loaded = await repo.watchPlanDetail('plan1').first;
    expect(loaded!.items.length, 1);
    expect(loaded.items.first.id, 'i1');
  });

  test('deleting a custom plan tombstones it', () async {
    await repo.saveCustomPlan(_plan([_item('i1', 0)]));
    final result = await repo.deleteCustomPlan('plan1');
    expect(result.isOk, isTrue);

    final loaded = await repo.watchPlanDetail('plan1').first;
    expect(loaded, isNull);
  });
}
