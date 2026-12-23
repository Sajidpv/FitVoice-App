import 'package:fitvoice/features/activity/domain/progress_stats.dart';
import 'package:fitvoice/features/activity/domain/progress_summary.dart';
import 'package:fitvoice/features/activity/domain/step_analysis.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 12, 23, 12); // a Wednesday
  DateTime ago(int n) => DateTime(2026, 12, 23 - n, 8);
  Map<String, DaySummary> on(Map<int, int> minutesByDaysAgo) => {
        for (final MapEntry(:key, :value) in minutesByDaysAgo.entries)
          StepAnalysis.dayKey(ago(key)): DaySummary(
            day: DateTime(2026, 12, 23 - key),
            workoutMinutes: value,
            workouts: 1,
          ),
      };
  const exercises = {
    'squat': (name: 'Squat', muscles: {'quads', 'glutes'}),
    'curl': (name: 'Curl', muscles: {'biceps'}),
  };
  ProgressStats build(
    Map<int, int> days, {
    List<DoneSet> sets = const [],
    ProgressRange range = ProgressRange.month,
  }) =>
      ProgressStats.build(
        today: today,
        range: range,
        days: on(days),
        sets: sets,
        exercises: exercises,
      );

  test('nothing recorded says nothing and does not fail', () {
    for (final range in ProgressRange.values) {
      final s = build({}, range: range);
      expect(s.isEmpty, isTrue);
      expect(s.insights, isEmpty);
      expect(s.before, isNull);
      expect(s.weekStreak, 0);
      expect(s.nextMilestone, 1);
    }
  });

  test('the range includes today and compares with the time before', () {
    // 27 days ago is the first day of four weeks; 28 belongs to the earlier.
    final s = build({0: 30, 27: 20, 28: 100, 55: 10, 56: 500});
    expect(s.now.minutes, 50);
    expect(s.now.workouts, 2);
    expect(s.before!.minutes, 110);
    expect(s.bars.map((b) => b.minutes), [20, 0, 0, 30]);
    expect(s.insights.first, contains('55% less'));
    expect(s.isEmpty, isFalse);
    expect(s.allWorkouts, 5);
    expect(s.nextMilestone, 10);
  });

  test('bars cover the whole range without gaps', () {
    expect(build({}, range: ProgressRange.quarter).bars, hasLength(12));
    expect(build({}, range: ProgressRange.year).bars, hasLength(13));
  });

  test('a streak survives the week that is still running', () {
    // Weeks before this one, whose Monday is two days ago.
    final s = build({3: 20, 10: 20, 17: 20, 40: 20});
    expect(s.weekStreak, 3);
    expect(s.longestStreak, 3);
    expect(build({0: 20, 3: 20}).weekStreak, 2);
  });

  test('the heaviest set is the best, then reps; time is none', () {
    final s = build({
      0: 20,
    }, sets: [
      DoneSet(exerciseId: 'curl', at: ago(40), reps: 12, kg: 8),
      DoneSet(exerciseId: 'curl', at: ago(20), reps: 8, kg: 10),
      DoneSet(exerciseId: 'curl', at: ago(2), reps: 8, kg: 10),
      DoneSet(exerciseId: 'squat', at: ago(1), seconds: 40),
    ]);
    expect(s.bests.single.what, '10 kg for 8 reps');
    expect(s.bests.single.at, ago(20));
    expect(s.bests.single.recent, isFalse);
  });

  test('counts sets by muscle and names what is missing', () {
    final s = build({
      0: 20,
    }, sets: [
      for (var i = 0; i < 30; i++)
        DoneSet(exerciseId: 'squat', at: ago(i % 5), seconds: 40),
    ]);
    expect(s.muscles.first.$2, 30);
    expect(s.muscles.map((m) => m.$1), isNot(contains('Pelvic floor')));
    expect(s.insights.join(), contains('Nothing for'));
  });
}
