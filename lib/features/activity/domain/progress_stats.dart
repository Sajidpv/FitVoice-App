import 'progress_summary.dart';
import 'step_analysis.dart';

/// How far back the longer view looks.
enum ProgressRange {
  month('4 weeks', 28),
  quarter('12 weeks', 84),
  year('A year', 364);

  const ProgressRange(this.label, this.days);
  final String label;

  /// Whole weeks, so that ranges compare fairly.
  final int days;
}

/// One set as it was logged.
class DoneSet {
  const DoneSet({
    required this.exerciseId,
    required this.at,
    this.reps,
    this.kg,
    this.seconds,
  });

  final String exerciseId;
  final DateTime at;
  final int? reps;
  final double? kg;
  final int? seconds;
}

/// The best somebody has done in one exercise.
class PersonalBest {
  const PersonalBest({
    required this.exerciseId,
    required this.name,
    required this.what,
    required this.at,
    required this.recent,
  });

  final String exerciseId;
  final String name;

  /// "12 kg for 8 reps".
  final String what;
  final DateTime at;

  /// Set in the last two weeks.
  final bool recent;
}

class ProgressTotals {
  const ProgressTotals({
    this.workouts = 0,
    this.minutes = 0,
    this.sets = 0,
    this.activeDays = 0,
  });

  final int workouts;
  final int minutes;
  final int sets;

  /// Days with at least ten active minutes.
  final int activeDays;
}

/// The longer view on the Progress screen. Pure.
class ProgressStats {
  const ProgressStats({
    required this.range,
    required this.now,
    required this.before,
    required this.bars,
    required this.muscles,
    required this.bests,
    required this.insights,
    required this.weekStreak,
    required this.longestStreak,
    required this.allWorkouts,
    this.isEmpty = false,
  });

  /// Nothing was ever recorded.
  final bool isEmpty;

  final ProgressRange range;
  final ProgressTotals now;

  /// The same length of time just before, or null if nothing was recorded.
  final ProgressTotals? before;

  /// Active minutes in each week, or in every four weeks for a year.
  final List<({DateTime from, int minutes})> bars;

  /// Sets for each muscle group, most first. Only groups worth training.
  final List<(String name, int sets)> muscles;
  final List<PersonalBest> bests;
  final List<String> insights;
  final int weekStreak;
  final int longestStreak;
  final int allWorkouts;

  static const milestones = [1, 5, 10, 25, 50, 100, 150, 200, 300, 500, 1000];

  int? get nextMilestone =>
      milestones.where((m) => m > allWorkouts).firstOrNull;
  int? get lastMilestone =>
      milestones.where((m) => m <= allWorkouts).lastOrNull;

  static const _groups = {
    'Legs': {'quads', 'hamstrings', 'legs', 'calves'},
    'Glutes and hips': {'glutes', 'hips'},
    'Chest': {'chest'},
    'Back': {'back'},
    'Shoulders': {'shoulders'},
    'Arms': {'triceps', 'biceps'},
    'Core': {'core'},
    'Pelvic floor': {'pelvic_floor'},
  };

  /// Nobody is told off for not training these.
  static const _optional = {'Pelvic floor', 'Arms'};

