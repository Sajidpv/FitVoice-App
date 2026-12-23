import 'package:injectable/injectable.dart';

import '../database/app_database.dart';
import 'workout_preferences.dart';

@lazySingleton
class WorkoutPreferencesStore {
  WorkoutPreferencesStore(this._db);

  final AppDatabase _db;
  static const _key = 'workout.preferences';

  Future<WorkoutPreferences> load() async =>
      WorkoutPreferences.decode(await _db.settingsDao.getValue(_key));

  Stream<WorkoutPreferences> watch() =>
      _db.settingsDao.watchValue(_key).map(WorkoutPreferences.decode);

  /// Reads, changes and writes in one transaction, so two quick taps in
  /// Settings cannot overwrite each other.
  Future<void> update(
    WorkoutPreferences Function(WorkoutPreferences current) change,
  ) =>
      _db.transaction(() async {
        await _db.settingsDao.setValue(_key, change(await load()).encode());
      });
}
