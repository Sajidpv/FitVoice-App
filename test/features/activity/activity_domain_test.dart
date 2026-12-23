import 'package:fitvoice/features/activity/domain/daily_todos.dart';
import 'package:fitvoice/features/activity/domain/progress_summary.dart';
import 'package:fitvoice/features/activity/domain/step_analysis.dart';
import 'package:fitvoice/features/activity/domain/tracked_walk.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final start = DateTime(2026, 12, 23, 7);
  List<StepMinute> walk(int from, int minutes, int cadence) => [
        for (var i = from; i < from + minutes; i++)
          (at: start.add(Duration(minutes: i)), steps: cadence),
      ];

  group('steps', () {
    test('a walk is found, across a short stop but not a long one', () {
      final found = StepAnalysis.findWalks([
        ...walk(0, 8, 105),
        ...walk(10, 8, 105),
        ...walk(40, 9, 105),
      ]);
      expect(found, hasLength(1));
      expect(found.single.to.difference(found.single.from).inMinutes, 18);
      expect(found.single.steps, 16 * 105);
      expect(found.single.isRun, isFalse);
    });

    test('a run is told from a walk, and pottering is neither', () {
      expect(StepAnalysis.findWalks(walk(0, 15, 160)).single.isRun, isTrue);
      expect(StepAnalysis.findWalks(walk(0, 40, 30)), isEmpty);
    });

    test('minutes inside a workout are not counted twice', () {
      final workout = (
        from: start,
        to: start.add(const Duration(minutes: 10)),
      );
      final minutes = walk(0, 25, 110);
      expect(StepAnalysis.briskMinutes(minutes), 25);
      expect(StepAnalysis.briskMinutes(minutes, workouts: [workout]), 15);
      expect(
        StepAnalysis.findWalks(minutes, ignore: [workout]).single.from,
        workout.to,
      );
    });
  });

  group('a tracked walk', () {
    DateTime at(int minutes) => start.add(Duration(minutes: minutes));

    test('leaves out time and steps while paused', () {
      var w = TrackedWalk.start(at(0), isRun: false)
          .counted(5000)
          .counted(5900)
          .pause(at(10))
          .counted(6000);
      expect(w.elapsed(at(30)).inMinutes, 10);
      w = w.resume(at(30)).counted(6100);
      expect(w.steps, 1000);
      expect(w.elapsed(at(35)).inMinutes, 15);
    });

    test('survives the app closing and the phone restarting', () {
      final saved = TrackedWalk.start(at(0), isRun: true).counted(9000).encode();
      final w = TrackedWalk.decode(saved)!.counted(9500).counted(200);
      expect(w.steps, 700);
      expect(w.isRun, isTrue);
      expect(w.elapsed(at(12)).inMinutes, 12);
      expect(TrackedWalk.decode(''), isNull);
      expect(TrackedWalk.decode('{broken'), isNull);
    });
  });

  group('progress', () {
    // A Thursday.
    final now = DateTime(2026, 12, 24, 12);
    Map<String, DaySummary> days(
      Iterable<int> back, {
      int Function(int back)? steps,
      int minutes = 0,
      int workouts = 0,
    }) =>
        {
          for (final b in back)
            StepAnalysis.dayKey(DateTime(2026, 12, 24 - b)): DaySummary(
              day: DateTime(2026, 12, 24 - b),
              steps: steps?.call(b) ?? 0,
              briskMinutes: minutes,
              workouts: workouts,
            ),
        };

    test('says how much is left of the week', () {
      final s = ProgressSummary.build(now: now, days: days([0, 1, 2], minutes: 20));
      expect(s.weekMinutes, 60);
      expect(s.thisWeek.first.day.weekday, DateTime.monday);
      // 90 minutes over Thursday to Sunday, rounded up to fives.
      expect(s.insights.first, contains('90 more active minutes'));
      expect(s.insights.first, contains('about 25 minutes a day'));
    });

    test('compares the same days of both weeks, without today', () {
      final s = ProgressSummary.build(
        now: now,
        days: days(
          List.generate(11, (i) => i),
          steps: (b) => b == 0 ? 100 : (b <= 3 ? 6000 : 5000),
        ),
      );
      expect(s.insights.join(), contains('20% more'));
    });

    test('finds the strongest weekday only with enough weeks', () {
      int steps(int b) =>
          DateTime(2026, 12, 24 - b).weekday == DateTime.sunday ? 9000 : 4000;
      final month = List.generate(29, (i) => i);
      expect(
        ProgressSummary.build(now: now, days: days(month, steps: steps))
            .insights
            .join(),
        contains('Sunday is usually your most active day'),
      );
      expect(
        ProgressSummary.build(now: now, days: days(month.take(8), steps: steps))
            .insights
            .join(),
        isNot(contains('usually')),
      );
    });

    test('an empty app has nothing to claim', () {
      expect(ProgressSummary.build(now: now, days: {}).insights, isEmpty);
    });

    test('tracked and sensed minutes of one walk count once', () {
      final d = DaySummary(day: now, briskMinutes: 28, walkMinutes: 30, workoutMinutes: 20);
      expect(d.activeMinutes, 50);
    });

    test('weight is stated, not judged', () {
      final s = ProgressSummary.build(
        now: now,
        days: {},
        weights: [
          WeightEntry(now.subtract(const Duration(days: 28)), 88),
          WeightEntry(now, 86.5),
        ],
      );
      expect(
        s.insights.single,
        'Your weight went from 88 to 86.5 kg in 4 weeks.',
      );
    });
  });

  test('to-dos follow what really happened', () {
    List<TodoItem> list({int workoutsToday = 0, int week = 0, int steps = 0}) =>
        dailyTodos(
          today: '2026-12-24',
          hasPlan: true,
          plannedWorkouts: 3,
          workoutsThisWeek: week,
          workoutsToday: workoutsToday,
          countsSteps: true,
          steps: steps,
          stepGoal: 7000,
          weightDue: false,
          weightLoggedToday: false,
          own: const [
            OwnTodo(id: 'a', title: 'Water', daily: true, doneOn: '2026-12-23'),
            OwnTodo(id: 'b', title: 'Shoes', daily: false, doneOn: '2026-12-23'),
            OwnTodo(id: 'c', title: 'Call', daily: false, doneOn: '2026-12-24'),
          ],
        );
    expect(
      [for (final t in list(steps: 6000)) (t.title, t.done)],
      [
        ('Do today’s workout', false),
        ('Walk 1000 more steps', false),
        ('Water', false), // back again today
        ('Call', true), // yesterday's finished one-off is gone
      ],
    );
    expect(list(workoutsToday: 1, week: 1).first.done, isTrue);
    expect(
      list(week: 3).any((t) => t.kind == TodoKind.workout),
      isFalse,
      reason: 'the week is complete, so rest',
    );
  });
}
