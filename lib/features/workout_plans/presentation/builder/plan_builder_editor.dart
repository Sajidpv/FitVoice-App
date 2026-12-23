import '../../domain/entities/plan.dart';
import '../../domain/entities/plan_item.dart';

/// Pure reducer for the plan builder (flows §3). All mutations return new
/// lists with `orderIndex` renumbered to list position, so the UI and the
/// persisted order never drift apart. Ids are supplied by the caller, keeping
/// this deterministic and testable.
abstract final class PlanBuilderEditor {
  /// A freshly-added exercise defaults to a straight 3×10 with 60s rest.
  static PlanItem newItem({
    required String id,
    required String planId,
    required String exerciseId,
    required int orderIndex,
    int dayIndex = 0,
  }) =>
      PlanItem(
        id: id,
        planId: planId,
        exerciseId: exerciseId,
        dayIndex: dayIndex,
        orderIndex: orderIndex,
        scheme: SetSchemeType.reps,
        sets: 3,
        reps: 10,
        restSeconds: 60,
      );

  static List<PlanItem> add(List<PlanItem> items, PlanItem item) =>
      renumber([...items, item]);

  static List<PlanItem> removeAt(List<PlanItem> items, int index) {
    if (index < 0 || index >= items.length) return items;
    return renumber([...items]..removeAt(index));
  }

  static List<PlanItem> replaceAt(
      List<PlanItem> items, int index, PlanItem item) {
    if (index < 0 || index >= items.length) return items;
    final next = [...items];
    next[index] = item.copyWith(orderIndex: index);
    return next;
  }

  /// Matches ReorderableListView's `onReorderItem`: [newIndex] is the item's
  /// final position, already adjusted for its removal from [oldIndex].
  static List<PlanItem> reorder(
      List<PlanItem> items, int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= items.length) return items;
    final next = [...items];
    final moved = next.removeAt(oldIndex);
    next.insert(newIndex.clamp(0, next.length), moved);
    return renumber(next);
  }

  static List<PlanItem> renumber(List<PlanItem> items) => [
        for (var i = 0; i < items.length; i++) items[i].copyWith(orderIndex: i),
      ];

  /// Human-readable problems blocking a save; empty means valid.
  static List<String> validate(Plan plan) {
    final errors = <String>[];
    if (plan.name.trim().isEmpty) errors.add('Give your plan a name.');
    if (plan.items.isEmpty) errors.add('Add at least one exercise.');
    for (final it in plan.items) {
      final label = 'Exercise ${it.orderIndex + 1}';
      switch (it.scheme) {
        case SetSchemeType.reps:
          if ((it.sets ?? 0) < 1) errors.add('$label: needs at least 1 set.');
          if ((it.reps ?? 0) < 1) errors.add('$label: needs at least 1 rep.');
        case SetSchemeType.time:
          if ((it.sets ?? 0) < 1) errors.add('$label: needs at least 1 set.');
          if ((it.workSeconds ?? 0) < 1) {
            errors.add('$label: work time must be above 0s.');
          }
        case SetSchemeType.amrap:
          if ((it.workSeconds ?? 0) < 1) {
            errors.add('$label: work time must be above 0s.');
          }
      }
      if ((it.restSeconds ?? 0) < 0) {
        errors.add('$label: rest cannot be negative.');
      }
    }
    return errors;
  }
}
