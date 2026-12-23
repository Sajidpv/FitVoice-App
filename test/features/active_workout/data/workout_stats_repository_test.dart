import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fitvoice/core/database/app_database.dart';
import 'package:fitvoice/core/database/tables.dart';
import 'package:fitvoice/core/services/clock_service.dart';
import 'package:fitvoice/features/active_workout/data/repositories/workout_stats_repository_impl.dart';
import 'package:fitvoice/features/active_workout/domain/repositories/workout_stats_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late WorkoutStatsRepositoryImpl stats;

  // Prior session: Jan 1, 08:00–08:30.
  final priorStart = DateTime(2024, 1, 1, 8);
  final priorEnd = DateTime(2024, 1, 1, 8, 30);
  // Current session: Jan 3, 08:00–08:40 (starts after prior ended).
  final curStart = DateTime(2024, 1, 3, 8);
  final curEnd = DateTime(2024, 1, 3, 8, 40);

  Future<void> addSession(
    String id,
    DateTime start,
    DateTime end,
    List<({int setIndex, int reps, double weight})> sets,
  ) async {
    await db.sessionsDao.insertSession(
      WorkoutSessionsCompanion.insert(
        id: id,
        startedAt: start,
        status: SessionStatus.completed,
        updatedAt: end,
        endedAt: Value(end),
      ),
    );
    for (final s in sets) {
      await db.sessionsDao.insertSetLog(
        SetLogsCompanion.insert(
          id: '$id-${s.setIndex}',
          sessionId: id,
          exerciseId: 'e1',
          setIndex: s.setIndex,
          completedAt: start.add(Duration(minutes: s.setIndex)),
          updatedAt: start,
          reps: Value(s.reps),
          weight: Value(s.weight),
        ),
      );
    }
  }

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    stats = WorkoutStatsRepositoryImpl(db, ClockService());
    await db.exercisesDao.upsertAll([
      ExercisesCompanion.insert(
        id: 'e1',
        name: 'Bench Press',
        muscleGroupsJson: '[]',
        equipment: 'barbell',
        difficulty: 'intermediate',
        instructions: '',
        updatedAt: priorStart,
      ),
    ]);
    // Prior: maxWeight 55, maxReps 10, bestSetVolume 500, total 940.
    await addSession('prior', priorStart, priorEnd, [
      (setIndex: 0, reps: 10, weight: 50),
      (setIndex: 1, reps: 8, weight: 55),
    ]);
    // Current: maxWeight 60, maxReps 12, bestSetVolume 720, total 1320.
    await addSession('current', curStart, curEnd, [
      (setIndex: 0, reps: 12, weight: 60),
      (setIndex: 1, reps: 10, weight: 60),
    ]);
  });

  tearDown(() async => db.close());

  test('summarize computes duration, volume, and set count', () async {
    final summary = await stats.summarize('current');
    expect(summary.duration, const Duration(minutes: 40));
    expect(summary.totalVolume, 1320);
    expect(summary.totalSets, 2);
  });

  test('personalRecords beats the prior completed session', () async {
    final prs = await stats.personalRecords('current');
    PrAchievement byKind(PrKind k) => prs.firstWhere((p) => p.kind == k);

    expect(prs, hasLength(3));
    expect(byKind(PrKind.maxWeight).value, 60);
    expect(byKind(PrKind.maxWeight).previousBest, 55);
    expect(byKind(PrKind.maxReps).value, 12);
    expect(byKind(PrKind.maxReps).previousBest, 10);
    expect(byKind(PrKind.bestSetVolume).value, 720);
    expect(byKind(PrKind.bestSetVolume).previousBest, 500);
  });

  test('first session sets PRs with no previous best', () async {
    // "prior" has nothing completed before it.
    final prs = await stats.personalRecords('prior');
    expect(prs, hasLength(3));
    expect(prs.every((p) => p.previousBest == null), isTrue);
    expect(prs.firstWhere((p) => p.kind == PrKind.maxWeight).value, 55);
  });
}
