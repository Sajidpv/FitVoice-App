import 'dart:math';

/// The parts of the body the map shows.
enum BodyPart {
  shoulders('Shoulders', {'shoulders'}),
  chest('Chest', {'chest'}),
  arms('Arms', {'triceps', 'biceps'}),
  core('Core', {'core'}),
  back('Back', {'back'}),
  glutes('Glutes and hips', {'glutes', 'hips'}),
  legs('Legs', {'quads', 'hamstrings', 'legs', 'calves'});

  const BodyPart(this.label, this.muscles);
  final String label;

  /// The names the catalog uses.
  final Set<String> muscles;
}

/// How long a part of the body has been trained well.
enum MuscleLevel {
  fresh('Not yet', 0),
  started('Started', 1),
  building('Building', 4),
  solid('Solid', 10),
  strong('Strong', 20),
  peak('Peak', 36);

  const MuscleLevel(this.label, this.weeks);
  final String label;

  /// Good weeks needed.
  final int weeks;

  static MuscleLevel of(double weeks) =>
      values.lastWhere((l) => weeks >= l.weeks);

  MuscleLevel? get next =>
      index + 1 < values.length ? values[index + 1] : null;
}

enum Rank {
  starter('Starter', 0),
  mover('Mover', 50),
  regular('Regular', 150),
  steady('Steady', 400),
  strong('Strong', 900),
  athlete('Athlete', 1800),
  master('Master', 3500),
  legend('Legend', 6000);

  const Rank(this.label, this.points);
  final String label;
  final int points;

  static Rank of(int points) => values.lastWhere((r) => points >= r.points);

  Rank? get next => index + 1 < values.length ? values[index + 1] : null;
}

/// Rank from finished workouts and weeks on plan; muscle levels from the
/// strength sets logged. An account of training done, not a measurement of
/// the body. Pure.
class TrainingRank {
  const TrainingRank({
    required this.points,
    required this.workoutsCounted,
    required this.weeksOnPlan,
    required this.lastPoints,
    required this.history,
  });

  static const perWorkout = 10;
  static const perWeekOnPlan = 25;

  /// More in one day brings no more points: rest is part of the plan.
  static const workoutsADay = 2;

  /// Sets a week that count as a full good week for one part of the body.
  static const fullWeek = 10;

  /// Whole weeks without a set before a level starts to fall.
  static const keeps = 4;

  final int points;
  final int workoutsCounted;
  final int weeksOnPlan;

  /// What the latest workout brought: nothing for a third in one day.
  final int lastPoints;

  /// Good weeks for each part of the body, week by week, oldest first. The
  /// last one is now. Never empty.
  final List<Map<BodyPart, double>> history;

  Rank get rank => Rank.of(points);

  /// The latest workout led to this rank.
  bool get rankIsNew => Rank.of(points - lastPoints) != rank;
  Map<BodyPart, double> get muscles => history.last;

  /// The way from this rank to the next, 0 to 1.
  double get toNext {
    final next = rank.next;
    if (next == null) return 1;
    return (points - rank.points) / (next.points - rank.points);
  }

  /// 0 to 1 for the drawing, moving evenly from level to level.
  static double growth(double weeks) {
    final level = MuscleLevel.of(weeks);
    final next = level.next;
    final part =
        next == null ? 0 : (weeks - level.weeks) / (next.weeks - level.weeks);
    return min(1, (level.index + part) / (MuscleLevel.values.length - 1));
  }

  /// [workouts] are the days of finished workouts, a day twice for two.
  /// [sets] are strength sets only. [planned] is how many workouts the plan
  /// asked for in the week that begins on a Monday.
  static TrainingRank build({
    required DateTime today,
    required List<DateTime> workouts,
    required List<({DateTime at, Set<String> muscles})> sets,
    required int Function(DateTime monday) planned,
  }) {
    DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);
    DateTime monday(DateTime d) =>
        DateTime(d.year, d.month, d.day + 1 - d.weekday);

    ({int points, int counted, int weeks}) count(Iterable<DateTime> workouts) {
    final byDay = <DateTime, int>{};
    for (final w in workouts) {
      byDay.update(day(w), (n) => min(n + 1, workoutsADay), ifAbsent: () => 1);
    }
    final byWeek = <DateTime, int>{};
    for (final MapEntry(:key, :value) in byDay.entries) {
      byWeek.update(monday(key), (n) => n + value, ifAbsent: () => value);
    }
    final counted = byDay.values.fold(0, (a, b) => a + b);
    final weeks =
        byWeek.entries
        .where((w) => w.value >= max(1, planned(w.key)))
        .length;
      return (
        points: counted * perWorkout + weeks * perWeekOnPlan,
        counted: counted,
        weeks: weeks,
      );
    }

    final all = [...workouts]..sort();
    final total = count(all);
    final before = count(all.take(max(0, all.length - 1)));

    final setsByWeek = <DateTime, Map<BodyPart, int>>{};
    for (final s in sets) {
      final week = setsByWeek.putIfAbsent(monday(s.at), () => {});
      for (final part in BodyPart.values) {
        if (part.muscles.any(s.muscles.contains)) {
          week.update(part, (n) => n + 1, ifAbsent: () => 1);
        }
      }
    }
    final level = {for (final p in BodyPart.values) p: 0.0};
    final idle = {for (final p in BodyPart.values) p: 0};
    final history = [Map.of(level)];
    if (setsByWeek.isNotEmpty) {
      final last = monday(today);
      var week = setsByWeek.keys.reduce((a, b) => a.isBefore(b) ? a : b);
      while (!week.isAfter(last)) {
        for (final p in BodyPart.values) {
          final n = setsByWeek[week]?[p] ?? 0;
          if (n > 0) {
            idle[p] = 0;
            level[p] = level[p]! + min(1, n / fullWeek);
          } else if (week != last) {
            idle[p] = idle[p]! + 1;
            if (idle[p]! > keeps) level[p] = level[p]! * .95;
          }
        }
        history.add(Map.of(level));
        week = DateTime(week.year, week.month, week.day + 7);
      }
    }
    return TrainingRank(
      points: total.points,
      workoutsCounted: total.counted,
      weeksOnPlan: total.weeks,
      lastPoints: total.points - before.points,
      history: history,
    );
  }
}
