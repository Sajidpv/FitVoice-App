import 'dart:convert';

import 'package:equatable/equatable.dart';

import '../../../core/catalog/exercise_trait.dart';

enum Sex { female, male, unspecified }

enum FitnessLevel { beginner, intermediate, advanced }

enum FitnessGoal {
  generalFitness,
  weightLoss,
  strength,
  muscle,
  endurance,
  flexibility,
  balance,
  pelvicFloor,
}

enum HealthCondition {
  fattyLiver('Fatty liver'),
  diabetes('Type 2 diabetes'),
  bloodPressure('High blood pressure'),
  cholesterol('High cholesterol'),
  pcos('PCOS'),
  kneePain('Knee pain or arthritis'),
  backPain('Back pain'),

  /// These need a doctor to agree first. Until then there is no plan; once
  /// they have, the plan keeps to [ExerciseSafety]'s stricter rules.
  heart('Heart condition, chest pain or fainting', needsDoctor: true),

  /// Saved by name, so profiles from before the split stay pregnant.
  pregnancy('Pregnant', needsDoctor: true),
  postpartum('Gave birth recently', needsDoctor: true);

  const HealthCondition(this.label, {this.needsDoctor = false});

  final String label;

  /// No plan until a doctor (or midwife) has said the person can exercise.
  final bool needsDoctor;

  /// The box under a ticked condition that [needsDoctor].
  String get clearanceLabel => this == heart
      ? 'My doctor said I can exercise'
      : 'My doctor or midwife said I can exercise';

  /// Said on Today while waiting for the doctor.
  String get toldUs => switch (this) {
        heart => 'You told us you have a heart condition, chest pain or '
            'fainting.',
        pregnancy => 'You told us you are pregnant.',
        postpartum => 'You told us you gave birth recently.',
        _ => 'You told us about your ${label.toLowerCase()}.',
      };

  /// When to stop at once and get medical help. Empty for conditions that do
  /// not need a doctor first.
  List<String> get stopSigns => switch (this) {
        pregnancy => const [
            'Bleeding or fluid from the vagina',
            'Chest pain',
            'Dizziness or breathlessness that does not go away with rest',
            'Regular painful contractions',
            'Calf pain or swelling',
          ],
        postpartum => const [
            'Heavy or new bleeding',
            'Fever',
            'A painful or red wound',
            'Chest pain',
            'Trouble breathing',
            'A painful swollen calf',
            'Heaviness or bulging in the pelvis',
          ],
        heart => const [
            'Chest pain',
            'Feeling faint',
            'Unusual breathlessness',
            'A racing or uneven heartbeat',
          ],
        _ => const [],
      };
}

/// What most days ask of the body. One tap, where hours of sitting would be a
/// guess.
enum Workday {
  mixed('A bit of everything', null),
  sitting('Mostly sitting, like office or IT work', 'desk'),
  driving('Driving', 'driver'),
  standing('On my feet, like a shop or hospital', 'standing'),
  physical('Heavy physical work', 'labour');

  const Workday(this.label, this.planGoal);
  final String label;

  /// The goal of the ready-made plans for it.
  final String? planGoal;

  bool get isSeated => this == sitting || this == driving;
}

/// What the user told us about themselves. Kept on the phone and never
/// synced: it holds health information.
class UserProfile extends Equatable {
  const UserProfile({
    this.sex = Sex.unspecified,
    this.birthYear,
    this.heightCm,
    this.weightKg,
    this.level = FitnessLevel.beginner,
    this.goals = const {FitnessGoal.generalFitness},
    this.daysPerWeek = 3,
    this.minutes = 20,
    this.conditions = const {},
    this.cleared = const {},
    this.workday,
  });