  static ProgressStats build({
    required DateTime today,
    required ProgressRange range,
    required Map<String, DaySummary> days,
    required List<DoneSet> sets,
    required Map<String, ({String name, Set<String> muscles})> exercises,
  }) {
    final start = DateTime(today.year, today.month, today.day);
    DateTime plus(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);
    DaySummary on(DateTime d) =>
        days[StepAnalysis.dayKey(d)] ?? DaySummary(day: d);

    // The range ends today and includes it.
    final first = plus(start, 1 - range.days);
    ProgressTotals totals(DateTime from) {
      final to = plus(from, range.days);
      var workouts = 0, minutes = 0, active = 0;
      for (var i = 0; i < range.days; i++) {
        final d = on(plus(from, i));
        workouts += d.workouts;
        minutes += d.activeMinutes;
        if (d.activeMinutes >= 10) active++;
      }
      return ProgressTotals(
        workouts: workouts,
        minutes: minutes,
        activeDays: active,
        sets: sets
            .where((s) => !s.at.isBefore(from) && s.at.isBefore(to))
            .length,
      );
    }

    final now = totals(first);
    final earlier = totals(plus(first, -range.days));
    final before =
        earlier.minutes == 0 && earlier.sets == 0 ? null : earlier;

    final step = range == ProgressRange.year ? 28 : 7;
    final bars = [
      for (var from = 0; from < range.days; from += step)
        (
          from: plus(first, from),
          minutes: [
            for (var i = 0; i < step; i++) on(plus(first, from + i)),
          ].fold(0, (sum, d) => sum + d.activeMinutes),
        ),
    ];

    final inRange = [for (final s in sets) if (!s.at.isBefore(first)) s];
    final byGroup = {for (final g in _groups.keys) g: 0};
    for (final s in inRange) {
      final muscles = exercises[s.exerciseId]?.muscles ?? const {};
      for (final MapEntry(:key, :value) in _groups.entries) {
        if (value.any(muscles.contains)) byGroup[key] = byGroup[key]! + 1;
      }
    }
    final muscles = [
      for (final MapEntry(:key, :value) in byGroup.entries)
        if (value > 0 || !_optional.contains(key)) (key, value),
    ]..sort((a, b) => b.$2.compareTo(a.$2));

    // Weeks from Monday; the running one counts once it has a workout.
    final monday = plus(start, 1 - start.weekday);
    bool trained(int week) => [
          for (var i = 0; i < 7; i++) on(plus(monday, 7 * week + i)),
        ].any((d) => d.workouts > 0);
    var streak = 0;
    for (var w = trained(0) ? 0 : -1; trained(w); w--) {
      streak++;
    }
    var longest = 0, run = 0, all = 0;
    for (final d in days.values) {
      all += d.workouts;
    }
    if (days.isNotEmpty) {
      final oldest = days.values
          .map((d) => d.day)
          .reduce((a, b) => a.isBefore(b) ? a : b);
      for (var w = -(start.difference(oldest).inDays ~/ 7) - 1; w <= 0; w++) {
        run = trained(w) ? run + 1 : 0;
        if (run > longest) longest = run;
      }
    }

    return ProgressStats(
      range: range,
      now: now,
      before: before,
      bars: bars,
      muscles: muscles,
      bests: _bests(sets, exercises, start),
      weekStreak: streak,
      longestStreak: longest,
      allWorkouts: all,
      isEmpty: sets.isEmpty && days.values.every((d) => d.activeMinutes == 0),
      insights: _insights(
        range: range,
        now: now,
        before: before,
        muscles: muscles,
        inRange: inRange,
        days: [for (var i = 0; i < range.days; i++) on(plus(first, i))],
      ),
    );
  }

  static List<PersonalBest> _bests(
    List<DoneSet> sets,
    Map<String, ({String name, Set<String> muscles})> exercises,
    DateTime today,
  ) {
    final best = <String, DoneSet>{};
    for (final s in sets) {
      if (!exercises.containsKey(s.exerciseId)) continue;
      final old = best[s.exerciseId];
      if (old == null || _better(s, old)) best[s.exerciseId] = s;
    }
    return [
      for (final MapEntry(key: id, value: s) in best.entries)
        if (_say(s) case final what?)
          PersonalBest(
            exerciseId: id,
            name: exercises[id]!.name,
            what: what,
            at: s.at,
            recent: today.difference(s.at).inDays < 14,
          ),
    ]..sort((a, b) => b.at.compareTo(a.at));
  }

  /// Heavier beats more reps, and reps beat time. The first to reach a mark
  /// keeps the date.
  static bool _better(DoneSet a, DoneSet b) {
    for (final (x, y) in [
      (a.kg ?? 0, b.kg ?? 0),
      (a.reps ?? 0, b.reps ?? 0),
      (a.reps == null ? a.seconds ?? 0 : 0, b.reps == null ? b.seconds ?? 0 : 0),
    ]) {
      if (x != y) return x > y;
    }
    return a.at.isBefore(b.at);
  }

