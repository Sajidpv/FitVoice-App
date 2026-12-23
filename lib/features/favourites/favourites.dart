import 'dart:convert';

import 'package:injectable/injectable.dart';

import '../../core/database/app_database.dart';

/// Plans and single exercises kept close at hand, newest first.
class Favourites {
  const Favourites({this.plans = const [], this.exercises = const []});

  factory Favourites.decode(String? raw) {
    if (raw == null) return const Favourites();
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return Favourites(
        plans: (json['plans'] as List? ?? const []).cast<String>(),
        exercises: (json['exercises'] as List? ?? const []).cast<String>(),
      );
    } catch (_) {
      return const Favourites();
    }
  }

  final List<String> plans;
  final List<String> exercises;

  bool get isEmpty => plans.isEmpty && exercises.isEmpty;

  String encode() => jsonEncode({'plans': plans, 'exercises': exercises});
}

@lazySingleton
class FavouriteStore {
  FavouriteStore(this._db);

  static const _key = 'user.favourites';
  final AppDatabase _db;

  Stream<Favourites> watch() =>
      _db.settingsDao.watchValue(_key).map(Favourites.decode);

  Future<void> togglePlan(String id) => _change(
        (f) => Favourites(plans: _toggled(f.plans, id), exercises: f.exercises),
      );

  Future<void> toggleExercise(String id) => _change(
        (f) => Favourites(plans: f.plans, exercises: _toggled(f.exercises, id)),
      );

  static List<String> _toggled(List<String> list, String id) =>
      list.contains(id)
          ? [for (final x in list) if (x != id) x]
          : [id, ...list];

  /// In one transaction, so two quick taps cannot overwrite each other.
  Future<void> _change(Favourites Function(Favourites) change) =>
      _db.transaction(() async {
        final now = Favourites.decode(await _db.settingsDao.getValue(_key));
        await _db.settingsDao.setValue(_key, change(now).encode());
      });
}