  static UserProfile? decode(String? raw) {
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final conditions = {
        for (final name in json['conditions'] as List)
          HealthCondition.values.byName(name as String),
      };
      return UserProfile(
        sex: Sex.values.byName(json['sex'] as String),
        birthYear: json['birthYear'] as int?,
        heightCm: (json['heightCm'] as num?)?.toDouble(),
        weightKg: (json['weightKg'] as num?)?.toDouble(),
        level: FitnessLevel.values.byName(json['level'] as String),
        goals: {
          // Older profiles have a single goal.
          for (final name in json['goals'] as List? ?? [json['goal']])
            FitnessGoal.values.byName(name as String),
        },
        daysPerWeek: json['daysPerWeek'] as int,
        minutes: json['minutes'] as int,
        conditions: conditions,
        // Missing in profiles saved before 0.4.5: nobody was cleared.
        cleared: {
          for (final name in json['cleared'] as List? ?? const [])
            if (HealthCondition.values.asNameMap()[name] case final c?
                when conditions.contains(c) && c.needsDoctor)
              c,
        },
        workday: Workday.values.asNameMap()[json['workday']],
      );
    } catch (_) {
      return null; // unreadable: ask again
    }
  }

  static const minutesChoices = [10, 15, 20, 30, 45];

  final Sex sex;
  final int? birthYear;
  final double? heightCm;
  final double? weightKg;
  final FitnessLevel level;
  /// Never empty.
  final Set<FitnessGoal> goals;
  final int daysPerWeek;
  final int minutes;
  final Set<HealthCondition> conditions;

  /// The conditions a doctor has said are no bar to exercise. Only ever
  /// ticked by the user, and only for ticked conditions that need a doctor.
  final Set<HealthCondition> cleared;

  /// Null until it was asked.
  final Workday? workday;

  int? ageIn(int year) => birthYear == null ? null : year - birthYear!;

  double? get bmi {
    final height = heightCm;
    final weight = weightKg;
    if (height == null || weight == null || height <= 0) return null;
    return weight / ((height / 100) * (height / 100));
  }

  /// Conditions that need a doctor's yes which has not been given.
  List<HealthCondition> get waitingForDoctor => [
        for (final c in HealthCondition.values)
          if (c.needsDoctor && conditions.contains(c) && !cleared.contains(c)) c,
      ];

  /// No plan and no quick workout until this is false.
  bool get askDoctorFirst => waitingForDoctor.isNotEmpty;

  /// Pregnant or recently gave birth: weight and BMI say little then.
  bool get aroundBirth =>
      conditions.contains(HealthCondition.pregnancy) ||
      conditions.contains(HealthCondition.postpartum);

  UserProfile copyWith({
    Sex? sex,
    int? birthYear,
    double? heightCm,
    double? weightKg,
    FitnessLevel? level,
    Set<FitnessGoal>? goals,
    int? daysPerWeek,
    int? minutes,
    Set<HealthCondition>? conditions,
    Set<HealthCondition>? cleared,
    Workday? workday,
  }) {
    final nextConditions = conditions ?? this.conditions;
    return UserProfile(
        sex: sex ?? this.sex,
        birthYear: birthYear ?? this.birthYear,
        heightCm: heightCm ?? this.heightCm,
        weightKg: weightKg ?? this.weightKg,
        level: level ?? this.level,
        goals: goals ?? this.goals,
        daysPerWeek: daysPerWeek ?? this.daysPerWeek,
        minutes: minutes ?? this.minutes,
        conditions: nextConditions,
        // Unticking a condition takes its clearance with it.
        cleared: {
          for (final c in cleared ?? this.cleared)
            if (c.needsDoctor && nextConditions.contains(c)) c,
        },
        workday: workday ?? this.workday,
      );
  }

  String encode() => jsonEncode({
        'sex': sex.name,
        'birthYear': birthYear,
        'heightCm': heightCm,
        'weightKg': weightKg,
        'level': level.name,
        'goals': [for (final g in goals) g.name],
        'daysPerWeek': daysPerWeek,
        'minutes': minutes,
        'conditions': [for (final c in conditions) c.name],
        'cleared': [for (final c in cleared) c.name],
        'workday': workday?.name,
      });

  @override
  List<Object?> get props => [
        sex,
        birthYear,
        heightCm,
        weightKg,
        level,
        goals,
        daysPerWeek,
        minutes,
        conditions,
        cleared,
        workday,
      ];
}

/// Where the profile is kept.
abstract final class ProfileKeys {
  static const profile = 'user.profile';
}

/// The one place that says which exercises a person should leave out.
/// Plans, quick workouts, swaps, easier days and the preview all ask here.
///
/// The pregnancy and postpartum lists follow the NHS guidance on exercise in
/// pregnancy, the ACSM "Exercise is Medicine" pregnancy flyer and the 2025
/// Canadian postpartum guideline. A clinician must review them before a
/// public release.
abstract final class ExerciseSafety {
  static const olderAge = 60;
  static const adultAge = 18;
  static const highBmi = 30.0;
  static const lowBmi = 18.5;

  /// Nothing lying on the back or front, no jumping, long holds, sit-ups or
  /// balance practice, at every stage of a pregnancy. A list, not traits:
  /// traits do not say whether somebody lies on their back.
  static const pregnancyMoves = {
    'ex-march-0001',
    'ex-steptouch-0001',
    'ex-boxing-0001',
    'ex-seatedmarch-0001',
    'ex-treadmill-0001',
    'ex-bike-0001',
    'ex-sitstand-0001',
    'ex-squat-0001',
    'ex-calfraise-0001',
    'ex-legext-0001',
    'ex-legcurl-0001',
    'ex-sideleg-0001',
    'ex-clam-0001',
    'ex-kickback-0001',
    'ex-donkeykick-0001',
    'ex-wallpush-0001',
    'ex-inclinepush-0001',
    'ex-chestpress-0001',
    'ex-shoulderpress-0001',
    'ex-lateral-0001',
    'ex-bandpress-0001',
    'ex-pushdown-0001',
    'ex-squeeze-0001',
    'ex-wallangel-0001',
    'ex-supportedrow-0001',
    'ex-curl-0001',
    'ex-bandrow-0001',
    'ex-bandapart-0001',
    'ex-cablerow-0001',
    'ex-latpulldown-0001',
    'ex-birddog-0001',
    'ex-kegelquick-0001',
    'ex-armcircle-0001',
    'ex-hipcircle-0001',
    'ex-easymarch-0001',
    'ex-sidebend-0001',
    'ex-calfstretch-0001',
    'ex-chestopen-0001',
    'ex-slowbreath-0001',
    'ex-hamstretch-0001',
    'ex-necktilt-0001',
    'ex-catcow-0001',
  };

