import 'step_analysis.dart';

class DaySummary {
  const DaySummary({
    required this.day,
    this.steps = 0,
    this.briskMinutes = 0,
    this.workoutMinutes = 0,
    this.walkMinutes = 0,
    this.workouts = 0,
  });

  final DateTime day;
  final int steps;

  /// From the step sensor, outside workouts.
  final int briskMinutes;
  final int workoutMinutes;

  /// Walks the user tracked. The sensor sees most of the same minutes, so
  /// the larger of the two counts, not their sum.
  final int walkMinutes;
  final int workouts;

  int get activeMinutes =>
      workoutMinutes +
      (briskMinutes > walkMinutes ? briskMinutes : walkMinutes);
}

class WeightEntry {
  const WeightEntry(this.at, this.kg);
  final DateTime at;
  final double kg;
}

/// Everything the Progress screen shows, worked out from the last weeks.
class ProgressSummary {
  const ProgressSummary({
    required this.today,
    required this.thisWeek,
    required this.lastWeek,
    required this.insights,
  });

  /// Adults are advised to get at least this much moderate activity a week.
  static const weeklyMinutes = 150;

  final DaySummary today;

  /// Monday to Sunday; days still to come are empty.
  final List<DaySummary> thisWeek;
  final List<DaySummary> lastWeek;
  final List<String> insights;

  int get weekMinutes => _minutes(thisWeek);
  int get weekSteps => _steps(thisWeek);
  int get weekWorkouts => _workouts(thisWeek);

  static int _minutes(List<DaySummary> days) =>
      days.fold(0, (sum, d) => sum + d.activeMinutes);
  static int _steps(List<DaySummary> days) =>
      days.fold(0, (sum, d) => sum + d.steps);
  static int _workouts(List<DaySummary> days) =>
      days.fold(0, (sum, d) => sum + d.workouts);

  /// [days] by [StepAnalysis.dayKey]; missing days had nothing recorded.
  static ProgressSummary build({
    required DateTime now,
    required Map<String, DaySummary> days,
    int? plannedWorkouts,
    List<WeightEntry> weights = const [],
    List<Duration> sleep = const [],
  }) {
    final today = DateTime(now.year, now.month, now.day);
    DateTime plus(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);
    DaySummary on(DateTime d) =>
        days[StepAnalysis.dayKey(d)] ?? DaySummary(day: d);
    final monday = plus(today, 1 - today.weekday);
    List<DaySummary> week(int offset) =>
        [for (var i = 0; i < 7; i++) on(plus(monday, offset * 7 + i))];
    final thisWeek = week(0);
    final lastWeek = week(-1);
    final left = 7 - today.weekday;

    final insights = <String>[];

    final minutes = _minutes(thisWeek);
    if (minutes >= weeklyMinutes) {
      insights.add(
        'You have reached $weeklyMinutes active minutes this week, the amount '
        'advised for health.',
      );
    } else if (minutes > 0 || _minutes(lastWeek) > 0) {
      final missing = weeklyMinutes - minutes;
      final perDay = (missing / (left + 1) / 5).ceil() * 5;
      insights.add(
        '$missing more active minutes reach the weekly $weeklyMinutes. '
        '${left == 0 ? 'Today is the last day of the week.' : 'That is about $perDay minutes a day until Sunday.'}',
      );
    }

    if (plannedWorkouts != null) {
      final done = _workouts(thisWeek);
      if (done >= plannedWorkouts) {
        insights.add(
          'All $plannedWorkouts planned workouts are done this week.',
        );
      } else if (plannedWorkouts - done >
          left + (on(today).workouts > 0 ? 0 : 1)) {
        insights.add(
          'You planned $plannedWorkouts workouts this week and have done '
          '$done. If that keeps happening, set fewer days in your profile.',
        );
      }
    }

    // Compare the same days of both weeks, so Monday is not judged against
    // a full week. Today is left out because it is not over.
    final full = today.weekday - 1;
    final now7 = _steps(thisWeek.sublist(0, full));
    final then7 = _steps(lastWeek.sublist(0, full));
    if (full >= 2 && now7 > 0 && then7 > 0) {
      final change = ((now7 - then7) / then7 * 100).round();
      if (change.abs() >= 10) {
        insights.add(
          'You are walking ${change.abs()}% ${change > 0 ? 'more' : 'less'} '
          'than at this point last week.',
        );
      }
    }

    // Needs a few weeks before a pattern means anything.
    final byWeekday = <int, List<int>>{};
    for (var i = 1; i <= 28; i++) {
      final d = on(plus(today, -i));
      if (d.steps > 0) (byWeekday[d.day.weekday] ??= []).add(d.steps);
    }
    if (byWeekday.length == 7 && byWeekday.values.every((v) => v.length >= 2)) {
      double average(int day) =>
          byWeekday[day]!.reduce((a, b) => a + b) / byWeekday[day]!.length;
      final order = [1, 2, 3, 4, 5, 6, 7]
        ..sort((a, b) => average(a).compareTo(average(b)));
      if (average(order.last) >= average(order.first) * 1.3) {
        insights.add(
          '${_dayNames[order.last - 1]} is usually your most active day and '
          '${_dayNames[order.first - 1]} the quietest.',
        );
      }
    }

    var streak = 0;
    for (var w = _workouts(thisWeek) > 0 ? 0 : -1;; w--) {
      if (_workouts(week(w)) == 0) break;
      streak++;
    }
    if (streak >= 2) insights.add('$streak weeks in a row with a workout.');

    if (sleep.length >= 3) {
      final average =
          sleep.fold(0, (sum, d) => sum + d.inMinutes) ~/ sleep.length;
      insights.add(
        'You slept about ${hours(Duration(minutes: average))} a night this '
        'week.${average < 7 * 60 ? ' Adults are advised to get 7 or more.' : ''}',
      );
    }

    final recent = [
      for (final w in weights)
        if (now.difference(w.at).inDays <= 42) w,
    ]..sort((a, b) => a.at.compareTo(b.at));
    if (recent.length >= 2) {
      final span = recent.last.at.difference(recent.first.at).inDays;
      if (span >= 14) {
        insights.add(
          'Your weight went from ${_kg(recent.first.kg)} to '
          '${_kg(recent.last.kg)} kg in ${(span / 7).round()} weeks.',
        );
      }
    }

    return ProgressSummary(
      today: on(today),
      thisWeek: thisWeek,
      lastWeek: lastWeek,
      insights: insights,
    );
  }

  static String hours(Duration d) {
    final minutes = d.inMinutes % 60;
    return '${d.inHours} h${minutes == 0 ? '' : ' $minutes min'}';
  }

  static String _kg(double v) =>
      v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

  static const _dayNames = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
}
