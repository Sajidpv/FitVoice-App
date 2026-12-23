import 'package:fitvoice/features/food/food_guide.dart';
import 'package:fitvoice/features/profile/domain/user_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const base = UserProfile(
    sex: Sex.male,
    birthYear: 1990,
    heightCm: 170,
    weightKg: 75,
  );

  test('habits follow the health condition', () {
    List<FoodHabit> forCondition(HealthCondition c) =>
        FoodGuide.habits(base.copyWith(conditions: {c}));
    expect(
      forCondition(HealthCondition.fattyLiver),
      containsAll([FoodGuide.noSugar, FoodGuide.noAlcohol]),
    );
    expect(
      forCondition(HealthCondition.bloodPressure),
      contains(FoodGuide.noSalt),
    );
    expect(forCondition(HealthCondition.diabetes), contains(FoodGuide.halfPlate));
    expect(FoodGuide.habits(null), isNotEmpty);
  });

  test('someone underweight is only asked to eat more, never less', () {
    final habits = FoodGuide.habits(
      base.copyWith(weightKg: 48, conditions: {HealthCondition.fattyLiver}),
    );
    expect(habits.any((h) => h.title.startsWith(RegExp('No|Nothing'))), isFalse);
  });

  test('no drinking goal with a heart condition', () {
    expect(FoodGuide.waterGoal(base), 2000);
    expect(FoodGuide.waterGoal(base.copyWith(sex: Sex.female)), 1600);
    expect(
      FoodGuide.waterGoal(base.copyWith(conditions: {HealthCondition.heart})),
      isNull,
    );
  });

  test('habit ids are unique', () {
    expect({for (final h in FoodGuide.all) h.id}, hasLength(FoodGuide.all.length));
  });
}
