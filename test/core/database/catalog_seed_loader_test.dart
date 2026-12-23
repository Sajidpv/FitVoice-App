// Unit tests for the bundled-catalog seed loader (TDD §4).
//
// Uses a real in-memory drift database (`NativeDatabase.memory()`) so the
// upsert/version-gating logic runs against the actual schema, FK pragma, and
// batch semantics — not a mock. The asset layer is the only thing faked,
// via a swappable `_FakeAssetReader`, so each test controls exactly what the
// "bundled asset" contains without a Flutter binding or rootBundle.
//
// NOTE: `NativeDatabase.memory()` dynamically links the host sqlite3 shared
// library. CI must provide it (Debian/Ubuntu: `apt-get install libsqlite3-0`;
// or depend on `sqlite3_flutter_libs` and run under a Flutter test harness).
// Without it these tests fail to load the sqlite symbols, not on assertions.

import 'dart:convert';

import 'package:drift/native.dart';
import 'package:fitvoice/core/database/app_database.dart';
import 'package:fitvoice/core/database/seed/catalog_seed_loader.dart';
import 'package:fitvoice/core/utils/asset_reader.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late _FakeAssetReader assets;
  late CatalogSeedLoader loader;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    assets = _FakeAssetReader(seedJson(version: 1));
    loader = CatalogSeedLoader(db, assets);
  });

  tearDown(() => db.close());

  // Count plan items through the DAO's real read path (it filters tombstones
  // and orders by day/order), so the assertion exercises the same query the
  // app uses rather than a raw table scan.
  Future<int> itemCount(String planId) async =>
      (await db.plansDao.watchItemsForPlan(planId).first).length;

  Future<String?> storedVersion() =>
      db.settingsDao.getValue(CatalogSeedLoader.versionKey);

  group('seedIfNeeded — first run', () {
    test('applies the bundled catalog and records the version', () async {
      final applied = await loader.seedIfNeeded();

      expect(applied, isTrue);
      expect(await db.exercisesDao.countAll(), 2);
      expect(await db.plansDao.countPlans(), 1);
      expect(await itemCount('plan-1'), 2);
      expect(await storedVersion(), '1');
    });

    test('reads from the canonical bundled asset path', () async {
      await loader.seedIfNeeded();
      expect(assets.lastRequestedPath, CatalogSeedLoader.assetPath);
    });

    test('items come back in day/order sequence', () async {
      await loader.seedIfNeeded();
      final items = await db.plansDao.watchItemsForPlan('plan-1').first;
      expect(items.map((i) => i.id).toList(), ['pi-1', 'pi-2']);
    });

    test('optional fields absent in JSON persist as null', () async {
      await loader.seedIfNeeded();
      // ex-2 omits video_url/thumb_url; pi-1 omits work/rest seconds.
      final ex2 = await db.exercisesDao.getById('ex-2');
      expect(ex2!.videoUrl, isNull);
      expect(ex2.thumbUrl, isNull);
    });
  });

  group('seedIfNeeded — version gating', () {
    test('no-ops when the stored version equals the seed version', () async {
      expect(await loader.seedIfNeeded(), isTrue);

      // Same asset, second call: nothing newer to apply.
      expect(await loader.seedIfNeeded(), isFalse);
      expect(await db.exercisesDao.countAll(), 2);
      expect(await storedVersion(), '1');
    });

    test('re-applies on a newer version, upserting in place (no dupes)',
        () async {
      await loader.seedIfNeeded(); // v1

      // v2 keeps the same ids but renames ex-1; a bump must overwrite, not
      // duplicate.
      assets.payload = seedJson(
        version: 2,
        exercises: [
          {..._ex1, 'name': 'Air Squat (revised)'},
          _ex2,
        ],
      );

      expect(await loader.seedIfNeeded(), isTrue);
      expect(await db.exercisesDao.countAll(), 2); // upsert, not append
      expect((await db.exercisesDao.getById('ex-1'))!.name,
          'Air Squat (revised)');
      expect(await storedVersion(), '2');
    });

    test('never downgrades: an older seed against a newer stored version '
        'is ignored', () async {
      // Simulate a fresher catalog already pulled from Firestore.
      await db.settingsDao.setValue(CatalogSeedLoader.versionKey, '5');

      assets.payload = seedJson(
        version: 2,
        exercises: [
          {..._ex1, 'name': 'STALE — must not apply'},
        ],
      );

      expect(await loader.seedIfNeeded(), isFalse);
      expect(await db.exercisesDao.countAll(), 0); // nothing written
      expect(await storedVersion(), '5'); // version untouched
    });
  });

  group('seedIfNeeded — corrupt asset fails loudly', () {
    test('malformed JSON throws FormatException', () {
      assets.payload = '{ not valid json';
      // jsonDecode rejects the future; a corrupt bundled asset is a build
      // defect and must surface, not be swallowed into a false.
      expect(loader.seedIfNeeded(), throwsFormatException);
    });

    test('valid JSON with a missing required field throws (not swallowed)',
        () {
      // Structurally broken: `version` present but `exercises` missing.
      assets.payload = jsonEncode({'version': 1, 'plans': [], 'plan_items': []});
      expect(loader.seedIfNeeded(), throwsA(isA<Error>()));
    });
  });
}

