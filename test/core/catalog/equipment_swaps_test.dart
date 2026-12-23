import 'dart:convert';
import 'dart:io';

import 'package:fitvoice/core/catalog/equipment.dart';
import 'package:fitvoice/core/catalog/equipment_swaps.dart';
import 'package:fitvoice/core/catalog/exercise_trait.dart';
import 'package:fitvoice/core/catalog/exercise_traits.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final seed = jsonDecode(
    File('assets/seed/catalog_seed.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final equipmentOf = {
    for (final e in (seed['exercises'] as List).cast<Map<String, dynamic>>())
      e['id'] as String: e['equipment'] as String,
  };
  final plans = (seed['plans'] as List).cast<Map<String, dynamic>>();

  List<List<String>> daysOf(String plan) {
    final days = <int, List<String>>{};
    for (final i in (seed['plan_items'] as List).cast<Map<String, dynamic>>()) {
      if (i['plan_id'] == plan) {
        (days[i['day_index'] as int] ??= []).add(i['exercise_id'] as String);
      }
    }
    return days.values.toList();
  }

  List<String> fit(
    List<String> exercises,
    Set<String> owned, {
    String goal = 'strength',
    int maxLevel = 3,
    Set<ExerciseTrait> avoid = const {},
  }) =>
      EquipmentSwaps.fit(
        exercises,
        equipmentOf: equipmentOf,
        owned: owned,
        goal: goal,
        maxLevel: maxLevel,
        avoid: avoid,
      );

  test('every kind of equipment has a name', () {
    expect(
      equipmentOf.values.toSet().difference({'bodyweight'}),
      gymEquipment,
    );
  });

  test('no plan gets harder on knees, back or heart, longer, or repetitive',
      () {
    for (final plan in plans) {
      for (final owned in [
        <String>{},
        {'dumbbell'},
        {'band'},
        {'kettlebell', 'pullup_bar'},
        gymEquipment,
      ]) {
        for (final day in daysOf(plan['id'] as String)) {
          final fitted = fit(day, owned, goal: plan['goal'] as String);
          final why = '${plan['id']} with $owned';
          expect(fitted, hasLength(day.length), reason: why);
          expect(fitted.toSet().length, day.toSet().length, reason: why);
          for (final (i, id) in fitted.indexed) {
            if (id == day[i]) continue;
            expect(
              equipmentOf[id] == 'bodyweight' ||
                  owned.contains(equipmentOf[id]),
              isTrue,
              reason: why,
            );
            expect(
              exerciseTraits[id]!
                  .traits
                  .difference({ExerciseTrait.floor}).difference(
                exerciseTraits[day[i]]!.traits,
              ),
              isEmpty,
              reason: '$why: ${day[i]} became $id',
            );
          }
        }
      }
    }
  });

  test('the fatty liver plan uses dumbbells, bands or a gym when it can', () {
    final day = daysOf('plan-liver-0001').first;
    expect(day, contains('ex-wallpush-0001'));
    expect(
      fit(day, {'dumbbell'}, goal: 'fatty_liver'),
      contains('ex-supportedrow-0001'),
    );
    expect(
      fit(day, gymEquipment, goal: 'fatty_liver'),
      containsAll(['ex-chestpress-0001', 'ex-cablerow-0001']),
    );
  });

  test('Kegels and the weeks after a birth stay as they are', () {
    for (final (plan, goal) in [
      ('plan-postnatal-0001', 'postnatal'),
      ('plan-mompouch-0001', 'postnatal'),
    ]) {
      for (final day in daysOf(plan)) {
        expect(fit(day, gymEquipment, goal: goal), day);
      }
    }
    final pelvic = daysOf('plan-pelvic-0001').first;
    final fitted = fit(pelvic, {'dumbbell'}, goal: 'pelvic_floor');
    expect(
      fitted.where((e) => e.contains('kegel')),
      pelvic.where((e) => e.contains('kegel')),
    );
  });

  test('without the equipment, a plan falls back on body weight', () {
    expect(
      fit(['ex-floorpress-0001', 'ex-row-0001'], const {}),
      isNot(anyElement(anyOf('ex-floorpress-0001', 'ex-row-0001'))),
    );
  });

  test('respects what the profile rules out', () {
    expect(
      fit(['ex-squat-0001'], gymEquipment, avoid: {ExerciseTrait.kneeLoad}),
      ['ex-squat-0001'],
    );
    expect(
      fit(['ex-pushup-0001'], gymEquipment, maxLevel: 1),
      ['ex-chestpress-0001'],
    );
  });
}
