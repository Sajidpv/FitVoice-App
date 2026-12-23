import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:injectable/injectable.dart';

import '../../utils/asset_reader.dart';
import '../app_database.dart';
import '../tables.dart';

/// Imports the bundled exercise/plan catalog on first run (TDD §4: "app
/// ships with a seed catalog bundled in assets so first launch works
/// offline"). Versioned exactly like the remote catalog manifest: the seed
/// only applies when its `version` exceeds the locally recorded one, so a
/// fresher Firestore pull is never downgraded by an older bundled seed,
/// and an app update carrying a newer seed re-applies cleanly.
@lazySingleton
class CatalogSeedLoader {
  CatalogSeedLoader(this._db, this._assets);

  final AppDatabase _db;
  final AssetReader _assets;

  static const assetPath = 'assets/seed/catalog_seed.json';

  /// Same key the remote catalog sync will use (TDD §4 `catalog/meta`
  /// version) — one monotonic version line for both sources.
  static const versionKey = 'catalog_version';

  /// Returns true if the seed was applied, false if up to date.
  /// Throws FormatException on malformed JSON — a corrupt bundled asset is
  /// a build defect and should fail loudly in dev, not be swallowed.
  Future<bool> seedIfNeeded() async {
    final raw = await _assets.readString(assetPath);
    final root = jsonDecode(raw) as Map<String, dynamic>;
    final seedVersion = root['version'] as int;

    final stored =
        int.tryParse(await _db.settingsDao.getValue(versionKey) ?? '') ?? 0;
    if (stored >= seedVersion) return false;

    final exercises = [
      for (final e in (root['exercises'] as List).cast<Map<String, dynamic>>())
        _exercise(e),
    ];
    final plans = [
      for (final p in (root['plans'] as List).cast<Map<String, dynamic>>())
        _plan(p),
    ];
    final items = [
      for (final i
          in (root['plan_items'] as List).cast<Map<String, dynamic>>())
        _planItem(i),
    ];

    await _db.transaction(() async {
      await _db.exercisesDao.upsertAll(exercises);
      await _db.plansDao.upsertPlans(plans);
      await _db.plansDao.upsertPlanItems(items);
      await _db.settingsDao.setValue(versionKey, '$seedVersion');
    });
    return true;
  }

  ExercisesCompanion _exercise(Map<String, dynamic> e) =>
      ExercisesCompanion.insert(
        id: e['id'] as String,
        name: e['name'] as String,
        muscleGroupsJson: jsonEncode(e['muscle_groups'] as List),
        equipment: e['equipment'] as String,
        difficulty: e['difficulty'] as String,
        instructions: e['instructions'] as String,
        videoUrl: Value.absentIfNull(e['video_url'] as String?),
        thumbUrl: Value.absentIfNull(e['thumb_url'] as String?),
        isPremium: Value(e['is_premium'] as bool? ?? false),
        updatedAt: DateTime.parse(e['updated_at'] as String),
      );

  PlansCompanion _plan(Map<String, dynamic> p) => PlansCompanion.insert(
        id: p['id'] as String,
        name: p['name'] as String,
        description: Value(p['description'] as String? ?? ''),
        level: p['level'] as String,
        goal: p['goal'] as String,
        daysPerWeek: p['days_per_week'] as int,
        isPremium: Value(p['is_premium'] as bool? ?? false),
        scheduleJson: Value.absentIfNull(p['schedule_json'] as String?),
        updatedAt: DateTime.parse(p['updated_at'] as String),
        // Catalog rows are not user data — born synced, never queued.
        syncStatus: const Value(SyncStatus.synced),
      );

  PlanItemsCompanion _planItem(Map<String, dynamic> i) =>
      PlanItemsCompanion.insert(
        id: i['id'] as String,
        planId: i['plan_id'] as String,
        dayIndex: i['day_index'] as int,
        orderIndex: i['order_index'] as int,
        exerciseId: i['exercise_id'] as String,
        schemeType: SchemeType.values.byName(i['scheme_type'] as String),
        sets: Value.absentIfNull(i['sets'] as int?),
        reps: Value.absentIfNull(i['reps'] as int?),
        workSeconds: Value.absentIfNull(i['work_seconds'] as int?),
        restSeconds: Value.absentIfNull(i['rest_seconds'] as int?),
        supersetGroup: Value.absentIfNull(i['superset_group'] as int?),
        notes: Value.absentIfNull(i['notes'] as String?),
        updatedAt: DateTime.parse(i['updated_at'] as String),
        syncStatus: const Value(SyncStatus.synced),
      );
}
