import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:injectable/injectable.dart';
import 'package:uuid/uuid.dart';

import '../../../core/catalog/exercise_trait.dart';
import '../../../core/catalog/exercise_traits.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/tables.dart';
import '../../../core/services/clock_service.dart';
import '../../../core/settings/workout_preferences_store.dart';
import '../../food/food_guide.dart';
import '../../food/food_service.dart';
import '../../profile/domain/user_profile.dart';
import '../../profile/profile_service.dart';
import '../domain/daily_todos.dart';
import '../domain/progress_stats.dart';
import '../domain/progress_summary.dart';
import '../domain/route.dart';
import '../domain/step_analysis.dart';
import '../domain/training_rank.dart';
import 'home_widget.dart';
import 'step_source.dart';

class DiaryNote {
  const DiaryNote({
    required this.id,
    required this.kind,
    required this.amount,
    required this.note,
    required this.at,
  });

  final String id;
  final String kind;
  final int amount;
  final String note;
  final DateTime at;
}

/// Everything known about one day.
class DayRecord {
  const DayRecord({
    this.steps = 0,
    this.activeMinutes = 0,
    this.walks = const [],
    this.diary = const [],
    this.done = const [],
    this.weight,
    this.heightCm,
    this.sleep,
    this.pulses = const [],
  });

  final int steps;
  final int activeMinutes;
  final List<Walk> walks;
  final List<DiaryNote> diary;

  /// To-dos last ticked off on this day.
  final List<String> done;
  final double? weight;
  final double? heightCm;

  /// The night that ended on this day.
  final Span? sleep;
  final List<int> pulses;

  int get water => diary.fold(
        0,
        (sum, e) => e.kind == FoodService.water ? sum + e.amount : sum,
      );
}

class ActivitySnapshot {
  const ActivitySnapshot({
    required this.summary,
    required this.todos,
    required this.walks,
    required this.weights,
    required this.countsSteps,
    required this.stepGoal,
    required this.today,
    this.waterGoal,
    this.profile,
  });

  final ProgressSummary summary;
  final List<TodoItem> todos;
  final List<Walk> walks;
  final List<WeightEntry> weights;
  final bool countsSteps;
  final int stepGoal;
  final DayRecord today;

  /// Null when a doctor should say how much.
  final int? waterGoal;
  final UserProfile? profile;
}

/// Collects steps, walks, workouts, weight and to-dos into one picture of
/// today and this week. All of it stays on the phone.
@lazySingleton
class ActivityService {
  ActivityService(
    this._db,
    this._source,
    this._preferences,
    this._profiles,
    this._clock,
    this._widgets,
  );

  final AppDatabase _db;
  final StepSource _source;
  final WorkoutPreferencesStore _preferences;
  final ProfileService _profiles;
  final ClockService _clock;
  final HomeWidgets _widgets;

  /// The phone keeps ten days; the oldest one is only partly there.
  static const _keptDays = 9;
  static const _shownDays = 70;
  static const _uuid = Uuid();
  Future<void>? _refreshing;

  /// Turns all-day counting on, asking the user first. False if refused or
  /// not possible on this phone.
  Future<bool> turnOn() async {
    final support = await _source.support();
    if (!support.allDay || !await _source.askPermission()) return false;
    await _source.startRecording();
    await _preferences.update((p) => p.copyWith(countSteps: true));
    await refresh();
    return true;
  }

  Future<void> turnOff() async {
    await _preferences.update((p) => p.copyWith(countSteps: false));
    try {
      await _source.stopRecording();
    } catch (_) {
      // Already off, or the permission was taken away.
    }
  }

  /// Brings the stored days up to date. Quietly does nothing when counting
  /// is off or the phone cannot answer; calls while running share one run.
  Future<void> refresh() =>
      _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  Future<void> _refresh() async {
    await _importWidgetWater();
    await _importSleep();
    if (!(await _preferences.load()).countSteps) return;
    try {
      // Renewing keeps the ten-day window moving.
      await _source.startRecording();
      final now = _clock.now();
      final stored = {
        for (final d in await _db.activityDao
            .watchDaysFrom(_key(_day(now, -_keptDays)))
            .first)
          d.day,
      };
      for (var back = _keptDays; back >= 0; back--) {
        // Finished days are settled once the day after them has been read.
        if (back > 1 && stored.contains(_key(_day(now, -back + 1)))) continue;
        await _readDay(_day(now, -back), now);
      }
    } catch (_) {
      // Try again next time the app opens.
    }
  }

  Future<void> _importWidgetWater() async {
    final added = await _widgets.takeWater();
    for (final MapEntry(key: day, value: ml) in added.entries) {
      await _db.activityDao.addDiary(
        DiaryEntriesCompanion.insert(
          id: _uuid.v4(),
          day: day,
          kind: FoodService.water,
          amount: Value(ml),
          at: _clock.now(),
        ),
      );
    }
  }

