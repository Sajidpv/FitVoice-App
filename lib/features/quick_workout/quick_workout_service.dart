import 'dart:convert';

import 'package:injectable/injectable.dart';
import 'package:uuid/uuid.dart';

import '../../core/auth/auth_service.dart';
import '../../core/catalog/exercise_trait.dart';
import '../../core/catalog/exercise_traits.dart';
import '../../core/database/app_database.dart' as db;
import '../../core/database/tables.dart' show SessionStatus;
import '../../core/services/clock_service.dart';
import '../../core/settings/workout_preferences_store.dart';
import '../active_workout/domain/repositories/session_repository.dart';
import '../active_workout/domain/services/resume_recovery.dart';
import '../profile/domain/personal_plan_builder.dart';
import '../profile/domain/user_profile.dart';
import '../profile/profile_service.dart';
import '../workout_plans/domain/entities/plan.dart';
import '../workout_plans/domain/entities/plan_item.dart';
import '../workout_plans/domain/repositories/plan_repository.dart';
import 'quick_workout_planner.dart';

/// What came of asking for a quick workout.
enum QuickWorkoutResult {
  made,

  /// Nothing suits the person and their equipment.
  nothingFits,

  /// A condition needs a doctor's yes first: show the doctor card instead.
  askDoctorFirst;

  bool get isMade => this == made;
}

/// Turns "I have 15 minutes" into a workout ready to start.
@lazySingleton
class QuickWorkoutService {
  QuickWorkoutService(
    this._db,
    this._plans,
    this._sessions,
    this._resumer,
    this._preferences,
    this._auth,
    this._clock,
    this._profiles,
  );

  /// Reused each time, so quick workouts don't pile up under My plans.
  static const planId = 'quick-workout';

  final db.AppDatabase _db;
  final PlanRepository _plans;
  final SessionRepository _sessions;
  final SessionResumer _resumer;
  final WorkoutPreferencesStore _preferences;
  final AuthService _auth;
  final ClockService _clock;
  final ProfileService _profiles;

  /// Saves the workout under [planId], unless a doctor should agree first
  /// or no exercise qualifies.
  Future<QuickWorkoutResult> create(int minutes) async {
    final preferences = await _preferences.load();
    final profile = await _profiles.load();
    if (profile?.askDoctorFirst ?? false) {
      return QuickWorkoutResult.askDoctorFirst;
    }
    final exercises = await _db.exercisesDao.watchAll().first;
    final chosen = QuickWorkoutPlanner.plan(
      pool: [
        for (final e in exercises)
          if (!e.isPremium && _suits(e, profile))
            QuickExercise(
              id: e.id,
              equipment: e.equipment,
              muscleGroups:
                  (jsonDecode(e.muscleGroupsJson) as List).cast<String>().toSet(),
            ),
      ],
      minutes: minutes,
      equipment: preferences.equipment,
      hidden: preferences.hiddenExercises,
      recent: await _lastWorkoutExercises(),
    );
    return _save('$minutes-minute workout', [
      for (final e in chosen) (id: e.id, sets: e.sets),
    ]);
  }

  /// These exercises, in this order, as one workout: favourites and the
  /// like. Those the person should leave out are left out here too.
  Future<QuickWorkoutResult> createFrom(
    List<String> exercises,
    String name,
  ) async {
    final profile = await _profiles.load();
    if (profile?.askDoctorFirst ?? false) {
      return QuickWorkoutResult.askDoctorFirst;
    }
    final suitable = [
      for (final id in exercises)
        if (profile == null ||
            ExerciseSafety.allows(id, exerciseTraits[id], profile, _profiles.year))
          id,
    ];
    return _save(name, [
      for (final id in suitable) (id: id, sets: suitable.length > 6 ? 2 : 3),
    ]);
  }

  Future<QuickWorkoutResult> _save(
    String name,
    List<({String id, int sets})> chosen,
  ) async {
    if (chosen.isEmpty) return QuickWorkoutResult.nothingFits;

    // The unfinished workout may be built on the plan replaced below.
    final unfinished = await _resumer.findResumable();
    if (unfinished != null) {
      await _sessions.finishSession(
        sessionId: unfinished.sessionId,
        outcome: SessionOutcome.abandoned,
        endedAt: _clock.now(),
        totalVolume: unfinished.volume > 0 ? unfinished.volume : null,
      );
    }

    const uuid = Uuid();
    final result = await _plans.saveCustomPlan(
      Plan(
        id: planId,
        name: name,
        description: '',
        level: 'beginner',
        goal: 'general',
        daysPerWeek: 3,
        isPremium: false,
        isCustom: true,
        ownerUid: _auth.current?.uid,
        items: [
          for (final (index, exercise) in chosen.indexed)
            PlanItem(
              id: uuid.v4(),
              planId: planId,
              exerciseId: exercise.id,
              dayIndex: 0,
              orderIndex: index,
              scheme: SetSchemeType.time,
              sets: exercise.sets,
              workSeconds: QuickWorkoutPlanner.workSeconds,
              restSeconds: QuickWorkoutPlanner.restSeconds,
            ),
        ],
      ),
    );
    return result.isOk
        ? QuickWorkoutResult.made
        : QuickWorkoutResult.nothingFits;
  }

  bool _suits(db.Exercise e, UserProfile? profile) {
    final traits = exerciseTraits[e.id];
    if (traits == null) return profile == null;
    const notHere = {
      MoveKind.warmUp,
      MoveKind.coolDown,
      MoveKind.balance,
      MoveKind.pelvic,
    };
    if (notHere.contains(traits.kind)) return false;
    if (PersonalPlanBuilder.stationKinds.contains(e.equipment)) return false;
    return profile == null ||
        (ExerciseSafety.levelFits(e.id, traits, profile) &&
            ExerciseSafety.allows(e.id, traits, profile, _profiles.year));
  }

  Future<Set<String>> _lastWorkoutExercises() async {
    final history = await _db.sessionsDao.watchHistory().first;
    for (final session in history) {
      if (session.status != SessionStatus.completed) continue;
      final logs =
          await _db.sessionsDao.watchSetLogsForSession(session.id).first;
      return {for (final log in logs) log.exerciseId};
    }
    return const {};
  }
}
