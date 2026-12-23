import 'dart:math';

import 'package:injectable/injectable.dart';

import '../../../core/catalog/easier_day.dart';
import '../../../core/catalog/equipment_swaps.dart';
import '../../../core/catalog/exercise_traits.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/tables.dart' as ddb;
import '../../../core/services/clock_service.dart';
import '../../../core/settings/workout_preferences.dart';
import '../../../core/settings/workout_preferences_store.dart';
import '../../profile/domain/user_profile.dart';
import '../domain/entities/active_exercise.dart';
import '../domain/entities/exercise_prescription.dart';
import '../domain/services/resume_recovery.dart';

/// Loads a plan's items (TDD §3) into the id-bearing [ActiveExercise]s the
/// running session needs, resolving exercise names from the catalog. A
/// multi-day plan yields one day at a time, rotating by completed sessions.
@LazySingleton(as: WorkoutSessionLoader)
class WorkoutSessionLoaderImpl implements WorkoutSessionLoader {
  WorkoutSessionLoaderImpl(this._db, this._preferences, this._clock);

  final AppDatabase _db;
  final WorkoutPreferencesStore _preferences;
  final ClockService _clock;

  @override
  Future<List<ActiveExercise>> loadPlanExercises(String planId) async {
    final items = await _db.plansDao.watchItemsForPlan(planId).first;
    if (items.isEmpty) return const [];
    final day = await _nextDay(planId, items);
    final ordered = [for (final i in items) if (i.dayIndex == day) i]
      ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));

    final preferences = await _preferences.load();
    final easier = preferences.easierOn(_clock.now());
    final profile = UserProfile.decode(
      await _db.settingsDao.getValue(ProfileKeys.profile),
    );
    final year = _clock.now().year;
    // A stand-in must suit the person as much as anything the plan chose.
    bool allowed(String id) =>
        profile == null ||
        ExerciseSafety.allows(id, exerciseTraits[id], profile, year);
    final fitted =
        await _forEquipment(planId, ordered, preferences, profile, allowed);
    final chosen = easier
        ? EasierDay.soften(
            fitted,
            hidden: preferences.hiddenExercises,
            allowed: allowed,
          )
        : fitted;
    final result = <ActiveExercise>[];
    for (final (index, item) in ordered.indexed) {
      final id = chosen[index];
      if (preferences.hiddenExercises.contains(id)) continue;
      final last = await _db.sessionsDao.lastSetFor(id);
      final exercise = await _db.exercisesDao.getById(id);
      final rest = preferences.restSeconds(
        easier ? EasierDay.rest(item.restSeconds ?? 0) : item.restSeconds ?? 0,
      );
      result.add(
        ActiveExercise(
          exerciseId: id,
          insteadOf: id == item.exerciseId
              ? null
              : (await _db.exercisesDao.getById(item.exerciseId))?.name,
          planItemId: item.id,
          name: exercise?.name ?? 'Exercise',
          scheme: _scheme(item.schemeType),
          sets: easier ? EasierDay.sets(item.sets ?? 1) : item.sets ?? 1,
          targetReps: item.reps,
          workSeconds: item.workSeconds,
          restSeconds: rest,
          // Nobody can get from one exercise into the next in no time.
          restAfter: preferences.rest == RestMode.off
              ? 0
              : max(rest, preferences.betweenSeconds),
          supersetGroup: item.supersetGroup,
          videoLocalPath: exercise?.videoLocalPath,
          videoUrl: exercise?.videoUrl,
          lastReps: last?.reps,
          lastWeight: last?.weight,
        ),
      );
    }
    return result;
  }

  /// The ready-made plans, fitted to what the user owns. Plans of their own
  /// stay exactly as they made them.
  Future<List<String>> _forEquipment(
    String planId,
    List<PlanItem> items,
    WorkoutPreferences preferences,
    UserProfile? profile,
    bool Function(String id) allowed,
  ) async {
    final ids = [for (final i in items) i.exerciseId];
    final plan = await _db.plansDao.getById(planId);
    if (plan == null || plan.isCustom) return ids;
    return EquipmentSwaps.fit(
      ids,
      equipmentOf: {
        for (final e in await _db.exercisesDao.watchAll().first)
          if (!e.isPremium) e.id: e.equipment,
      },
      owned: preferences.equipment,
      goal: plan.goal,
      hidden: preferences.hiddenExercises,
      maxLevel: profile == null ? 2 : ExerciseSafety.maxLevel(profile),
      avoid: profile == null
          ? const {}
          : ExerciseSafety.avoid(profile, _clock.now().year).keys.toSet(),
      allowed: allowed,
    );
  }

  Future<int> _nextDay(String planId, List<PlanItem> items) async {
    final days = {for (final i in items) i.dayIndex}.toList()..sort();
    if (days.length == 1) return days.single;
    final history = await _db.sessionsDao.watchHistory().first;
    final completed = history
        .where((s) =>
            s.planId == planId && s.status == ddb.SessionStatus.completed)
        .length;
    return days[completed % days.length];
  }

  SchemeType _scheme(ddb.SchemeType s) => switch (s) {
        ddb.SchemeType.reps => SchemeType.reps,
        ddb.SchemeType.time => SchemeType.time,
        ddb.SchemeType.amrap => SchemeType.amrap,
      };
}

/// Reconstructs a killed workout from drift (TDD §4): the lingering
/// `inProgress` session plus its set_logs tell us where to resume.
@LazySingleton(as: SessionResumer)
class SessionResumerImpl implements SessionResumer {
  SessionResumerImpl(this._db, this._loader);

  final AppDatabase _db;
  final WorkoutSessionLoader _loader;

  @override
  Stream<ResumableSession?> watchResumable() =>
      _db.sessionsDao.watchOpenSessions().asyncMap((_) => findResumable());

  /// The most recent restorable session, with its resume point — or null if
  /// there's nothing to resume (no in-progress session, a structureless quick
  /// timer, or every set already logged).
  @override
  Future<ResumableSession?> findResumable() async {
    final session = await _db.sessionsDao.findRestorableSession();
    if (session == null) return null;
    final planId = session.planId;
    if (planId == null) return null; // quick-timer session — no structure

    final exercises = await _loader.loadPlanExercises(planId);
    if (exercises.isEmpty) return null;

    final logs =
        await _db.sessionsDao.watchSetLogsForSession(session.id).first;
    final refs = [
      for (final l in logs)
        LoggedSetRef(
            exerciseId: l.exerciseId,
            setIndex: l.setIndex,
            planItemId: l.planItemId),
    ];

    final position =
        computeResumePosition(exercises: exercises, loggedSets: refs);
    if (position == null) return null; // already complete

    var volume = 0.0;
    for (final l in logs) {
      final reps = l.reps;
      final weight = l.weight;
      if (reps != null && weight != null) volume += reps * weight;
    }

    return ResumableSession(
      sessionId: session.id,
      startedAt: session.startedAt,
      planId: planId,
      exercises: exercises,
      position: position,
      loggedSets: logs.length,
      volume: volume,
      done: {
        for (final ref in refs)
          for (var i = 0; i < exercises.length; i++)
            if ((exercises[i].planItemId ?? exercises[i].exerciseId) ==
                (ref.planItemId ?? ref.exerciseId))
              (exercise: i, set: ref.setIndex),
      },
    );
  }
}
