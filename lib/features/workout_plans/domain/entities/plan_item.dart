import 'package:freezed_annotation/freezed_annotation.dart';

part 'plan_item.freezed.dart';

/// How a plan item is prescribed (TDD §3 `scheme_type`: reps|time|amrap).
/// Domain-owned on purpose: the entity layer never imports the drift enum
/// (`SchemeType`) — the data layer maps between the two.
enum SetSchemeType { reps, time, amrap }

/// One prescribed movement within a [Plan]'s day (TDD §3 `plan_items`).
///
/// Pure domain type: no sync bookkeeping (`syncStatus`/`deleted`) and no
/// `updatedAt` — those are infrastructure the data layer owns and filters.
@freezed
abstract class PlanItem with _$PlanItem {
  const PlanItem._();

  const factory PlanItem({
    required String id,
    required String planId,
    required String exerciseId,
    required int dayIndex,
    required int orderIndex,
    required SetSchemeType scheme,
    int? sets,
    int? reps,
    int? workSeconds,
    int? restSeconds,

    /// Items sharing a non-null group run as a superset (alternating).
    int? supersetGroup,
    String? notes,
  }) = _PlanItem;

  bool get isTimed => scheme == SetSchemeType.time;
  bool get isPartOfSuperset => supersetGroup != null;
}
