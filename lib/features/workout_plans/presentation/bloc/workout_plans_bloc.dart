import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/error_mapper.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/utils/result.dart';
import '../../domain/entities/plan.dart';
import '../../domain/repositories/plan_repository.dart';
import 'plan_filter.dart';
import 'workout_plans_event.dart';
import 'workout_plans_state.dart';

/// ViewModel for the plans browse screen (TDD §8 `WorkoutPlansBloc`).
///
/// **Offline-first.** It subscribes to [PlanRepository.watchPlans] — a live
/// drift stream — so the initial cached list, a landed catalog refresh, AND
/// background-sync writes all flow into [WorkoutPlansLoaded] through the same
/// path. Reads never block on the network.
///
/// **Refresh is additive.** [WorkoutPlansRefreshRequested] layers network data
/// on top of the cache: it flips [WorkoutPlansLoaded.isRefreshing], and on
/// failure it sets [WorkoutPlansLoaded.refreshError] while keeping [plans]
/// intact — it never replaces cached data with [WorkoutPlansFailure]
/// (TDD §4; flows §10).
///
/// **DI.** Depends on [PlanRepository] via GetIt. Deliberately *not*
/// `@injectable` yet: the repository has no registered implementation at the
/// time of writing, so wire this at the screen with
/// `WorkoutPlansBloc(getIt<PlanRepository>())`, or add the annotation once
/// `PlanRepositoryImpl` is registered.
class WorkoutPlansBloc extends Bloc<WorkoutPlansEvent, WorkoutPlansState> {
  WorkoutPlansBloc(this._repository)
      : super(const WorkoutPlansState.initial()) {
    on<WorkoutPlansStarted>(_onStarted);
    on<WorkoutPlansRefreshRequested>(_onRefreshRequested);
    on<WorkoutPlansFilterChanged>(_onFilterChanged);
    on<PlansStreamUpdated>(_onStreamUpdated);
    on<PlansStreamFailed>(_onStreamFailed);
  }

  final PlanRepository _repository;

  StreamSubscription<List<Plan>>? _subscription;

  // Retained source of truth for rebuilding the loaded state. `_allPlans ==
  // null` means no drift snapshot has arrived yet.
  List<Plan>? _allPlans;
  PlanFilter _filter = PlanFilter.all;
  bool _isRefreshing = false;
  Failure? _refreshError;

  void _onStarted(WorkoutPlansStarted event, Emitter<WorkoutPlansState> emit) {
    if (_subscription != null) return; // idempotent
    emit(const WorkoutPlansState.loading());
    _subscription = _repository.watchPlans().listen(
          (plans) => add(WorkoutPlansEvent.streamUpdated(plans)),
          onError: (Object e) => add(WorkoutPlansEvent.streamFailed(e)),
        );
  }

  Future<void> _onRefreshRequested(
    WorkoutPlansRefreshRequested event,
    Emitter<WorkoutPlansState> emit,
  ) async {
    // Nothing cached yet — let the drift stream lead the first load.
    if (_allPlans == null) return;

    _isRefreshing = true;
    _refreshError = null;
    emit(_loaded());

    final result = await _repository.refreshCatalog();
    _isRefreshing = false;
    switch (result) {
      case Ok():
        _refreshError = null;
      case Err(:final failure):
        _refreshError = failure; // non-blocking; cached plans stay put
    }
    // Rebuild from retained state: any stream snapshot that landed during the
    // refresh is already reflected in [_allPlans].
    emit(_loaded());
  }

  void _onFilterChanged(
    WorkoutPlansFilterChanged event,
    Emitter<WorkoutPlansState> emit,
  ) {
    _filter = event.filter;
    if (_allPlans != null) emit(_loaded());
  }

  void _onStreamUpdated(
    PlansStreamUpdated event,
    Emitter<WorkoutPlansState> emit,
  ) {
    _allPlans = event.plans;
    emit(_loaded());
  }

  void _onStreamFailed(
    PlansStreamFailed event,
    Emitter<WorkoutPlansState> emit,
  ) {
    // A drift read error must never clobber cached data; only surface a hard
    // failure when there's nothing to show.
    if (_allPlans != null) return;
    emit(WorkoutPlansState.failure(ErrorMapper.fromObject(event.error)));
  }

  WorkoutPlansState _loaded() => WorkoutPlansState.loaded(
        plans: _applyFilter(_allPlans ?? const <Plan>[], _filter),
        isRefreshing: _isRefreshing,
        refreshError: _refreshError,
        filter: _filter,
      );

  List<Plan> _applyFilter(List<Plan> all, PlanFilter filter) =>
      switch (filter) {
        PlanFilter.all => all,
        PlanFilter.free => all.where((p) => !p.isPremium).toList(),
        PlanFilter.premium => all.where((p) => p.isPremium).toList(),
        PlanFilter.custom => all.where((p) => p.isCustom).toList(),
      };

  @override
  Future<void> close() {
    _subscription?.cancel();
    return super.close();
  }
}