  Future<void> _readDay(DateTime day, DateTime now) async {
    final next = _day(day, 1);
    final to = next.isAfter(now) ? now : next;
    final minutes = await _source.read(day, to);
    final workouts = await _workoutSpans(day, next);
    final tracked = [
      for (final w in await _db.activityDao.trackedWalksBetween(day, next))
        (from: w.startedAt, to: w.endedAt),
    ];
    final automatic =
        StepAnalysis.findWalks(minutes, ignore: [...workouts, ...tracked]);
    await _db.activityDao.replaceDay(
      ActivityDaysCompanion.insert(
        day: _key(day),
        steps: StepAnalysis.totalSteps(minutes),
        activeMinutes: StepAnalysis.briskMinutes(minutes, workouts: workouts),
      ),
      from: day,
      to: next,
      automatic: [
        for (final w in automatic)
          WalksCompanion.insert(
            id: 'auto-${w.from.millisecondsSinceEpoch}',
            startedAt: w.from,
            endedAt: w.to,
            seconds: w.to.difference(w.from).inSeconds,
            steps: w.steps,
            isRun: w.isRun,
            isAutomatic: true,
          ),
      ],
    );
  }

  Future<List<Span>> _workoutSpans(DateTime from, DateTime to) async => [
        for (final s in await _db.sessionsDao.watchHistory().first)
          if (s.endedAt case final end?
              when s.startedAt.isBefore(to) && end.isAfter(from))
            (from: s.startedAt, to: end),
      ];

  /// A fresh picture whenever anything in it changes.
  Stream<ActivitySnapshot> watch() => _live(_snapshot);

  static const _strength = {
    MoveKind.legs,
    MoveKind.hinge,
    MoveKind.push,
    MoveKind.pull,
    MoveKind.core,
  };

  /// Rank and muscle levels, kept up to date.
  Stream<({TrainingRank rank, bool woman})> watchRank() => _live(() async {
        final muscles = {
          for (final e in await _db.exercisesDao.watchAll().first)
            if (_strength.contains(exerciseTraits[e.id]?.kind))
              e.id: {
                ...(jsonDecode(e.muscleGroupsJson) as List).cast<String>(),
              },
        };
        return (
          rank: TrainingRank.build(
            today: _clock.now(),
            workouts: [
              for (final s in await _db.sessionsDao.watchHistory().first)
                if (s.status == SessionStatus.completed) s.startedAt,
            ],
            sets: [
              for (final s in await _db.sessionsDao.allSetLogs())
                if (muscles[s.exerciseId] case final m?)
                  (at: s.completedAt, muscles: m),
            ],
            planned: await _profiles.plannedDays(),
          ),
          woman: (await _profiles.load())?.sex == Sex.female,
        );
      });

  /// The longer view, kept up to date.
  Stream<ProgressStats> watchProgress(ProgressRange range) =>
      _live(() => _progress(range));

  Future<ProgressStats> _progress(ProgressRange range) async =>
      ProgressStats.build(
        today: _clock.now(),
        range: range,
        days: await _summaries(DateTime(2000)),
        sets: [
          for (final s in await _db.sessionsDao.allSetLogs())
            DoneSet(
              exerciseId: s.exerciseId,
              at: s.completedAt,
              reps: s.reps,
              kg: s.weight,
              seconds: s.durationSeconds,
            ),
        ],
        exercises: {
          for (final e in await _db.exercisesDao.watchAll().first)
            e.id: (
              name: e.name,
              muscles: {
                ...(jsonDecode(e.muscleGroupsJson) as List).cast<String>(),
              },
            ),
        },
      );

  /// One day, kept up to date.
  Stream<DayRecord> watchDay(DateTime day) => _live(() => _record(day));

  Stream<T> _live<T>(Future<T> Function() build) {
    late final StreamController<T> out;
    final subscriptions = <StreamSubscription<Object?>>[];
    var building = false, again = false;

    Future<void> rebuild() async {
      if (building) {
        again = true;
        return;
      }
      building = true;
      do {
        again = false;
        try {
          final snapshot = await build();
          if (!out.isClosed) out.add(snapshot);
        } catch (error, stack) {
          if (!out.isClosed) out.addError(error, stack);
        }
      } while (again && !out.isClosed);
      building = false;
    }

    out = StreamController<T>(
      onListen: () {
        for (final source in <Stream<Object?>>[
          _db.activityDao.watchDaysFrom(''),
          _db.activityDao.watchWalksFrom(DateTime(2000)),
          _db.activityDao.watchTodos(),
          _db.activityDao.watchDiaryFrom(''),
          _db.activityDao.watchSleepFrom(''),
          _db.bodyMetricsDao.watchByType('heart_rate'),
          _db.sessionsDao.watchHistory(),
          _db.bodyMetricsDao.watchByType('weight'),
          _preferences.watch(),
          _profiles.watch(),
        ]) {
          subscriptions.add(source.listen((_) => rebuild()));
        }
      },
      onCancel: () async {
        for (final s in subscriptions) {
          await s.cancel();
        }
        await out.close();
      },
    );
    return out.stream;
  }

