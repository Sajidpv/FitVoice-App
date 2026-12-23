import 'package:freezed_annotation/freezed_annotation.dart';

import 'plan_item.dart';

part 'plan.freezed.dart';

/// A workout plan (TDD §3 `plans`) — either a built-in catalog plan or a
/// user-built custom plan.
///
/// Pure domain type: no `syncStatus`/`deleted`/`updatedAt` (data-layer
/// infrastructure). [items] is populated by `watchPlanDetail` and left
/// empty by the list query `watchPlans` — list cards don't need the full
/// prescription, so we don't pay to hydrate it.
@freezed
abstract class Plan with _$Plan {
  const Plan._();

  const factory Plan({
    required String id,
    required String name,
    required String description,
    required String level,
    required String goal,
    required int daysPerWeek,
    required bool isPremium,
    required bool isCustom,
    String? ownerUid,

    /// Raw day-structure JSON (TDD §3 `schedule_json`); parsed by the
    /// presentation layer when it needs the per-day layout.
    String? scheduleJson,
    @Default(<PlanItem>[]) List<PlanItem> items,
  }) = _Plan;

  bool get hasItems => items.isNotEmpty;
}