  /// Timed sets follow the plan's clock, so they are no personal best.
  static String? _say(DoneSet s) {
    final reps = s.reps;
    if (reps == null || reps == 0) return null;
    final kg = s.kg ?? 0;
    final many = '$reps ${reps == 1 ? 'rep' : 'reps'}';
    if (kg == 0) return many;
    return '${kg == kg.roundToDouble() ? kg.round() : kg} kg for $many';
  }

  static List<String> _insights({
    required ProgressRange range,
    required ProgressTotals now,
    required ProgressTotals? before,
    required List<(String, int)> muscles,
    required List<DoneSet> inRange,
    required List<DaySummary> days,
  }) {
    final out = <String>[];
    final span = range.label.toLowerCase();

    if (before != null && before.minutes >= 60) {
      final change = ((now.minutes - before.minutes) / before.minutes * 100)
          .round();
      out.add(
        change.abs() < 10
            ? 'You are about as active as in the $span before.'
            : 'You were active ${change.abs()}% ${change > 0 ? 'more' : 'less'} '
                'than in the $span before.',
      );
    }

    final perWeek = now.minutes / (range.days / 7);
    if (perWeek >= 5 && perWeek < ProgressSummary.weeklyMinutes) {
      out.add(
        'That is ${perWeek.round()} active minutes a week on average. '
        '${ProgressSummary.weeklyMinutes} is what adults are advised to get, '
        'and every step towards it helps.',
      );
    } else if (perWeek >= 2 * ProgressSummary.weeklyMinutes) {
      out.add(
        'You average ${perWeek.round()} active minutes a week, twice what is '
        'advised. Keep a rest day or two.',
      );
    }

    // Balance between muscles, once there is enough to judge.
    if (inRange.length >= 30) {
      final must = [
        for (final m in muscles) if (!_optional.contains(m.$1)) m,
      ];
      final least = must.last, most = must.first;
      if (least.$2 * 5 < most.$2) {
        out.add(
          least.$2 == 0
              ? 'Nothing for ${least.$1.toLowerCase()} yet. Add an exercise '
                  'for it to stay balanced.'
              : '${least.$1} gets the least work: ${least.$2} sets against '
                  '${most.$2} for ${most.$1.toLowerCase()}.',
        );
      }
    }

    // When workouts happen, from the sets themselves.
    final sessions = {
      for (final s in inRange) (StepAnalysis.dayKey(s.at), s.at.hour ~/ 4): s.at,
    }.values.toList();
    if (sessions.length >= 8) {
      final parts = <String, int>{};
      for (final at in sessions) {
        final part = switch (at.hour) {
          >= 4 && < 12 => 'in the morning',
          >= 12 && < 17 => 'in the afternoon',
          _ => 'in the evening',
        };
        parts[part] = (parts[part] ?? 0) + 1;
      }
      final top = parts.entries.reduce((a, b) => a.value >= b.value ? a : b);
      if (top.value / sessions.length >= .6) {
        out.add(
          'You mostly work out ${top.key}. A workout time in Settings keeps '
          'that going.',
        );
      }
    }

    // Weekend against weekday, from days that are complete.
    final done = days.where((d) => d.activeMinutes > 0).length;
    if (done >= 12) {
      double average(Iterable<DaySummary> list) =>
          list.isEmpty
              ? 0
              : list.fold(0, (s, d) => s + d.activeMinutes) / list.length;
      final week = average(days.where((d) => d.day.weekday <= 5));
      final end = average(days.where((d) => d.day.weekday > 5));
      if (end > week * 1.6 && week > 0) {
        out.add('Weekends are far more active than your weekdays.');
      } else if (week > end * 1.6) {
        out.add('Weekends are quiet. A walk on Sunday would even it out.');
      }
    }
    return out;
  }
}