  Future<DayRecord> _record(DateTime day) async {
    final key = _key(day);
    final from = _day(day, 0), to = _day(day, 1);
    final summary = (await _summaries(from))[key];
    final weights = [
      for (final w in await _db.bodyMetricsDao.watchByType('weight').first)
        if (_key(w.recordedAt) == key) w.value,
    ];
    return DayRecord(
      steps: summary?.steps ?? 0,
      activeMinutes: summary?.activeMinutes ?? 0,
      walks: [
        for (final w in await _db.activityDao.watchWalksFrom(from).first)
          if (w.startedAt.isBefore(to)) w,
      ],
      diary: [
        for (final e in await _db.activityDao.watchDiaryFrom(key).first)
          if (e.day == key)
            DiaryNote(
              id: e.id,
              kind: e.kind,
              amount: e.amount,
              note: e.note,
              at: e.at,
            ),
      ],
      done: [
        for (final t in await _db.activityDao.watchTodos().first)
          if (t.doneOn == key) t.title,
      ],
      weight: weights.isEmpty ? null : weights.last,
      sleep: [
        for (final n in await _db.activityDao.watchSleepFrom(key).first)
          if (n.day == key) (from: n.asleepAt, to: n.wokeAt),
      ].firstOrNull,
      pulses: [
        for (final p
            in await _db.bodyMetricsDao.watchByType('heart_rate').first)
          if (_key(p.recordedAt) == key) p.value.round(),
      ],
      heightCm: (await _profiles.load())?.heightCm,
    );
  }

  Future<Map<String, DaySummary>> _summaries(DateTime from) async {
    final walks = await _db.activityDao.watchWalksFrom(from).first;
    final parts = <String, _DayParts>{};
    _DayParts on(DateTime d) => parts[_key(d)] ??= _DayParts(_day(d, 0));
    for (final d in await _db.activityDao.watchDaysFrom(_key(from)).first) {
      on(DateTime.parse(d.day))
        ..steps = d.steps
        ..brisk = d.activeMinutes;
    }
    for (final w in walks) {
      if (!w.isAutomatic) {
        on(w.startedAt)
          ..walk += w.seconds ~/ 60
          ..walkSteps += w.steps;
      }
    }
    for (final s in await _db.sessionsDao.watchHistory().first) {
      final end = s.endedAt;
      if (end == null || s.startedAt.isBefore(from)) continue;
      // A session closed long after it was left is not hours of exercise.
      final length = end.difference(s.startedAt).inMinutes;
      on(s.startedAt).workout += length > 120 ? 0 : length;
      if (s.status == SessionStatus.completed) on(s.startedAt).workouts++;
    }
    return {for (final e in parts.entries) e.key: e.value.summary};
  }

  Future<ActivitySnapshot> _snapshot() async {
    final now = _clock.now();
    final from = _day(now, -_shownDays);
    final today = _key(now);
    final preferences = await _preferences.load();
    final profile = await _profiles.load();
    final walks = await _db.activityDao.watchWalksFrom(from).first;
    final weights = [
      for (final w in await _db.bodyMetricsDao.watchByType('weight').first)
        WeightEntry(w.recordedAt, w.value),
    ];

    final summary = ProgressSummary.build(
      now: now,
      days: await _summaries(from),
      plannedWorkouts: profile == null || profile.askDoctorFirst
          ? null
          : profile.daysPerWeek,
      weights: weights,
      sleep: [
        for (final n in await _db.activityDao
            .watchSleepFrom(_key(_day(now, -6)))
            .first)
          n.wokeAt.difference(n.asleepAt),
      ],
    );
    final lastWeight = weights.isEmpty ? null : weights.last.at;
    // No weigh-ins for someone underweight, pregnant or after a birth.
    final noWeighIn = (profile?.bmi ?? 99) < ExerciseSafety.lowBmi ||
        (profile?.aroundBirth ?? false);
    final record = await _record(now);
    final waterGoal =
        profile?.conditions.contains(HealthCondition.heart) ?? false
            ? null
            : preferences.waterGoal ?? FoodGuide.waterGoal(profile);
    unawaited(
      _widgets.show(
        day: today,
        steps: summary.today.steps,
        stepGoal: preferences.countSteps ? preferences.stepGoal : 0,
        activeMinutes: summary.today.activeMinutes,
        water: record.water,
        waterGoal: waterGoal ?? 0,
      ),
    );
    return ActivitySnapshot(
      summary: summary,
      today: record,
      waterGoal: waterGoal,
      profile: profile,
      walks: walks,
      weights: weights,
      countsSteps: preferences.countSteps,
      stepGoal: preferences.stepGoal,
      todos: dailyTodos(
        today: today,
        hasPlan: profile != null && !profile.askDoctorFirst,
        plannedWorkouts: profile?.daysPerWeek ?? 0,
        workoutsThisWeek: summary.weekWorkouts,
        workoutsToday: summary.today.workouts,
        countsSteps: preferences.countSteps,
        steps: summary.today.steps,
        stepGoal: preferences.stepGoal,
        // Weighing in is no goal for someone underweight, or around a birth.
        weightDue: profile != null &&
            !noWeighIn &&
            lastWeight != null &&
            now.difference(lastWeight).inDays >= 7,
        weightLoggedToday: !noWeighIn &&
            weights.length > 1 &&
            lastWeight != null &&
            _key(lastWeight) == today,
        own: [
          for (final t in await _db.activityDao.watchTodos().first)
            OwnTodo(
              id: t.id,
              title: t.title,
              daily: t.daily,
              doneOn: t.doneOn,
            ),
        ],
      ),
    );
  }

