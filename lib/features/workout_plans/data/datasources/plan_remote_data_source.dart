import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:drift/drift.dart' show Value;
import 'package:injectable/injectable.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/tables.dart';

/// A delta of catalog content pulled from Firestore, expressed directly as
/// drift companions ready to upsert. drift is the model of record (TDD §1),
/// so the remote layer maps straight into it rather than introducing a
/// parallel DTO hierarchy.
class CatalogDelta {
  const CatalogDelta({
    this.exercises = const [],
    this.plans = const [],
    this.planItems = const [],
    this.maxUpdatedAt,
  });

  final List<ExercisesCompanion> exercises;
  final List<PlansCompanion> plans;
  final List<PlanItemsCompanion> planItems;

  /// The newest `updatedAt` across everything in this delta — the repository
  /// advances its checkpoint to this after applying.
  final DateTime? maxUpdatedAt;

  bool get isEmpty =>
      exercises.isEmpty && plans.isEmpty && planItems.isEmpty;
}

/// Reads the built-in catalog from Firestore (TDD §4). This is the *only*
/// remote read in the plans feature, and it is one-way down: it never writes
/// to Firestore. Behind an interface so the repository is testable without
/// Firebase.
///
/// Expected Firestore shape (camelCase fields, `updatedAt` as Timestamp):
///   catalog/meta                    -> { version: int }
///   plans/{id}    -> { name, description, level, goal, daysPerWeek,
///                      isPremium, scheduleJson, updatedAt, items: [ ... ] }
///   exercises/{id}-> { name, muscleGroups: [..], equipment, difficulty,
///                      instructions, videoUrl, thumbUrl, isPremium, updatedAt }
abstract class PlanRemoteDataSource {
  /// The catalog manifest version (`catalog/meta.version`), or null if the
  /// manifest doc is missing.
  Future<int?> fetchCatalogVersion();

  /// Catalog rows changed since [checkpoint]. The premium slice is included
  /// only when [includePremium] is true — the repository derives that solely
  /// from the EntitlementService; it is never a caller-supplied premium flag.
  Future<CatalogDelta> fetchCatalogSince(
    DateTime checkpoint, {
    required bool includePremium,
  });
}

@LazySingleton(as: PlanRemoteDataSource)
class FirestorePlanRemoteDataSource implements PlanRemoteDataSource {
  FirestorePlanRemoteDataSource();

  // Firebase accessed lazily (not in the constructor) so DI resolution does
  // not require Firebase.initializeApp() to have run.
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  @override
  Future<int?> fetchCatalogVersion() async {
    final doc = await _db.collection('catalog').doc('meta').get();
    final data = doc.data();
    final version = data?['version'];
    return version is num ? version.toInt() : null;
  }

  @override
  Future<CatalogDelta> fetchCatalogSince(
    DateTime checkpoint, {
    required bool includePremium,
  }) async {
    final since = Timestamp.fromDate(checkpoint);

    // NOTE: combining an inequality on `updatedAt` with an equality on
    // `isPremium` requires a composite index (isPremium ASC, updatedAt ASC)
    // deployed in Firestore.
    final exerciseSnap =
        await _withPremiumFilter(_db.collection('exercises'), since, includePremium)
            .get();
    final planSnap =
        await _withPremiumFilter(_db.collection('plans'), since, includePremium)
            .get();

    DateTime? maxUpdated;
    void track(DateTime? dt) {
      if (dt != null && (maxUpdated == null || dt.isAfter(maxUpdated!))) {
        maxUpdated = dt;
      }
    }

    final exercises = <ExercisesCompanion>[];
    for (final doc in exerciseSnap.docs) {
      final data = doc.data();
      final updatedAt = _dateTime(data['updatedAt']);
      track(updatedAt);
      exercises.add(_exerciseCompanion(doc.id, data, updatedAt));
    }

    final plans = <PlansCompanion>[];
    final planItems = <PlanItemsCompanion>[];
    for (final doc in planSnap.docs) {
      final data = doc.data();
      final updatedAt = _dateTime(data['updatedAt']);
      track(updatedAt);
      plans.add(_planCompanion(doc.id, data, updatedAt));
      final items = (data['items'] as List?)?.cast<Map<String, dynamic>>() ??
          const <Map<String, dynamic>>[];
      for (final it in items) {
        planItems.add(_planItemCompanion(doc.id, it));
      }
    }

    return CatalogDelta(
      exercises: exercises,
      plans: plans,
      planItems: planItems,
      maxUpdatedAt: maxUpdated,
    );
  }

