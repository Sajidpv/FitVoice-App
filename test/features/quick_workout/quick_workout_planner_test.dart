import 'dart:math';

import 'package:fitvoice/features/quick_workout/quick_workout_planner.dart';
import 'package:flutter_test/flutter_test.dart';

QuickExercise _ex(String id, {String equipment = 'bodyweight', String? muscle}) =>
    QuickExercise(id: id, equipment: equipment, muscleGroups: {muscle ?? id});

void main() {
  final pool = [
    for (var i = 0; i < 8; i++) _ex('b$i'),
    _ex('band', equipment: 'band'),
    _ex('dumbbell', equipment: 'dumbbell'),
  ];

  test('never runs longer than the time asked for', () {
    for (final minutes in [5, 10, 15, 20, 30, 45]) {
      final plan = QuickWorkoutPlanner.plan(pool: pool, minutes: minutes);
      final sets = plan.fold(0, (sum, e) => sum + e.sets);
      final seconds = QuickWorkoutPlanner.prepareSeconds +
          sets * QuickWorkoutPlanner.workSeconds +
          (sets - 1) * QuickWorkoutPlanner.restSeconds;
      expect(seconds, lessThanOrEqualTo(minutes * 60));
      expect(seconds, greaterThan(minutes * 60 - 60)); // and not much shorter
    }
  });

  test('only uses equipment the user owns', () {
    Set<String> ids(Set<String> equipment) => {
          for (final e in QuickWorkoutPlanner.plan(
            pool: pool,
            minutes: 60,
            equipment: equipment,
          ))
            e.id,
        };
    expect(ids(const {}), isNot(contains('band')));
    expect(ids(const {'band'}), contains('band'));
    expect(ids(const {'band'}), isNot(contains('dumbbell')));
  });

  test('leaves out hidden exercises', () {
    final plan = QuickWorkoutPlanner.plan(
      pool: pool,
      minutes: 60,
      hidden: const {'b0', 'b1'},
    );
    expect(plan.map((e) => e.id), isNot(contains('b0')));
    expect(plan.map((e) => e.id), isNot(contains('b1')));
  });

  test('prefers exercises that were not in the last workout', () {
    final plan = QuickWorkoutPlanner.plan(
      pool: pool,
      minutes: 5, // five sets
      recent: const {'b0', 'b1', 'b2'},
      random: Random(1),
    );
    expect({for (final e in plan) e.id}, {'b3', 'b4', 'b5', 'b6', 'b7'});
  });

  test('alternates muscle groups when it can', () {
    final plan = QuickWorkoutPlanner.plan(
      pool: [
        _ex('a', muscle: 'legs'),
        _ex('b', muscle: 'legs'),
        _ex('c', muscle: 'chest'),
      ],
      minutes: 10,
    );
    expect(plan[1].id, 'c');
  });

  test('returns nothing when no exercise qualifies', () {
    expect(QuickWorkoutPlanner.plan(pool: const [], minutes: 10), isEmpty);
  });
}
