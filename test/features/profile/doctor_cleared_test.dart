import 'dart:convert';
import 'dart:io';

import 'package:fitvoice/core/catalog/easier_day.dart';
import 'package:fitvoice/core/catalog/equipment_swaps.dart';
import 'package:fitvoice/core/catalog/exercise_trait.dart';
import 'package:fitvoice/core/catalog/exercise_traits.dart';
import 'package:fitvoice/features/profile/domain/user_profile.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pregnancy, a recent birth and a heart condition: the profile, the lists,
/// and everything besides the personal plan that picks exercises.
void main() {
  const year = 2026;
  final seed = jsonDecode(
    File('assets/seed/catalog_seed.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final equipmentOf = {
    for (final e in (seed['exercises'] as List).cast<Map<String, dynamic>>())
      e['id'] as String: e['equipment'] as String,
  };
  final plans = (seed['plans'] as List).cast<Map<String, dynamic>>();
  final items = (seed['plan_items'] as List).cast<Map<String, dynamic>>();

  List<List<String>> daysOf(String plan) {
    final days = <int, List<String>>{};
    for (final i in items.where((i) => i['plan_id'] == plan)) {
      (days[i['day_index'] as int] ??= []).add(i['exercise_id'] as String);
    }
    return days.values.toList();
  }

  const pregnant = UserProfile(
    sex: Sex.female,
    birthYear: 1994,
    heightCm: 165,
    weightKg: 70,
    conditions: {HealthCondition.pregnancy},
    cleared: {HealthCondition.pregnancy},
  );
  bool allowedFor(UserProfile p, String id) =>
      ExerciseSafety.allows(id, exerciseTraits[id], p, year);
  final everything = {...equipmentOf.values}..remove('bodyweight');

  group('the profile', () {
    test('an old profile without clearances decodes with none', () {
      final old = jsonEncode({
        'sex': 'female',
        'birthYear': 1994,
        'heightCm': 165,
        'weightKg': 70,
        'level': 'beginner',
        'goals': ['generalFitness'],
        'daysPerWeek': 3,
        'minutes': 20,
        'conditions': ['heart', 'kneePain'],
        'workday': null,
      });
      final p = UserProfile.decode(old)!;
      expect(p.cleared, isEmpty);
      expect(p.askDoctorFirst, isTrue);
      expect(p.waitingForDoctor, [HealthCondition.heart]);
    });

    test("an old 'pregnancy' stays pregnancy and is never cleared by itself",
        () {
      final old = jsonEncode({
        'sex': 'female',
        'birthYear': 1994,
        'heightCm': 165,
        'weightKg': 70,
        'level': 'beginner',
        'goal': 'weightLoss',
        'daysPerWeek': 3,
        'minutes': 20,
        'conditions': ['pregnancy'],
      });
      final p = UserProfile.decode(old)!;
      expect(p.conditions, {HealthCondition.pregnancy});
      expect(p.cleared, isEmpty);
      expect(p.askDoctorFirst, isTrue);
    });

    test('clearances survive saving; unticking a condition removes its own',
        () {
      final both = pregnant.copyWith(
        conditions: {HealthCondition.pregnancy, HealthCondition.heart},
        cleared: {HealthCondition.pregnancy, HealthCondition.heart},
      );
      expect(UserProfile.decode(both.encode()), both);
      expect(both.askDoctorFirst, isFalse);

      final noHeart = both.copyWith(conditions: {HealthCondition.pregnancy});
      expect(noHeart.cleared, {HealthCondition.pregnancy});
      final again = noHeart.copyWith(
        conditions: {HealthCondition.pregnancy, HealthCondition.heart},
      );
      expect(again.cleared, {HealthCondition.pregnancy});
      expect(again.askDoctorFirst, isTrue);
      expect(again.waitingForDoctor, [HealthCondition.heart]);
    });

    test('only conditions that need a doctor can be cleared', () {
      final p = pregnant.copyWith(
        conditions: {HealthCondition.pregnancy, HealthCondition.kneePain},
        cleared: {HealthCondition.pregnancy, HealthCondition.kneePain},
      );
      expect(p.cleared, {HealthCondition.pregnancy});
      final tampered = jsonDecode(p.encode()) as Map<String, dynamic>
        ..['cleared'] = ['pregnancy', 'kneePain', 'heart', 'nonsense'];
      expect(
        UserProfile.decode(jsonEncode(tampered))!.cleared,
        {HealthCondition.pregnancy},
      );
    });
  });

  group('the lists', () {
    test('every listed exercise exists', () {
      for (final id in ExerciseSafety.postpartumMoves) {
        expect(exerciseTraits, contains(id));
      }
    });

    test('listed exercises have no jumping, sprints or long holds', () {
      for (final id in ExerciseSafety.postpartumMoves) {
        final t = exerciseTraits[id]!;
        expect(t.traits, isNot(contains(ExerciseTrait.impact)), reason: id);
        expect(t.traits, isNot(contains(ExerciseTrait.intense)), reason: id);
        expect(t.traits, isNot(contains(ExerciseTrait.hold)), reason: id);
        expect(t.kind, isNot(MoveKind.balance), reason: id);
      }
    });

    test('pregnancy keeps to its list; after a birth the longer list', () {
      for (final id in exerciseTraits.keys) {
        expect(
          allowedFor(pregnant, id),
          ExerciseSafety.pregnancyMoves.contains(id),
          reason: id,
        );
      }
      final after = pregnant.copyWith(
        conditions: {HealthCondition.postpartum},
        cleared: {HealthCondition.postpartum},
      );
      expect(allowedFor(after, 'ex-bridge-0001'), isTrue);
      expect(allowedFor(after, 'ex-plank-0001'), isFalse);
      expect(
        ExerciseSafety.concern('ex-plank-0001', null, after, year),
        'you gave birth recently',
      );
    });

    test('with several conditions every rule applies', () {
      final both = pregnant.copyWith(
        conditions: {HealthCondition.pregnancy, HealthCondition.postpartum},
      );
      expect(ExerciseSafety.allowed(both), ExerciseSafety.pregnancyMoves);
      expect(allowedFor(both, 'ex-bridge-0001'), isFalse);

      final heart = pregnant.copyWith(
        conditions: {HealthCondition.pregnancy, HealthCondition.heart},
      );
      for (final id in exerciseTraits.keys) {
        final t = exerciseTraits[id]!.traits;
        if (t.contains(ExerciseTrait.impact) ||
            t.contains(ExerciseTrait.intense) ||
            t.contains(ExerciseTrait.hold) ||
            !ExerciseSafety.pregnancyMoves.contains(id)) {
          expect(allowedFor(heart, id), isFalse, reason: id);
        }
      }
    });

    test('a heart condition leaves out jumping, sprints and long holds', () {
      const heart = UserProfile(
        level: FitnessLevel.advanced,
        conditions: {HealthCondition.heart},
        cleared: {HealthCondition.heart},
      );
      for (final MapEntry(:key, :value) in exerciseTraits.entries) {
        final hard = value.traits.any(
          {ExerciseTrait.impact, ExerciseTrait.intense, ExerciseTrait.hold}
              .contains,
        );
        expect(allowedFor(heart, key), !hard, reason: key);
      }
      expect(ExerciseSafety.maxLevel(heart), 1);
    });

    test('an exercise the catalog does not describe is not allowed in '
        'pregnancy', () {
      expect(allowedFor(pregnant, 'ex-someday-0001'), isFalse);
      expect(
        allowedFor(const UserProfile(), 'ex-someday-0001'),
        isTrue,
      );
    });
  });

  group('while pregnant', () {
    test('ready-made plans: every exercise off the list is flagged', () {
      var flagged = 0;
      for (final i in items) {
        final id = i['exercise_id'] as String;
        final concern =
            ExerciseSafety.concern(id, exerciseTraits[id], pregnant, year);
        if (ExerciseSafety.pregnancyMoves.contains(id)) {
          expect(concern, isNull, reason: id);
        } else {
          expect(concern, 'you are pregnant', reason: id);
          flagged++;
        }
      }
      expect(flagged, greaterThan(0));
    });

    test('equipment swaps never bring in an exercise off the list', () {
      for (final plan in plans) {
        for (final day in daysOf(plan['id'] as String)) {
          for (final owned in [<String>{}, everything]) {
            final fitted = EquipmentSwaps.fit(
              day,
              equipmentOf: equipmentOf,
              owned: owned,
              goal: plan['goal'] as String,
              maxLevel: ExerciseSafety.maxLevel(pregnant),
              avoid: ExerciseSafety.avoid(pregnant, year).keys.toSet(),
              allowed: (id) => allowedFor(pregnant, id),
            );
            for (final (i, id) in fitted.indexed) {
              if (id == day[i]) continue;
              expect(
                allowedFor(pregnant, id),
                isTrue,
                reason: '${plan['id']}: ${day[i]} -> $id',
              );
            }
          }
        }
      }
    });

    test('easier days never bring in an exercise off the list', () {
      var replaced = 0;
      for (final plan in plans) {
        for (final day in daysOf(plan['id'] as String)) {
          final softer = EasierDay.soften(
            day,
            allowed: (id) => allowedFor(pregnant, id),
          );
          for (final (i, id) in softer.indexed) {
            if (id == day[i]) continue;
            replaced++;
            expect(allowedFor(pregnant, id), isTrue, reason: id);
          }
        }
      }
      expect(replaced, greaterThan(0));
    });
  });
}