/// Swappable fake for [AssetReader]: returns whatever [payload] currently
/// holds, regardless of path, and records the last path requested.
class _FakeAssetReader implements AssetReader {
  _FakeAssetReader(this.payload);

  String payload;
  String? lastRequestedPath;

  @override
  Future<String> readString(String path) async {
    lastRequestedPath = path;
    return payload;
  }
}

// --- Seed fixtures -------------------------------------------------------

/// Builds a catalog-seed JSON string in the exact shape the loader parses.
String seedJson({
  required int version,
  List<Map<String, dynamic>>? exercises,
  List<Map<String, dynamic>>? plans,
  List<Map<String, dynamic>>? items,
}) =>
    jsonEncode({
      'version': version,
      'exercises': exercises ?? [_ex1, _ex2],
      'plans': plans ?? [_plan1],
      'plan_items': items ?? [_item1, _item2],
    });

// Full row — exercises every required + optional exercise field.
const _ex1 = {
  'id': 'ex-1',
  'name': 'Air Squat',
  'muscle_groups': ['quads', 'glutes'],
  'equipment': 'none',
  'difficulty': 'beginner',
  'instructions': 'Stand tall, sit the hips back, drive up.',
  'video_url': 'https://cdn.fitvoice.app/v/squat.mp4',
  'thumb_url': 'https://cdn.fitvoice.app/t/squat.jpg',
  'is_premium': false,
  'updated_at': '2026-01-01T00:00:00.000Z',
};

// Minimal row — omits video_url/thumb_url/is_premium to cover the
// Value.absentIfNull / default paths in the loader.
const _ex2 = {
  'id': 'ex-2',
  'name': 'Push-up',
  'muscle_groups': ['chest', 'triceps'],
  'equipment': 'none',
  'difficulty': 'beginner',
  'instructions': 'Plank, lower under control, press back up.',
  'updated_at': '2026-01-01T00:00:00.000Z',
};

const _plan1 = {
  'id': 'plan-1',
  'name': 'Starter 3-Day',
  'description': 'Full-body beginner plan.',
  'level': 'beginner',
  'goal': 'general_fitness',
  'days_per_week': 3,
  'is_premium': false,
  'schedule_json': null, // -> absent
  'updated_at': '2026-01-01T00:00:00.000Z',
};

// reps-scheme item; omits work/rest/superset/notes.
const _item1 = {
  'id': 'pi-1',
  'plan_id': 'plan-1',
  'day_index': 0,
  'order_index': 0,
  'exercise_id': 'ex-1',
  'scheme_type': 'reps',
  'sets': 3,
  'reps': 12,
  'updated_at': '2026-01-01T00:00:00.000Z',
};

// time-scheme item; omits sets/reps. Both enum names ('reps','time') are
// real SchemeType values.
const _item2 = {
  'id': 'pi-2',
  'plan_id': 'plan-1',
  'day_index': 0,
  'order_index': 1,
  'exercise_id': 'ex-2',
  'scheme_type': 'time',
  'work_seconds': 40,
  'rest_seconds': 20,
  'superset_group': 1,
  'notes': 'Slow eccentric.',
  'updated_at': '2026-01-01T00:00:00.000Z',
};
