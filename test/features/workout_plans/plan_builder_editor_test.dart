import 'package:fitvoice/features/workout_plans/domain/entities/plan.dart';
import 'package:fitvoice/features/workout_plans/domain/entities/plan_item.dart';
import 'package:fitvoice/features/workout_plans/presentation/builder/plan_builder_editor.dart';
import 'package:flutter_test/flutter_test.dart';

PlanItem _item(
  String id, {
  int order = 0,
  SetSchemeType scheme = SetSchemeType.reps,
  int? sets = 3,
  int? reps = 10,
  int? work,
}) =>
    PlanItem(
      id: id,
      planId: 'p',
      exerciseId: 'e',
      dayIndex: 0,
      orderIndex: order,
      scheme: scheme,
      sets: sets,
      reps: reps,
      workSeconds: work,
      restSeconds: 60,
    );

Plan _plan({String name = 'Plan', List<PlanItem> items = const []}) => Plan(
      id: 'p',
      name: name,
      description: '',
      level: 'beginner',
      goal: 'general',
      daysPerWeek: 3,
      isPremium: false,
      isCustom: true,
      items: items,
    );

void main() {
  final base = [_item('a', order: 0), _item('b', order: 1), _item('c', order: 2)];

  test('reorder moves the item and renumbers by position', () {
    final result = PlanBuilderEditor.reorder(base, 0, 2); // a -> end
    expect(result.map((e) => e.id).toList(), ['b', 'c', 'a']);
    expect(result.map((e) => e.orderIndex).toList(), [0, 1, 2]);
  });

  test('removeAt drops the item and renumbers', () {
    final result = PlanBuilderEditor.removeAt(base, 1);
    expect(result.map((e) => e.id).toList(), ['a', 'c']);
    expect(result.map((e) => e.orderIndex).toList(), [0, 1]);
  });

  test('add appends with the next orderIndex', () {
    final result = PlanBuilderEditor.add(base, _item('d', order: 99));
    expect(result.last.id, 'd');
    expect(result.last.orderIndex, 3);
  });

  test('replaceAt assigns a superset group and keeps order', () {
    final result =
        PlanBuilderEditor.replaceAt(base, 1, base[1].copyWith(supersetGroup: 2));
    expect(result[1].supersetGroup, 2);
    expect(result[1].orderIndex, 1);
    expect(result[1].isPartOfSuperset, isTrue);
  });

  test('validate flags an empty name and no exercises', () {
    final errors = PlanBuilderEditor.validate(_plan(name: ''));
    expect(errors.length, greaterThanOrEqualTo(2));
  });

  test('validate flags an under-specified reps item', () {
    final errors = PlanBuilderEditor.validate(
        _plan(items: [_item('a', sets: 0, reps: 0)]));
    expect(errors.any((e) => e.toLowerCase().contains('set')), isTrue);
  });

  test('validate flags a time item with no work seconds', () {
    final errors = PlanBuilderEditor.validate(_plan(items: [
      _item('a', scheme: SetSchemeType.time, sets: 3, reps: null, work: 0),
    ]));
    expect(errors.any((e) => e.toLowerCase().contains('work')), isTrue);
  });

  test('validate passes a well-formed plan', () {
    final errors = PlanBuilderEditor.validate(
        _plan(items: [_item('a', sets: 3, reps: 10)]));
    expect(errors, isEmpty);
  });
}
