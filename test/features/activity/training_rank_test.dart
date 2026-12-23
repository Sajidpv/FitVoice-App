import 'package:fitvoice/features/activity/domain/training_rank.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 12, 23, 12); // a Wednesday
  DateTime ago(int n, [int hour = 8]) => DateTime(2026, 12, 23 - n, hour);
  TrainingRank build(
    List<DateTime> workouts, {
    List<({DateTime at, Set<String> muscles})> sets = const [],
    int Function(DateTime)? planned,
  }) =>
      TrainingRank.build(
        today: today,
        workouts: workouts,
        sets: sets,
        planned: planned ?? (_) => 3,
      );
  List<({DateTime at, Set<String> muscles})> chest(int n, DateTime at) =>
      [for (var i = 0; i < n; i++) (at: at, muscles: {'chest'})];

  test('nobody starts below Starter', () {
    final r = build([]);
    expect(r.rank, Rank.starter);
    expect(r.rankIsNew, isFalse);
    expect(r.toNext, 0);
    expect(r.history, hasLength(1));
  });

  test('a third workout in a day brings nothing', () {
    expect(build([ago(0, 7), ago(0, 12)]).points, 20);
    final r = build([ago(0, 7), ago(0, 12), ago(0, 18)]);
    expect(r.points, 20 + 0);
    expect(r.lastPoints, 0);
  });

  test('a week on plan brings a bonus, judged by its own number', () {
    // Monday to Wednesday of this week.
    final r = build([ago(2), ago(1), ago(0)]);
    expect(r.points, 55);
    expect(r.lastPoints, 35);
    expect(r.rank, Rank.mover);
    expect(r.rankIsNew, isTrue);
    expect(build([ago(2), ago(1), ago(0)], planned: (_) => 4).points, 30);
  });

  test('ten sets are a good week, more is not better', () {
    expect(build([], sets: chest(5, ago(0))).muscles[BodyPart.chest], .5);
    expect(build([], sets: chest(40, ago(0))).muscles[BodyPart.chest], 1);
    expect(build([], sets: chest(5, ago(0))).muscles[BodyPart.legs], 0);
  });

  test('four weeks off cost nothing, then the level falls', () {
    // The sets are in the week n weeks ago; this week is not over.
    double after(int weeks) => build([], sets: chest(10, ago(7 * weeks)))
        .muscles[BodyPart.chest]!;
    expect(after(5), 1);
    expect(after(6), closeTo(.95, 1e-9));
    expect(after(8), lessThan(.9));
  });

  test('levels and growth agree at their borders', () {
    expect(MuscleLevel.of(3.9), MuscleLevel.started);
    expect(MuscleLevel.of(4), MuscleLevel.building);
    expect(TrainingRank.growth(0), 0);
    expect(TrainingRank.growth(10), .6);
    expect(TrainingRank.growth(500), 1);
  });
}