  /// After a birth lying on the back is fine again; still no jumping,
  /// sit-ups or planks.
  static const postpartumMoves = {
    ...pregnancyMoves,
    'ex-bellybreath-0001',
    'ex-kegelhold-0001',
    'ex-pelvictilt-0001',
    'ex-heelslide-0001',
    'ex-toetap-0001',
    'ex-bridge-0001',
    'ex-childpose-0001',
  };

  static const _lists = {
    HealthCondition.pregnancy: pregnancyMoves,
    HealthCondition.postpartum: postpartumMoves,
  };

  static const _because = {
    HealthCondition.pregnancy: 'you are pregnant',
    HealthCondition.postpartum: 'you gave birth recently',
    HealthCondition.heart: 'of your heart',
  };

  /// The only exercises allowed, or null when any may do. With several
  /// conditions, only what every list allows.
  static Set<String>? allowed(UserProfile profile) {
    Set<String>? out;
    for (final MapEntry(:key, :value) in _lists.entries) {
      if (!profile.conditions.contains(key)) continue;
      out = out == null ? {...value} : out.intersection(value);
    }
    return out;
  }

  /// The hardest level a plan may hold. A condition that needs a doctor keeps
  /// it at 1, whatever level was chosen; the lists may go above it.
  static int maxLevel(UserProfile profile) =>
      profile.conditions.any((c) => c.needsDoctor)
          ? 1
          : profile.level.index + 1;

  /// Whether [id] is within [maxLevel], or on the list of [allowed].
  static bool levelFits(String id, ExerciseTraits traits, UserProfile profile) =>
      traits.level <= maxLevel(profile) ||
      (allowed(profile)?.contains(id) ?? false);

  /// Traits to avoid, each with the reason in the user's own terms.
  static Map<ExerciseTrait, String> avoid(UserProfile profile, int year) {
    final age = profile.ageIn(year);
    // Weight says little about a body that is carrying or has just carried a
    // baby.
    final bmi = (age != null && age < adultAge) || profile.aroundBirth
        ? null
        : profile.bmi;
    final conditions = profile.conditions;
    final birth = conditions.contains(HealthCondition.pregnancy)
        ? _because[HealthCondition.pregnancy]!
        : conditions.contains(HealthCondition.postpartum)
            ? _because[HealthCondition.postpartum]!
            : null;
    return {
      if (profile.level == FitnessLevel.beginner)
        ExerciseTrait.intense: 'you are starting out',
      if (bmi != null && bmi >= highBmi) ...{
        ExerciseTrait.impact: 'your weight puts extra load on your joints',
        ExerciseTrait.intense: 'your weight puts extra load on your joints',
      },
      if (age != null && age >= olderAge) ...{
        ExerciseTrait.impact: 'of your age',
        ExerciseTrait.intense: 'of your age',
      },
      if (conditions.contains(HealthCondition.bloodPressure)) ...{
        ExerciseTrait.hold: 'of your blood pressure',
        ExerciseTrait.intense: 'of your blood pressure',
      },
      if (conditions.contains(HealthCondition.backPain)) ...{
        ExerciseTrait.backLoad: 'of your back',
        ExerciseTrait.impact: 'of your back',
      },
      if (conditions.contains(HealthCondition.kneePain)) ...{
        ExerciseTrait.kneeLoad: 'of your knees',
        ExerciseTrait.impact: 'of your knees',
      },
      if (conditions.contains(HealthCondition.heart)) ...{
        ExerciseTrait.impact: _because[HealthCondition.heart]!,
        ExerciseTrait.intense: _because[HealthCondition.heart]!,
        ExerciseTrait.hold: _because[HealthCondition.heart]!,
      },
      if (birth != null) ...{
        ExerciseTrait.impact: birth,
        ExerciseTrait.intense: birth,
        ExerciseTrait.hold: birth,
      },
    };
  }

  /// Null when [id] is fine, otherwise why it may not suit. [traits] are the
  /// exercise's, null for one the catalog does not describe.
  static String? concern(
    String id,
    ExerciseTraits? traits,
    UserProfile profile,
    int year,
  ) {
    for (final MapEntry(:key, :value) in _lists.entries) {
      if (profile.conditions.contains(key) && !value.contains(id)) {
        return _because[key];
      }
    }
    if (traits == null) return null;
    for (final MapEntry(:key, :value) in avoid(profile, year).entries) {
      if (traits.traits.contains(key)) return value;
    }
    return null;
  }

  /// [concern] as a yes or no, for filters.
  static bool allows(
    String id,
    ExerciseTraits? traits,
    UserProfile profile,
    int year,
  ) =>
      concern(id, traits, profile, year) == null;
}
