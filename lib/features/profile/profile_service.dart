import 'dart:convert';

import 'package:injectable/injectable.dart';
import 'package:uuid/uuid.dart';

import '../../core/auth/auth_service.dart';
import '../../core/catalog/exercise_traits.dart';
import '../../core/database/app_database.dart' as db;
import '../../core/services/clock_service.dart';
import '../../core/settings/workout_preferences_store.dart';
import '../active_workout/domain/entities/exercise_prescription.dart'
    show SchemeType;
import '../active_workout/domain/repositories/session_repository.dart';
import '../active_workout/domain/services/resume_recovery.dart';
import '../workout_plans/domain/entities/plan.dart';
import '../workout_plans/domain/entities/plan_item.dart';
import '../workout_plans/domain/repositories/plan_repository.dart';
import 'domain/personal_plan_builder.dart';
import 'domain/user_profile.dart';

/// Stores the profile and keeps the personal plan in step with it.
@lazySingleton
class ProfileService {
  ProfileService(
    this._db,
    this._plans,
    this._sessions,
    this._resumer,
    this._preferences,
    this._auth,
    this._clock,
  );

  static const planId = 'personal-plan';

  /// When the answers leave too few suitable exercises for a plan.
  static const tooFewMessage =
      'Saved. Too few exercises suit your answers and equipment to make a '
      'plan. Adding equipment may help.';
  static const _profileKey = ProfileKeys.profile;
  static const _reasonsKey = 'user.plan_reasons';
  static const _daysKey = 'user.planned_days';

  final db.AppDatabase _db;
  final PlanRepository _plans;
  final SessionRepository _sessions;
  final SessionResumer _resumer;
  final WorkoutPreferencesStore _preferences;
  final AuthService _auth;
  final ClockService _clock;

  int get year => _clock.now().year;

  Future<UserProfile?> load() async =>
      UserProfile.decode(await _db.settingsDao.getValue(_profileKey));

  Stream<UserProfile?> watch() =>
      _db.settingsDao.watchValue(_profileKey).map(UserProfile.decode);

  Future<List<String>> planReasons() async {
    final raw = await _db.settingsDao.getValue(_reasonsKey);
    return raw == null ? const [] : (jsonDecode(raw) as List).cast<String>();
  }

  /// Saves [profile] and rebuilds the plan. Returns whether there is a plan:
  /// false when a doctor should be asked first or nothing suitable is left.
  Future<bool> save(UserProfile profile) async {
    final before = await load();
    await _db.settingsDao.setValue(_profileKey, profile.encode());
    await _keepDays(before?.daysPerWeek, profile.daysPerWeek);
    final weight = profile.weightKg;
    if (weight != null && weight != before?.weightKg) {
      await _db.bodyMetricsDao.addWeight(weight, _clock.now());
    }
    if (profile == before && await _db.plansDao.getById(planId) != null) {
      return !profile.askDoctorFirst;
    }
    return rebuildPlan();
  }

  static String _dayKey(DateTime d) => d.toIso8601String().substring(0, 10);

  Future<Map<String, int>> _days() async {
    final raw = await _db.settingsDao.getValue(_daysKey);
    return raw == null
        ? {}
        : (jsonDecode(raw) as Map<String, dynamic>).cast<String, int>();
  }

  /// Remembers from which week a new number of workouts holds, so that weeks
  /// already done keep counting. More starts next week, fewer at once.
  Future<void> _keepDays(int? before, int days) async {
    if (before == days) return;
    final now = _clock.now();
    String monday(int weeks) =>
        _dayKey(DateTime(now.year, now.month, now.day + 1 - now.weekday + 7 * weeks));
    final kept = await _days()
      ..removeWhere((k, _) => k.compareTo(monday(0)) > 0);
    if (kept.isEmpty) kept[''] = before ?? days;
    final current = kept[(kept.keys.toList()..sort()).last]!;
    if (days != current) kept[monday(days > current ? 1 : 0)] = days;
    await _db.settingsDao.setValue(_daysKey, jsonEncode(kept));
  }

  static const _easyWeeksKey = 'user.easier_weeks';

  Future<Set<String>> _easyWeeks() async {
    final raw = await _db.settingsDao.getValue(_easyWeeksKey);
    return raw == null
        ? {}
        : (jsonDecode(raw) as List).cast<String>().toSet();
  }

