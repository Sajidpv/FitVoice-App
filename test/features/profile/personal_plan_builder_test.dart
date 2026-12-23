import 'dart:convert';
import 'dart:io';

import 'package:fitvoice/core/catalog/exercise_trait.dart';
import 'package:fitvoice/core/catalog/exercise_traits.dart';
import 'package:fitvoice/features/profile/domain/personal_plan_builder.dart';
import 'package:fitvoice/features/profile/domain/user_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const year = 2026;
  final seed = jsonDecode(
    File('assets/seed/catalog_seed.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final exercises = (seed['exercises'] as List).cast<Map<String, dynamic>>();
  final pool = [
    for (final e in exercises)
      PlanCandidate(
        id: e['id'] as String,
        equipment: e['equipment'] as String,
        traits: exerciseTraits[e['id']]!,
      ),
  ];

  const average = UserProfile(
    birthYear: 1990,
    heightCm: 170,
    weightKg: 68,
    level: FitnessLevel.intermediate,
  );

  PersonalPlan build(UserProfile p, {Set<String> equipment = const {}}) =>
      PersonalPlanBuilder.build(
        profile: p,
        pool: pool,
        year: year,
        equipment: equipment,
      )!;

  Iterable<PlannedMove> moves(PersonalPlan p) => p.days.expand((d) => d);
  MoveKind kindOf(PlannedMove m) => exerciseTraits[m.exerciseId]!.kind;
  final equipmentOf = {for (final c in pool) c.id: c.equipment};

  test('every exercise has traits', () {
    expect({for (final e in exercises) e['id']}, exerciseTraits.keys.toSet());
  });

  test('no combination of answers gives an unsafe, empty or wrong-length plan',
      () {
    final able = [
      for (final c in HealthCondition.values)
        if (!c.needsDoctor) c,
    ];
    var plans = 0;
    for (var mask = 0; mask < 1 << able.length; mask++) {
      final conditions = {
        for (var i = 0; i < able.length; i++)
          if (mask & (1 << i) != 0) able[i],
      };
      for (final level in FitnessLevel.values) {
        for (final goal in FitnessGoal.values) {
          for (final (weight, born) in [(60.0, 1990), (110.0, 1955)]) {
            for (final minutes in const [10, 20, 45]) {
              final profile = UserProfile(
                sex: Sex.values[mask % 3],
                birthYear: born,
                heightCm: 168,
                weightKg: weight,
                level: level,
                goals: {goal},
                daysPerWeek: 2 + mask % 5,
                minutes: minutes,
                conditions: conditions,
              );
              final plan = build(profile);
              final avoid = ExerciseSafety.avoid(profile, year).keys.toSet();
              for (final day in plan.days) {
                plans++;
                for (final m in day) {
                  final t = exerciseTraits[m.exerciseId]!;
                  expect(t.traits.intersection(avoid), isEmpty,
                      reason: '${m.exerciseId} for ${profile.encode()}');
                  expect(t.level, lessThanOrEqualTo(level.index + 1));
                }
                expect({for (final m in day) m.exerciseId}, hasLength(day.length));
                final total = day.fold<int>(0, (s, m) => s + m.seconds) / 60;
                expect(total, inInclusiveRange(minutes * .75, minutes * 1.2),
                    reason: profile.encode());
                expect(kindOf(day.first), MoveKind.warmUp);
                expect(kindOf(day.last), MoveKind.coolDown);
              }
            }
          }
        }
      }
    }
    expect(plans, greaterThan(10000));
  });

  test('a heart condition, pregnancy or a recent birth gets no plan until a '
      'doctor agrees', () {
    for (final c in HealthCondition.values.where((c) => c.needsDoctor)) {
      final waiting = average.copyWith(conditions: {c});
      expect(waiting.askDoctorFirst, isTrue);
      expect(
        PersonalPlanBuilder.build(profile: waiting, pool: pool, year: year),
        isNull,
      );
      final cleared = waiting.copyWith(cleared: {c});
      expect(cleared.askDoctorFirst, isFalse);
      expect(
        PersonalPlanBuilder.build(profile: cleared, pool: pool, year: year),
        isNotNull,
      );
    }
  });

  group('once a doctor agreed', () {
    final doctor = [
      for (final c in HealthCondition.values)
        if (c.needsDoctor) c,
    ];
    final others = [
      for (final c in HealthCondition.values)
        if (!c.needsDoctor) c,
    ];
    final everything = {for (final c in pool) c.equipment}
      ..remove(PersonalPlanBuilder.bodyweight);
    final goalChoices = [
      for (final g in FitnessGoal.values) {g},
      FitnessGoal.values.toSet(),
    ];

    test('every combination is null until cleared, then safe, gentle and the '
        'right length', () {
      var plans = 0;
      final short = <String>{};
      for (var d = 1; d < 1 << doctor.length; d++) {
        final needing = {
          for (var i = 0; i < doctor.length; i++)
            if (d & (1 << i) != 0) doctor[i],
        };
        for (var mask = 0; mask < 1 << others.length; mask++) {
          final conditions = {
            ...needing,
            for (var i = 0; i < others.length; i++)
              if (mask & (1 << i) != 0) others[i],
          };
          for (final level in FitnessLevel.values) {
            for (final goals in goalChoices) {
              for (final minutes in UserProfile.minutesChoices) {
                for (final equipment in [const <String>{}, everything]) {
                  final waiting = UserProfile(
                    sex: Sex.values[mask % 3],
                    birthYear: mask.isEven ? 1990 : 1960,
                    heightCm: 168,
                    weightKg: mask % 4 < 2 ? 60 : 110,
                    level: level,
                    goals: goals,
                    daysPerWeek: 2 + mask % 5,
                    minutes: minutes,
                    conditions: conditions,
                  );
                  expect(
                    PersonalPlanBuilder.build(
                      profile: waiting,
                      pool: pool,
                      year: year,
                      equipment: equipment,
                    ),
                    isNull,
                  );
                  final profile = waiting.copyWith(cleared: needing);
                  final plan = PersonalPlanBuilder.build(
                    profile: profile,
                    pool: pool,
                    year: year,
                    equipment: equipment,
                  );
                  final why = '${profile.encode()} with $equipment';
                  expect(plan, isNotNull, reason: why);
                  expect(
                    plan!.reasons.join(' '),
                    contains('Stop and get medical help'),
                  );
                  for (final day in plan.days) {
                    plans++;
                    for (final m in day) {
                      final t = exerciseTraits[m.exerciseId]!;
                      expect(
                        ExerciseSafety.concern(m.exerciseId, t, profile, year),
                        isNull,
                        reason: '${m.exerciseId} for $why',
                      );
                      expect(
                        ExerciseSafety.levelFits(m.exerciseId, t, profile),
                        isTrue,
                        reason: '${m.exerciseId} for $why',
                      );
                      expect(m.sets, lessThanOrEqualTo(2), reason: why);
                      if (m.reps != null) expect(m.reps, 12);
                    }
                    expect(
                      {for (final m in day) m.exerciseId},
                      hasLength(day.length),
                    );
                    // With machines and time, the warm-up is minutes on one.
                    expect(
                      kindOf(day.first) == MoveKind.warmUp ||
                          PersonalPlanBuilder.stationKinds
                              .contains(equipmentOf[day.first.exerciseId]),
                      isTrue,
                      reason: why,
                    );
                    expect(kindOf(day.last), MoveKind.coolDown);
                    final total =
                        day.fold<int>(0, (s, m) => s + m.seconds) / 60;
                    if (total < minutes * .75 || total > minutes * 1.2) {
                      short.add(
                        '${needing.map((c) => c.name).join('+')}, '
                        '$minutes min, '
                        '${equipment.isEmpty ? 'no equipment' : 'all equipment'}'
                        ': ${total.toStringAsFixed(1)} min',
                      );
                    }
                  }
                }
              }
            }
          }
        }
      }
      expect(short, isEmpty, reason: short.join('\n'));
      expect(plans, greaterThan(10000));
    });
  });

  test('fatty liver mixes steady movement with strength', () {
    final plan = build(
      average.copyWith(conditions: {HealthCondition.fattyLiver}),
    );
    for (final day in plan.days) {
      final kinds = {for (final m in day) kindOf(m)};
      expect(kinds, containsAll([MoveKind.cardio, MoveKind.legs]));
    }
    expect(plan.reasons.first, contains('fatty liver'));
  });

  test('weight and height change the plan', () {
    final light = build(average);
    final heavy = build(average.copyWith(weightKg: 105));
    bool jumps(PersonalPlan p) => moves(p).any(
          (m) => exerciseTraits[m.exerciseId]!
              .traits
              .contains(ExerciseTrait.impact),
        );
    expect(jumps(light), isTrue);
    expect(jumps(heavy), isFalse);
    expect(heavy.reasons.join(), contains('joints'));
  });

  test('women get more hip work and men more pushing, when that is the goal',
      () {
    int count(Sex sex, MoveKind kind) => moves(
          build(
            average.copyWith(sex: sex, goals: {FitnessGoal.strength}, minutes: 30),
          ),
        ).where((m) => kindOf(m) == kind).fold(0, (s, m) => s + m.sets);
    expect(
      count(Sex.female, MoveKind.hinge),
      greaterThan(count(Sex.male, MoveKind.hinge)),
    );
    expect(
      count(Sex.male, MoveKind.push),
      greaterThan(count(Sex.female, MoveKind.push)),
    );
  });

  test('an underweight or young person is not given a weight loss plan', () {
    final thin = build(
      average.copyWith(weightKg: 50, goals: {FitnessGoal.weightLoss}),
    );
    expect(thin.reasons.first, contains('already low'));
    final young = build(
      average.copyWith(birthYear: 2011, goals: {FitnessGoal.weightLoss}),
    );
    expect(young.reasons.first, contains('for adults'));
  });

  test('dumbbells are used only when owned', () {
    bool uses(PersonalPlan p) => moves(p).any(
          (m) => pool.firstWhere((c) => c.id == m.exerciseId).equipment ==
              'dumbbell',
        );
    final strong = average.copyWith(goals: {FitnessGoal.strength});
    expect(uses(build(strong)), isFalse);
    expect(uses(build(strong, equipment: {'dumbbell'})), isTrue);
  });

  test('ready-made health plans obey the same rules', () {
    const owner = {
      'fatty_liver': HealthCondition.fattyLiver,
      'diabetes': HealthCondition.diabetes,
      'blood_pressure': HealthCondition.bloodPressure,
      'cholesterol': HealthCondition.cholesterol,
      'pcos': HealthCondition.pcos,
      'knee': HealthCondition.kneePain,
      'back': HealthCondition.backPain,
    };
    final items = (seed['plan_items'] as List).cast<Map<String, dynamic>>();
    final seen = <HealthCondition>{};
    for (final plan in (seed['plans'] as List).cast<Map<String, dynamic>>()) {
      final senior = plan['goal'] == 'seniors';
      final condition = owner[plan['goal']];
      if (condition == null && !senior) continue;
      if (condition != null) seen.add(condition);
      final avoid = ExerciseSafety.avoid(
        UserProfile(
          birthYear: senior ? 1955 : null,
          conditions: {if (condition != null) condition},
        ),
        year,
      ).keys.toSet();
      for (final i in items.where((i) => i['plan_id'] == plan['id'])) {
        expect(
          exerciseTraits[i['exercise_id']]!.traits.intersection(avoid),
          isEmpty,
          reason: '${plan['name']}: ${i['exercise_id']}',
        );
      }
    }
    expect(seen, hasLength(7));
  });

  test('a profile survives being saved', () {
    final p = average.copyWith(
      sex: Sex.female,
      conditions: {HealthCondition.pcos, HealthCondition.kneePain},
    );
    expect(UserProfile.decode(p.encode()), p);
    expect(UserProfile.decode('nonsense'), isNull);
  });
}
