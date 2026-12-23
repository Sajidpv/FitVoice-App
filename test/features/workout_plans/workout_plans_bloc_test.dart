import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:fitvoice/core/error/failures.dart';
import 'package:fitvoice/core/utils/result.dart';
import 'package:fitvoice/features/workout_plans/domain/entities/plan.dart';
import 'package:fitvoice/features/workout_plans/domain/repositories/plan_repository.dart';
import 'package:fitvoice/features/workout_plans/presentation/bloc/plan_filter.dart';
import 'package:fitvoice/features/workout_plans/presentation/bloc/workout_plans_bloc.dart';
import 'package:fitvoice/features/workout_plans/presentation/bloc/workout_plans_event.dart';
import 'package:fitvoice/features/workout_plans/presentation/bloc/workout_plans_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockPlanRepository extends Mock implements PlanRepository {}

Plan _plan(String id, {bool premium = false, bool custom = false}) => Plan(
      id: id,
      name: id,
      description: '',
      level: 'beginner',
      goal: 'general',
      daysPerWeek: 3,
      isPremium: premium,
      isCustom: custom,
    );

/// Lets queued microtasks (the stream→event bridge, awaited refreshes) settle.
Future<void> flush() => Future<void>.delayed(Duration.zero);

void main() {
  late MockPlanRepository repo;
  late StreamController<List<Plan>> plansStream;

  final free = _plan('free-1');
  final free2 = _plan('free-2');
  final premium = _plan('premium-1', premium: true);

  setUp(() {
    repo = MockPlanRepository();
    plansStream = StreamController<List<Plan>>.broadcast();
    when(() => repo.watchPlans()).thenAnswer((_) => plansStream.stream);
    // Default: refresh succeeds. Overridden per-test where needed.
    when(() => repo.refreshCatalog()).thenAnswer((_) async => Ok<void>(null));
  });

  tearDown(() => plansStream.close());

  WorkoutPlansBloc build() => WorkoutPlansBloc(repo);

  blocTest<WorkoutPlansBloc, WorkoutPlansState>(
    'offline load: started serves the cached drift list, no network touched',
    build: build,
    act: (bloc) async {
      bloc.add(const WorkoutPlansEvent.started());
      await flush();
      plansStream.add([free, free2]); // drift's cached slice (offline)
      await flush();
    },
    expect: () => [
      isA<WorkoutPlansLoading>(),
      isA<WorkoutPlansLoaded>()
          .having((s) => s.plans.length, 'plans', 2)
          .having((s) => s.isRefreshing, 'isRefreshing', false)
          .having((s) => s.refreshError, 'refreshError', isNull),
    ],
    verify: (_) {
      verify(() => repo.watchPlans()).called(1);
      // The read path must never hit the network.
      verifyNever(() => repo.refreshCatalog());
    },
  );

  blocTest<WorkoutPlansBloc, WorkoutPlansState>(
    'refresh success: toggles isRefreshing true→false, clears error, keeps data',
    build: build,
    act: (bloc) async {
      bloc.add(const WorkoutPlansEvent.started());
      await flush();
      plansStream.add([free]);
      await flush();
      bloc.add(const WorkoutPlansEvent.refreshRequested());
      await flush();
    },
    skip: 2, // loading + initial loaded
    expect: () => [
      isA<WorkoutPlansLoaded>()
          .having((s) => s.isRefreshing, 'isRefreshing', true)
          .having((s) => s.plans.length, 'plans', 1),
      isA<WorkoutPlansLoaded>()
          .having((s) => s.isRefreshing, 'isRefreshing', false)
          .having((s) => s.refreshError, 'refreshError', isNull)
          .having((s) => s.plans.length, 'plans', 1),
    ],
    verify: (_) => verify(() => repo.refreshCatalog()).called(1),
  );

  blocTest<WorkoutPlansBloc, WorkoutPlansState>(
    'refresh failure with cache intact: sets refreshError, keeps plans, '
    'never emits a failure state',
    build: build,
    setUp: () {
      when(() => repo.refreshCatalog()).thenAnswer(
        (_) async => Err<void>(const ServerFailure('catalog refresh failed')),
      );
    },
    act: (bloc) async {
      bloc.add(const WorkoutPlansEvent.started());
      await flush();
      plansStream.add([free, free2]);
      await flush();
      bloc.add(const WorkoutPlansEvent.refreshRequested());
      await flush();
    },
    skip: 2,
    // Exact matching here is the assertion that NO WorkoutPlansFailure slips in.
    expect: () => [
      isA<WorkoutPlansLoaded>().having((s) => s.isRefreshing, 'isRefreshing', true),
      isA<WorkoutPlansLoaded>()
          .having((s) => s.isRefreshing, 'isRefreshing', false)
          .having((s) => s.refreshError, 'refreshError', isA<ServerFailure>())
          .having((s) => s.plans.length, 'plans intact', 2),
    ],
  );

  blocTest<WorkoutPlansBloc, WorkoutPlansState>(
    'premium slice appears after an entitled refresh pulls it into drift',
    build: build,
    act: (bloc) async {
      bloc.add(const WorkoutPlansEvent.started());
      await flush();
      plansStream.add([free]); // free-only before entitlement
      await flush();
      // Entitlement flips elsewhere; the user/app triggers a refresh. The repo
      // (now entitled) pulls premium catalog content into drift...
      bloc.add(const WorkoutPlansEvent.refreshRequested());
      await flush();
      // ...which the live drift stream re-emits, premium now included.
      plansStream.add([free, premium]);
      await flush();
    },
    skip: 2, // loading + initial loaded([free])
    expect: () => [
      isA<WorkoutPlansLoaded>().having((s) => s.isRefreshing, 'isRefreshing', true),
      isA<WorkoutPlansLoaded>().having((s) => s.isRefreshing, 'isRefreshing', false),
      isA<WorkoutPlansLoaded>()
          .having((s) => s.plans.any((p) => p.isPremium), 'premium present', true)
          .having((s) => s.plans.length, 'plans', 2),
    ],
  );

  blocTest<WorkoutPlansBloc, WorkoutPlansState>(
    'drift stream error before any data → failure (no cache to preserve)',
    build: build,
    act: (bloc) async {
      bloc.add(const WorkoutPlansEvent.started());
      await flush();
      plansStream.addError(const CacheFailure('db read failed'));
      await flush();
    },
    expect: () => [
      isA<WorkoutPlansLoading>(),
      isA<WorkoutPlansFailure>()
          .having((s) => s.failure, 'failure', isA<CacheFailure>()),
    ],
  );

  blocTest<WorkoutPlansBloc, WorkoutPlansState>(
    'filterChanged narrows the cached list client-side, no re-read of drift',
    build: build,
    act: (bloc) async {
      bloc.add(const WorkoutPlansEvent.started());
      await flush();
      plansStream.add([free, premium, _plan('custom-1', custom: true)]);
      await flush();
      bloc.add(const WorkoutPlansEvent.filterChanged(PlanFilter.premium));
      await flush();
    },
    skip: 2, // loading + initial loaded(all three)
    expect: () => [
      isA<WorkoutPlansLoaded>()
          .having((s) => s.filter, 'filter', PlanFilter.premium)
          .having((s) => s.plans.length, 'filtered count', 1)
          .having((s) => s.plans.single.isPremium, 'is premium', true),
    ],
    verify: (_) => verify(() => repo.watchPlans()).called(1), // one subscription
  );
}