  Future<void> addTodo(String title, {required bool daily}) =>
      _db.activityDao.addTodo(
        TodosCompanion.insert(
          id: _uuid.v4(),
          title: title.trim(),
          daily: daily,
          createdAt: _clock.now(),
        ),
      );

  Future<void> tick(TodoItem item, {required bool done}) =>
      _db.activityDao.setTodoDone(item.id!, done ? _key(_clock.now()) : null);

  Future<void> deleteTodo(String id) => _db.activityDao.deleteTodo(id);

  /// Records a weight and keeps the profile in step. The plan is rebuilt
  /// only when the new weight changes what is safe to do.
  Future<void> logWeight(double kg) async {
    final now = _clock.now();
    await _db.bodyMetricsDao.addWeight(kg, now);
    await _profiles.updateWeight(kg);
  }

  Future<void> saveWalk({
    required DateTime startedAt,
    required DateTime endedAt,
    required Duration moving,
    required int steps,
    required bool isRun,
    WalkRoute? route,
  }) async {
    await _db.activityDao.addWalk(
      WalksCompanion.insert(
        id: _uuid.v4(),
        startedAt: startedAt,
        endedAt: endedAt,
        seconds: moving.inSeconds,
        steps: steps,
        isRun: isRun,
        isAutomatic: false,
        metres: Value(route?.metres.round()),
        route: Value(route?.encode()),
      ),
    );
    await refresh();
  }

  Future<void> logPulse(int bpm) =>
      _db.bodyMetricsDao.addPulse(bpm, _clock.now());

  /// Asks the phone to notice sleep from now on.
  Future<bool> turnOnSleep() async {
    final support = await _source.support();
    if (!support.allDay || !await _source.askPermission()) return false;
    await _source.startSleep();
    await _preferences.update((p) => p.copyWith(trackSleep: true));
    return true;
  }

  Future<void> turnOffSleep() async {
    await _preferences.update((p) => p.copyWith(trackSleep: false));
    try {
      await _source.stopSleep();
    } catch (_) {}
  }

  Future<void> _importSleep() async {
    if (!(await _preferences.load()).trackSleep) return;
    try {
      await _source.startSleep();
      final since = _day(_clock.now(), -_shownDays);
      final stored = {
        for (final n
            in await _db.activityDao.watchSleepFrom(_key(since)).first)
          n.day: n.wokeAt.difference(n.asleepAt),
      };
      for (final s in await _source.takeSleep()) {
        final day = _key(s.to);
        final length = s.to.difference(s.from);
        // A nap must not replace the night.
        if (length <= (stored[day] ?? Duration.zero)) continue;
        stored[day] = length;
        await _db.activityDao.saveSleep(
          SleepNightsCompanion.insert(
            day: day,
            asleepAt: s.from,
            wokeAt: s.to,
          ),
        );
      }
    } catch (_) {
      // Try again next time the app opens.
    }
  }

  Future<void> deleteWalk(String id) => _db.activityDao.deleteWalk(id);

  static DateTime _day(DateTime d, int plus) =>
      DateTime(d.year, d.month, d.day + plus);
  static String _key(DateTime d) => StepAnalysis.dayKey(d);
}

class _DayParts {
  _DayParts(this.day);
  final DateTime day;
  int steps = 0, brisk = 0, walk = 0, walkSteps = 0, workout = 0, workouts = 0;

  DaySummary get summary => DaySummary(
        day: day,
        // Without all-day counting, tracked walks are all there is.
        steps: steps > walkSteps ? steps : walkSteps,
        briskMinutes: brisk,
        walkMinutes: walk,
        workoutMinutes: workout,
        workouts: workouts,
      );
}
