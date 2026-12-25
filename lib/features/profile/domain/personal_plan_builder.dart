import 'dart:math';

import '../../../core/catalog/exercise_trait.dart';
import '../../active_workout/domain/entities/exercise_prescription.dart'
    show SchemeType;
import 'user_profile.dart';

class PlanCandidate {
  const PlanCandidate({
    required this.id,
    required this.equipment,
    required this.traits,
  });

  final String id;
  final String equipment;
  final ExerciseTraits traits;
}

class PlannedMove {
  const PlannedMove({
    required this.exerciseId,
    required this.scheme,
    required this.sets,
    required this.restSeconds,
    this.reps,
    this.workSeconds,
  });

  final String exerciseId;
  final SchemeType scheme;
  final int sets;
  final int restSeconds;
  final int? reps;
  final int? workSeconds;

  /// Same estimate as the plan preview: three seconds a rep.
  int get seconds =>
      sets * ((reps == null ? workSeconds! : reps! * 3) + restSeconds);
}

class PersonalPlan {
  const PersonalPlan({required this.days, required this.reasons});

  final List<List<PlannedMove>> days;

  /// Why the plan looks the way it does, in plain sentences.
  final List<String> reasons;
}

/// Turns a profile into a weekly plan. Pure, so what it promises (nothing a
/// condition rules out, the right length, equipment you own) is tested.
///
/// The rules follow published guidance rather than anything clinical: steady
/// aerobic work plus strength for liver, blood sugar, cholesterol and PCOS;
/// no long holds or sprints with high blood pressure; no loaded bending with
/// knee or back pain. With a condition that needs a doctor, only once the
/// doctor agreed, and then gently and within [ExerciseSafety]'s lists. It
/// never replaces medical advice.
abstract final class PersonalPlanBuilder {
  static const bodyweight = 'bodyweight';

  /// Fewer different exercises than this in a day is no plan: better none
  /// than one filled up with unsuitable ones.
  static const fewest = 2;
  static const _easySeconds = 40;
  /// What undoes a day of each kind, chosen first when it suits.
  static const _against = {
    Workday.sitting: _afterSitting,
    Workday.driving: _afterSitting,
    Workday.standing: {
      'ex-calfstretch-0001',
      'ex-hamstretch-0001',
      'ex-legswall-0001',
      'ex-bridge-0001',
    },
    Workday.physical: {
      'ex-birddog-0001',
      'ex-deadbug-0001',
      'ex-childpose-0001',
      'ex-catcow-0001',
      'ex-hamstretch-0001',
    },
  };
  static const _afterSitting = {
    'ex-chestopen-0001',
    'ex-hipflexor-0001',
    'ex-squeeze-0001',
    'ex-bridge-0001',
    'ex-wallangel-0001',
  };

  static const stationKinds = {'treadmill', 'bike', 'rower'};

  static const _steady = {
    HealthCondition.fattyLiver,
    HealthCondition.diabetes,
    HealthCondition.cholesterol,
    HealthCondition.pcos,
    HealthCondition.bloodPressure,
  };

