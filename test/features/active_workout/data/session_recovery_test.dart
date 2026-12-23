import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fitvoice/core/services/clock_service.dart';
import 'package:fitvoice/core/database/app_database.dart';
import 'package:fitvoice/core/database/tables.dart' as ddb;
import 'package:fitvoice/core/settings/workout_preferences_store.dart';
import 'package:fitvoice/features/active_workout/data/session_recovery.dart';
import 'package:fitvoice/features/active_workout/domain/entities/active_exercise.dart';
import 'package:fitvoice/features/active_workout/domain/entities/exercise_prescription.dart';
import 'package:fitvoice/features/active_workout/domain/services/resume_recovery.dart';
import 'package:flutter_test/flutter_test.dart';

ActiveExercise _ex(String id, int sets, {String? item}) => ActiveExercise(
      exerciseId: id,
      planItemId: item,
      name: id,
      scheme: SchemeType.reps,
      sets: sets,
    );

void main() {
  group('computeResumePosition', () {
    final exercises = [_ex('e1', 3), _ex('e2', 2)];

    test('no logs resumes at the very first set', () {
      final pos = computeResumePosition(exercises: exercises, loggedSets: const []);
      expect(pos!.exerciseIndex, 0);
      expect(pos.setIndex, 0);
    });

    test('mid-exercise resumes at the next set', () {
      final pos = computeResumePosition(exercises: exercises, loggedSets: const [
        LoggedSetRef(exerciseId: 'e1', setIndex: 0),
        LoggedSetRef(exerciseId: 'e1', setIndex: 1),
      ]);
      expect(pos!.exerciseIndex, 0);
      expect(pos.setIndex, 2);
    });

    test('finished exercise moves to the next one', () {
      final pos = computeResumePosition(exercises: exercises, loggedSets: const [
        LoggedSetRef(exerciseId: 'e1', setIndex: 0),
        LoggedSetRef(exerciseId: 'e1', setIndex: 1),
        LoggedSetRef(exerciseId: 'e1', setIndex: 2),
        LoggedSetRef(exerciseId: 'e2', setIndex: 0),
      ]);
      expect(pos!.exerciseIndex, 1);
      expect(pos.setIndex, 1);
    });

    test('all sets logged means nothing to resume', () {
      final pos = computeResumePosition(exercises: exercises, loggedSets: [
        for (var i = 0; i < 3; i++) LoggedSetRef(exerciseId: 'e1', setIndex: i),
        for (var i = 0; i < 2; i++) LoggedSetRef(exerciseId: 'e2', setIndex: i),
      ]);
      expect(pos, isNull);
    });

    test('repeated exercise is disambiguated by planItemId', () {
      final twice = [_ex('e1', 1, item: 'a'), _ex('e1', 1, item: 'b')];
      final pos = computeResumePosition(exercises: twice, loggedSets: const [
        LoggedSetRef(exerciseId: 'e1', setIndex: 0, planItemId: 'a'),
      ]);
      // First slot done; resume the second slot, not back at the first.
      expect(pos!.exerciseIndex, 1);
      expect(pos.setIndex, 0);
    });
  });

  group('SessionResumerImpl over drift', () {
    late AppDatabase db;
    late SessionResumerImpl resumer;
    final startedAt = DateTime(2024, 1, 5, 7, 30);

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      resumer = SessionResumerImpl(db, WorkoutSessionLoaderImpl(db, WorkoutPreferencesStore(db), ClockService()));

      await db.exercisesDao.upsertAll([
        for (final id in ['e1', 'e2'])
          ExercisesCompanion.insert(
            id: id,
            name: id,
            muscleGroupsJson: '[]',
            equipment: 'none',
            difficulty: 'beginner',
            instructions: '',
            updatedAt: startedAt,
          ),
      ]);
      await db.plansDao.upsertPlans([
        PlansCompanion.insert(
          id: 'P',
          name: 'Day A',
          level: 'beginner',
          goal: 'strength',
          daysPerWeek: 3,
          updatedAt: startedAt,
        ),
      ]);
      await db.plansDao.upsertPlanItems([
        PlanItemsCompanion.insert(
          id: 'i1',
          planId: 'P',
          dayIndex: 0,
          orderIndex: 0,
          exerciseId: 'e1',
          schemeType: ddb.SchemeType.reps,
          updatedAt: startedAt,
          sets: const Value(3),
          reps: const Value(10),
        ),
        PlanItemsCompanion.insert(
          id: 'i2',
          planId: 'P',
          dayIndex: 0,
          orderIndex: 1,
          exerciseId: 'e2',
          schemeType: ddb.SchemeType.time,
          updatedAt: startedAt,
          sets: const Value(2),
          workSeconds: const Value(60),
        ),
      ]);
      await db.sessionsDao.insertSession(
        WorkoutSessionsCompanion.insert(
          id: 'S',
          startedAt: startedAt,
          status: ddb.SessionStatus.inProgress,
          updatedAt: startedAt,
          planId: const Value('P'),
        ),
      );
      // Two of e1's three sets logged before the app was killed.
      for (var i = 0; i < 2; i++) {
        await db.sessionsDao.insertSetLog(
          SetLogsCompanion.insert(
            id: 'log-$i',
            sessionId: 'S',
            exerciseId: 'e1',
            setIndex: i,
            completedAt: startedAt.add(Duration(minutes: i)),
            updatedAt: startedAt,
            planItemId: const Value('i1'),
            reps: const Value(10),
            weight: const Value(50),
          ),
        );
      }
    });

    tearDown(() async => db.close());

    test('restores the session, position, and progress', () async {
      final r = await resumer.findResumable();
      expect(r, isNotNull);
      expect(r!.sessionId, 'S');
      expect(r.startedAt, startedAt);
      expect(r.exercises.map((e) => e.exerciseId), ['e1', 'e2']);
      expect(r.position.exerciseIndex, 0);
      expect(r.position.setIndex, 2);
      expect(r.loggedSets, 2);
      expect(r.volume, 1000); // 2 × (10 reps × 50)
    });

    test('returns null once every set is logged', () async {
      // Log e1 set 2 and both of e2 → workout complete.
      await db.sessionsDao.insertSetLog(SetLogsCompanion.insert(
        id: 'log-2', sessionId: 'S', exerciseId: 'e1', setIndex: 2,
        completedAt: startedAt, updatedAt: startedAt,
        planItemId: const Value('i1'), reps: const Value(10), weight: const Value(50),
      ));
      for (var i = 0; i < 2; i++) {
        await db.sessionsDao.insertSetLog(SetLogsCompanion.insert(
          id: 'e2-$i', sessionId: 'S', exerciseId: 'e2', setIndex: i,
          completedAt: startedAt, updatedAt: startedAt,
          planItemId: const Value('i2'), durationSeconds: const Value(60),
        ));
      }
      expect(await resumer.findResumable(), isNull);
    });
  });
}
