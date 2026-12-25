import 'package:fitvoice/core/catalog/exercise_traits.dart';
import 'package:fitvoice/features/profile/domain/personal_plan_builder.dart';
import 'package:fitvoice/features/profile/domain/user_profile.dart';
import 'package:flutter_test/flutter_test.dart';

/// Also run in a browser, where numbers work differently (no dart:io here):
/// flutter test --platform chrome test/features/profile/personal_plan_web_test.dart
void main() {
  final pool = [
    for (final MapEntry(key: id, value: traits) in exerciseTraits.entries)
      PlanCandidate(
        id: id,
        equipment: PersonalPlanBuilder.bodyweight,
        traits: traits,
      ),
  ];

  for (final level in FitnessLevel.values) {
    for (final goal in FitnessGoal.values) {
      test('${level.name} with goal ${goal.name} gets a plan', () {
        final plan = PersonalPlanBuilder.build(
          profile: UserProfile(
            birthYear: 1990,
            heightCm: 170,
            weightKg: 68,
            level: level,
            goals: {goal},
          ),
          pool: pool,
          year: 2026,
        );
        expect(plan, isNotNull);
        expect(plan!.days, hasLength(3));
        for (final day in plan.days) {
          expect(day.length, greaterThan(PersonalPlanBuilder.fewest));
        }
      });
    }
  }
}
