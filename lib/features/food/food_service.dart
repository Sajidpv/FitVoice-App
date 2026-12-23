import 'package:drift/drift.dart' show Value;
import 'package:injectable/injectable.dart';
import 'package:uuid/uuid.dart';

import '../../core/database/app_database.dart';
import '../../core/services/clock_service.dart';
import '../activity/domain/step_analysis.dart';

/// Writes the food and water diary. Reading goes through ActivityService,
/// with everything else about the day.
@lazySingleton
class FoodService {
  FoodService(this._db, this._clock);

  static const water = 'water', meal = 'meal', habit = 'habit';
  static const glass = 250;

  final AppDatabase _db;
  final ClockService _clock;
  static const _uuid = Uuid();

  Future<void> drink(int millilitres) => _add(water, amount: millilitres);

  Future<void> eat(String what) => _add(meal, note: what.trim());

  Future<void> setHabit(String id, {required bool done}) {
    final key = _habitKey(id);
    return done
        ? _add(habit, id: key, note: id)
        : _db.activityDao.deleteDiary(key);
  }

  Future<void> delete(String id) => _db.activityDao.deleteDiary(id);

  /// One entry per habit and day, so ticking twice changes nothing.
  String _habitKey(String id) =>
      'habit-${StepAnalysis.dayKey(_clock.now())}-$id';

  Future<void> _add(
    String kind, {
    String? id,
    int amount = 0,
    String note = '',
  }) {
    final now = _clock.now();
    return _db.activityDao.addDiary(
      DiaryEntriesCompanion.insert(
        id: id ?? _uuid.v4(),
        day: StepAnalysis.dayKey(now),
        kind: kind,
        amount: Value(amount),
        note: Value(note),
        at: now,
      ),
    );
  }
}