  /// Null when a doctor should decide first, or too few suitable exercises
  /// are left; [UserProfile.askDoctorFirst] tells which.
  static PersonalPlan? build({
    required UserProfile profile,
    required List<PlanCandidate> pool,
    required int year,
    Set<String> equipment = const {},
    Set<String> hidden = const {},
  }) {
    if (profile.askDoctorFirst) return null;

    final avoid = ExerciseSafety.avoid(profile, year);
    final usable = [
      for (final c in pool)
        if (!hidden.contains(c.id) &&
            (c.equipment == bodyweight || equipment.contains(c.equipment)) &&
            ExerciseSafety.levelFits(c.id, c.traits, profile) &&
            ExerciseSafety.allows(c.id, c.traits, profile, year))
          c,
    ];
    // Minutes on a machine warm up; half a minute on one is no use between
    // sets.
    final stations = [
      for (final c in usable)
        if (stationKinds.contains(c.equipment)) c,
    ];
    usable.removeWhere(stations.contains);
    final used = <String, int>{};
    final against = _against[profile.workday] ?? const <String>{};

    PlanCandidate? pick(MoveKind kind, Set<String> today, {bool strength = false}) {
      PlanCandidate? best;
      var bestScore = 0;
      for (final c in usable) {
        if (c.traits.kind != kind || today.contains(c.id)) continue;
        final score = -10 * (used[c.id] ?? 0) +
            (against.contains(c.id) ? 4 : 0) +
            2 * c.traits.level +
            (strength && c.equipment != bodyweight ? 5 : 0);
        if (best == null || score > bestScore) {
          best = c;
          bestScore = score;
        }
      }
      if (best != null) {
        used[best.id] = (used[best.id] ?? 0) + 1;
        today.add(best.id);
      }
      return best;
    }

    final age = profile.ageIn(year);
    final adult = age == null || age >= ExerciseSafety.adultAge;
    final older = age != null && age >= ExerciseSafety.olderAge;
    final pregnant = profile.conditions.contains(HealthCondition.pregnancy);
    final birth = profile.aroundBirth;
    // Cleared by a doctor, so gentle whatever level was chosen.
    final cautious = profile.conditions.any((c) => c.needsDoctor);
    // BMI rules do not apply around a birth.
    final bmi = adult && !birth ? profile.bmi : null;
    final heavier = bmi != null && bmi >= ExerciseSafety.highBmi;
    final bloodPressure =
        profile.conditions.contains(HealthCondition.bloodPressure);

    final reasons = <String>[];
    final goals = {...profile.goals};
    if (goals.contains(FitnessGoal.weightLoss) && birth) {
      goals
        ..remove(FitnessGoal.weightLoss)
        ..add(FitnessGoal.generalFitness);
      reasons.add(
        pregnant
            ? 'Pregnancy is not a time to lose weight, so this plan builds '
                'all-round fitness instead.'
            : 'Soon after a birth the aim is to recover, not to lose weight, '
                'so this plan builds all-round fitness instead.',
      );
    }
    if (goals.contains(FitnessGoal.weightLoss)) {
      if (bmi != null && bmi < ExerciseSafety.lowBmi) {
        goals
          ..remove(FitnessGoal.weightLoss)
          ..add(FitnessGoal.strength);
        reasons.add(
          'Your weight is already low for your height, so this plan builds '
          'strength instead of aiming for weight loss.',
        );
      } else if (!adult) {
        goals
          ..remove(FitnessGoal.weightLoss)
          ..add(FitnessGoal.generalFitness);
        reasons.add(
          'Weight loss plans are for adults, so this one builds all-round '
          'fitness.',
        );
      }
    }

    final needsSteady = profile.conditions.any(_steady.contains);
    final strength = goals.contains(FitnessGoal.strength);
    final lifting = strength || goals.contains(FitnessGoal.muscle);
    final wantsSteady = goals.contains(FitnessGoal.weightLoss) ||
        goals.contains(FitnessGoal.endurance);
    final stretching = goals.contains(FitnessGoal.flexibility);
    final pelvic = goals.contains(FitnessGoal.pelvicFloor);
    // None of the balance practice is on the lists around a birth.
    final balance = !birth && (older || goals.contains(FitnessGoal.balance));
    final kinds = _kinds(
      sex: profile.sex,
      lifting: lifting,
      steady: needsSteady || wantsSteady,
      balance: balance,
      seated: profile.workday?.isSeated ?? false,
    );

    final gentle = heavier || older || bloodPressure || cautious;
    final (work, baseRest) = switch (profile.level) {
      FitnessLevel.beginner => (30, 30),
      FitnessLevel.intermediate => (40, 20),
      FitnessLevel.advanced => (45, 15),
    };
    final rest = baseRest + (gentle ? 10 : 0);
    final both = strength && goals.contains(FitnessGoal.muscle);
    final reps = switch (profile.level) {
      _ when cautious || bloodPressure || older || !strength => 12,
      // Between the few heavy reps for strength and the more for muscle.
      _ when both || profile.level == FitnessLevel.beginner => 10,
      _ => 8,
    };
    final liftRest = cautious ? 90 : (strength ? 75 : 60);
    // Fewer planned sets means more different exercises in the same time.
    final plannedSets = !cautious && lifting && profile.minutes >= 30 ? 3 : 2;
    // Two sets at most when a doctor had to agree.
    final maxRounds = cautious ? 2 : 6;

    final days = <List<PlannedMove>>[];
    for (var d = 0; d < min(profile.daysPerWeek, 4); d++) {
      final today = <String>{};
      final easyCount = profile.minutes < 15 ? 1 : (gentle ? 3 : 2);
      List<PlannedMove> easy(MoveKind kind, [int extra = 0]) => [
            for (var i = 0; i < easyCount + extra; i++)
              if (pick(kind, today) case final c?)
                PlannedMove(
                  exerciseId: c.id,
                  scheme: SchemeType.time,
                  sets: 1,
                  workSeconds: _easySeconds,
                  restSeconds: 0,
                ),
          ];

      final warmUp = [
        if (stations.isNotEmpty && profile.minutes >= 30)
          PlannedMove(
            exerciseId: stations[d % stations.length].id,
            scheme: SchemeType.time,
            sets: 1,
            workSeconds: 300,
            restSeconds: 30,
          )
        else
          ...easy(MoveKind.warmUp),
      ];
      // Asked for by name only: Kegels do not suit everybody.
      final squeezes = [
        if (pelvic)
          for (var i = 0; i < (profile.minutes < 20 ? 1 : 2); i++)
            if (pick(MoveKind.pelvic, today) case final c?)
              PlannedMove(
                exerciseId: c.id,
                scheme: SchemeType.time,
                sets: 1,
                workSeconds: 60,
                restSeconds: 10,
              ),
      ];
      final coolDown = [
        ...squeezes,
        ...easy(
          MoveKind.coolDown,
          stretching ? (profile.minutes < 20 ? 1 : 3) : 0,
        ),
      ];
      var left = profile.minutes * 60 -
          [...warmUp, ...coolDown].fold<int>(0, (sum, m) => sum + m.seconds);

      final chosen = <({PlanCandidate move, bool lift})>[];
      var missed = 0;
      // Longer workouts go round the list again with different exercises.
      for (var i = 0; left > 0 && missed < kinds.length && i < 40; i++) {
        final kind = kinds[(i + d) % kinds.length];
        final lift = lifting &&
            kind != MoveKind.cardio &&
            kind != MoveKind.core &&
            kind != MoveKind.balance;
        final c = pick(kind, today, strength: lift);
        if (c == null) {
          missed++;
          continue;
        }
        missed = 0;
        chosen.add((move: c, lift: lift));
        left -= plannedSets * (lift ? reps * 3 + liftRest : work + rest);
      }
      if (chosen.length < fewest) return null;

      // Hand out sets round by round until the time is used.
      left = profile.minutes * 60 -
          [...warmUp, ...coolDown].fold<int>(0, (sum, m) => sum + m.seconds);
      final sets = List.filled(chosen.length, 0);
      var round = 0;
      while (round < maxRounds) {
        var added = false;
        for (var i = 0; i < chosen.length; i++) {
          final cost = chosen[i].lift ? reps * 3 + liftRest : work + rest;
          if (left < cost ~/ 2) continue;
          sets[i]++;
          left -= cost;
          added = true;
        }
        if (!added) break;
        round++;
      }

      days.add([
        ...warmUp,
        for (var i = 0; i < chosen.length; i++)
          if (sets[i] > 0)
            chosen[i].lift
                ? PlannedMove(
                    exerciseId: chosen[i].move.id,
                    scheme: SchemeType.reps,
                    sets: sets[i],
                    reps: reps,
                    restSeconds: liftRest,
                  )
                : PlannedMove(
                    exerciseId: chosen[i].move.id,
                    scheme: SchemeType.time,
                    sets: sets[i],
                    workSeconds: work,
                    restSeconds: rest,
                  ),
        ...coolDown,
      ]);
    }

    if (needsSteady) {
      reasons.add(
        'Steady movement and strength together, which is what guidelines '
        'advise for ${_names(profile.conditions.where(_steady.contains))}. '
        'Add walks to reach 150 active minutes a week.',
      );
    }
    const skipped = {
      ExerciseTrait.impact: 'jumping',
      ExerciseTrait.intense: 'sprints',
      ExerciseTrait.hold: 'long holds',
      ExerciseTrait.kneeLoad: 'deep knee bends',
      ExerciseTrait.backLoad: 'loaded bending',
    };
    final byReason = <String, List<String>>{};
    for (final MapEntry(:key, :value) in avoid.entries) {
      // Said below in full, list and all.
      if (birth && (value.contains('pregnant') || value.contains('birth'))) {
        continue;
      }
      (byReason[value] ??= []).add(skipped[key] ?? key.name);
    }
    if (pregnant) {
      reasons.add(
        'Nothing lying on your back or front, and no jumping, sit-ups, long '
        'holds or balance practice, because you are pregnant.',
      );
    } else if (birth) {
      reasons.add(
        'No jumping, sit-ups or planks, because you gave birth recently.',
      );
    }
    if (cautious) {
      reasons.add(
        'Easy exercises only, 12 reps and two sets each, with longer rests. '
        'Keep to a pace where you can talk but not sing.',
      );
    }
    if (birth && goals.contains(FitnessGoal.balance)) {
      reasons.add('No balance practice for now.');
    }
    for (final MapEntry(:key, :value) in byReason.entries) {
      reasons.add('No ${_join(value, 'or')}, because $key.');
    }
    if (gentle && !cautious) reasons.add('Longer rests and a longer warm-up.');
    if (balance) {
      reasons.add('Balance practice in every workout.');
    }
    if (lifting && wantsSteady) {
      reasons.add('Strength and steady movement in turn, for both your goals.');
    }
    if (both && !cautious) {
      reasons.add('Ten reps a set, between what suits strength and muscle.');
    }
    switch (profile.workday) {
      case Workday.sitting || Workday.driving:
        reasons.add(
          'You sit most of the day, so there is more for your back and hips, '
          'and stretches for your chest and the front of your hips.',
        );
      case Workday.standing:
        reasons.add(
          'You stand most of the day, so the end is for tired calves and legs.',
        );
      case Workday.physical:
        reasons.add(
          'Your work is heavy already, so this protects your back and loosens '
          'you up.',
        );
      case Workday.mixed || null:
        break;
    }
    if (stretching) reasons.add('More stretches at the end.');
    if (pelvic) {
      reasons.add(
        'Pelvic floor work in every workout. Do ten more squeezes at two other '
        'times of the day, and ask first if you have pelvic pain.',
      );
    }
    if (profile.sex == Sex.female && !needsSteady) {
      reasons.add('Extra work for glutes and hips.');
    } else if (profile.sex == Sex.male && !needsSteady) {
      reasons.add('Extra work for chest, back and shoulders.');
    }
    for (final c in HealthCondition.values) {
      if (!c.needsDoctor || !profile.conditions.contains(c)) continue;
      final signs = c.stopSigns;
      reasons.add(
        'Stop and get medical help at once with any of these: '
        '${_join([
          for (final s in signs) s[0].toLowerCase() + s.substring(1),
        ], 'or')}.',
      );
    }
    return PersonalPlan(days: days, reasons: reasons);
  }

  static List<MoveKind> _kinds({
    required Sex sex,
    required bool lifting,
    required bool steady,
    required bool balance,
    required bool seated,
  }) =>
      [
        if (balance) MoveKind.balance,
        if (steady) ...[
          MoveKind.cardio,
          MoveKind.legs,
          MoveKind.push,
          MoveKind.cardio,
          MoveKind.hinge,
          MoveKind.pull,
          MoveKind.core,
        ] else ...[
          MoveKind.legs,
          MoveKind.push,
          if (!lifting) MoveKind.cardio,
          MoveKind.hinge,
          MoveKind.pull,
          if (seated) MoveKind.pull,
          if (sex == Sex.female) MoveKind.hinge,
          if (sex == Sex.male) MoveKind.push,
          MoveKind.core,
        ],
      ];

  static String _names(Iterable<HealthCondition> conditions) => _join(
        [
          for (final c in conditions)
            c == HealthCondition.pcos ? c.label : c.label.toLowerCase(),
        ],
        'and',
      );

  static String _join(List<String> words, String last) => words.length < 2
      ? words.join()
      : '${words.sublist(0, words.length - 1).join(', ')} $last ${words.last}';
}
