import '../profile/domain/user_profile.dart';

class FoodHabit {
  const FoodHabit(this.id, this.title);

  /// Stored, so never change one that has shipped.
  final String id;
  final String title;
}

/// A few daily eating habits that suit the profile, and a drinking goal.
///
/// Habits rather than calories: a phone can only guess calories, and the
/// habits are what the guidelines for these conditions have in common
/// (WHO healthy diet: 400 g of fruit and vegetables, under 5 g of salt,
/// little free sugar). General guidance, not a prescribed diet.
abstract final class FoodGuide {
  static const vegetables = FoodHabit('vegetables', 'Vegetables at two meals');
  static const fruit = FoodHabit('fruit', 'Whole fruit, not juice');
  static const noSugar = FoodHabit('no_sugary_drinks', 'No sugary drinks');
  static const noAlcohol = FoodHabit('no_alcohol', 'No alcohol');
  static const halfPlate =
      FoodHabit('half_plate', 'Half my plate vegetables at lunch');
  static const noSalt =
      FoodHabit('no_added_salt', 'No salt added at the table, no pickles');
  static const noFried = FoodHabit('no_fried', 'Nothing deep-fried');
  static const pulses = FoodHabit('pulses', 'Dal, beans or nuts');
  static const threeMeals = FoodHabit('three_meals', 'Three proper meals');
  static const protein =
      FoodHabit('protein', 'Dal, egg, fish, meat or milk at each meal');

  static const all = [
    vegetables,
    fruit,
    noSugar,
    noAlcohol,
    halfPlate,
    noSalt,
    noFried,
    pulses,
    threeMeals,
    protein,
  ];

  static List<FoodHabit> habits(UserProfile? profile) {
    final c = profile?.conditions ?? const <HealthCondition>{};
    // For someone underweight, only habits that add food.
    if ((profile?.bmi ?? 99) < ExerciseSafety.lowBmi) {
      return const [threeMeals, protein, fruit, vegetables];
    }
    final chosen = <FoodHabit>{
      if (c.contains(HealthCondition.fattyLiver)) ...[noSugar, noAlcohol],
      if (c.contains(HealthCondition.bloodPressure)) noSalt,
      if (c.contains(HealthCondition.cholesterol)) ...[noFried, pulses],
      if (c.contains(HealthCondition.diabetes) ||
          c.contains(HealthCondition.pcos)) ...[noSugar, halfPlate],
      vegetables,
      fruit,
      noSugar,
      if (profile != null &&
          (profile.goals.contains(FitnessGoal.muscle) ||
              profile.goals.contains(FitnessGoal.strength)))
        protein,
    };
    if (chosen.contains(halfPlate)) chosen.remove(vegetables);
    return chosen.take(6).toList();
  }

  /// Drinks for a day in millilitres: the European reference intake (2 litres
  /// for women, 2.5 for men) less the fifth that comes from food. Null with a
  /// heart condition, where a doctor may limit fluids.
  static int? waterGoal(UserProfile? profile) {
    if (profile?.conditions.contains(HealthCondition.heart) ?? false) {
      return null;
    }
    return profile?.sex == Sex.male ? 2000 : 1600;
  }
}