  Query<Map<String, dynamic>> _withPremiumFilter(
    CollectionReference<Map<String, dynamic>> col,
    Timestamp since,
    bool includePremium,
  ) {
    Query<Map<String, dynamic>> q = col.where('updatedAt', isGreaterThan: since);
    if (!includePremium) {
      q = q.where('isPremium', isEqualTo: false);
    }
    return q;
  }

  ExercisesCompanion _exerciseCompanion(
    String id,
    Map<String, dynamic> d,
    DateTime updatedAt,
  ) =>
      ExercisesCompanion.insert(
        id: id,
        name: d['name'] as String,
        muscleGroupsJson: _encodeStringList(d['muscleGroups']),
        equipment: d['equipment'] as String? ?? '',
        difficulty: d['difficulty'] as String? ?? '',
        instructions: d['instructions'] as String? ?? '',
        videoUrl: Value.absentIfNull(d['videoUrl'] as String?),
        thumbUrl: Value.absentIfNull(d['thumbUrl'] as String?),
        isPremium: Value(d['isPremium'] as bool? ?? false),
        updatedAt: updatedAt,
      );

  PlansCompanion _planCompanion(
    String id,
    Map<String, dynamic> d,
    DateTime updatedAt,
  ) =>
      PlansCompanion.insert(
        id: id,
        name: d['name'] as String,
        description: Value(d['description'] as String? ?? ''),
        level: d['level'] as String? ?? '',
        goal: d['goal'] as String? ?? '',
        daysPerWeek: (d['daysPerWeek'] as num?)?.toInt() ?? 0,
        isPremium: Value(d['isPremium'] as bool? ?? false),
        scheduleJson: Value.absentIfNull(d['scheduleJson'] as String?),
        updatedAt: updatedAt,
        // Catalog content is one-way down — born synced, never queued.
        syncStatus: const Value(SyncStatus.synced),
      );

  PlanItemsCompanion _planItemCompanion(String planId, Map<String, dynamic> d) =>
      PlanItemsCompanion.insert(
        id: d['id'] as String,
        planId: planId,
        dayIndex: (d['dayIndex'] as num?)?.toInt() ?? 0,
        orderIndex: (d['orderIndex'] as num?)?.toInt() ?? 0,
        exerciseId: d['exerciseId'] as String,
        schemeType: SchemeType.values.byName(d['schemeType'] as String),
        sets: Value.absentIfNull((d['sets'] as num?)?.toInt()),
        reps: Value.absentIfNull((d['reps'] as num?)?.toInt()),
        workSeconds: Value.absentIfNull((d['workSeconds'] as num?)?.toInt()),
        restSeconds: Value.absentIfNull((d['restSeconds'] as num?)?.toInt()),
        supersetGroup: Value.absentIfNull((d['supersetGroup'] as num?)?.toInt()),
        notes: Value.absentIfNull(d['notes'] as String?),
        updatedAt: _dateTime(d['updatedAt']),
        syncStatus: const Value(SyncStatus.synced),
      );

  String _encodeStringList(Object? raw) {
    final list = (raw as List?)?.map((e) => e.toString()).toList() ??
        const <String>[];
    // Stored as a JSON array string in drift (matches the seed format).
    return '[${list.map((s) => '"$s"').join(',')}]';
  }

  DateTime _dateTime(Object? v) {
    if (v is Timestamp) return v.toDate();
    if (v is String) return DateTime.parse(v);
    if (v is DateTime) return v;
    // Missing timestamp on a catalog row is a data defect; epoch keeps the
    // delta logic total rather than throwing mid-pull.
    return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  }
}