  /// Lighter workouts for [days] from today; 0 ends them. Only the weeks are
  /// remembered, not why, so that they are not held against the rank.
  Future<void> easierFor(int days) async {
    final now = _clock.now();
    final last = DateTime(now.year, now.month, now.day + days - 1);
    await _preferences.update(
      (p) => p.copyWith(easierUntil: () => days == 0 ? null : last),
    );
    if (days == 0) return;
    final weeks = await _easyWeeks();
    for (var d = 0; d < days; d++) {
      final day = DateTime(now.year, now.month, now.day + d);
      weeks.add(
        _dayKey(DateTime(day.year, day.month, day.day + 1 - day.weekday)),
      );
    }
    await _db.settingsDao.setValue(_easyWeeksKey, jsonEncode([...weeks]));
  }

  /// How many workouts were planned for the week that begins on a Monday.
  Future<int Function(DateTime monday)> plannedDays() async {
    final kept = await _days();
    final keys = kept.keys.toList()..sort();
    final usual = (await load())?.daysPerWeek ?? 3;
    final easy = await _easyWeeks();
    return (monday) {
      final key = keys.where((k) => k.compareTo(_dayKey(monday)) <= 0);
      final days = key.isEmpty ? usual : kept[key.last]!;
      return easy.contains(_dayKey(monday)) && days > 1 ? days - 1 : days;
    };
  }

  /// Changes only the weight. A small change leaves the plan as it is, so a
  /// weekly weigh-in does not reshuffle the week.
  Future<void> updateWeight(double kg) async {
    final before = await load();
    if (before == null) return;
    final after = before.copyWith(weightKg: kg);
    await _db.settingsDao.setValue(_profileKey, after.encode());
    bool same(bool Function(UserProfile p) test) => test(before) == test(after);
    final unchanged = same((p) => (p.bmi ?? 0) >= ExerciseSafety.highBmi) &&
        same((p) => (p.bmi ?? 99) < ExerciseSafety.lowBmi);
    if (!unchanged) await rebuildPlan();
  }

  /// Also called when equipment or hidden exercises change.
  Future<bool> rebuildPlan() async {
    final profile = await load();
    if (profile == null) return false;
    final preferences = await _preferences.load();
    final library = {
      for (final e in await _db.exercisesDao.watchAll().first) e.id: e,
    };
    final plan = PersonalPlanBuilder.build(
      profile: profile,
      year: year,
      equipment: preferences.equipment,
      hidden: preferences.hiddenExercises,
      pool: [
        // Catalog order puts the most useful exercise of each kind first.
        for (final MapEntry(key: id, value: traits) in exerciseTraits.entries)
          if (library[id] case final e? when !e.isPremium)
            PlanCandidate(id: id, equipment: e.equipment, traits: traits),
      ],
    );

    // The unfinished workout may be built on the plan replaced below.
    final unfinished = await _resumer.findResumable();
    if (unfinished != null && unfinished.planId == planId) {
      await _sessions.finishSession(
        sessionId: unfinished.sessionId,
        outcome: SessionOutcome.abandoned,
        endedAt: _clock.now(),
        totalVolume: unfinished.volume > 0 ? unfinished.volume : null,
      );
    }

    if (plan == null) {
      await _db.settingsDao.setValue(_reasonsKey, '[]');
      if (await _db.plansDao.getById(planId) != null) {
        await _plans.deleteCustomPlan(planId);
      }
      return false;
    }

    const uuid = Uuid();
    // The plan syncs, so nothing in it names a health condition.
    final result = await _plans.saveCustomPlan(
      Plan(
        id: planId,
        name: 'My plan',
        description: '',
        level: profile.level.name,
        goal: 'personal',
        daysPerWeek: profile.daysPerWeek,
        isPremium: false,
        isCustom: true,
        ownerUid: _auth.current?.uid,
        items: [
          for (final (day, moves) in plan.days.indexed)
            for (final (order, move) in moves.indexed)
              PlanItem(
                id: uuid.v4(),
                planId: planId,
                exerciseId: move.exerciseId,
                dayIndex: day,
                orderIndex: order,
                scheme: move.scheme == SchemeType.reps
                    ? SetSchemeType.reps
                    : SetSchemeType.time,
                sets: move.sets,
                reps: move.reps,
                workSeconds: move.workSeconds,
                restSeconds: move.restSeconds,
              ),
        ],
      ),
    );
    if (!result.isOk) return false;
    await _db.settingsDao.setValue(_reasonsKey, jsonEncode(plan.reasons));
    return true;
  }
}
