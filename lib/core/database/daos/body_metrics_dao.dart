import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../app_database.dart';
import '../tables.dart';

part 'body_metrics_dao.g.dart';

@DriftAccessor(tables: [BodyMetrics])
class BodyMetricsDao extends DatabaseAccessor<AppDatabase>
    with _$BodyMetricsDaoMixin {
  BodyMetricsDao(super.db);

  Future<void> insertMetric(BodyMetricsCompanion metric) =>
      into(bodyMetrics).insert(metric);

  /// Weight stays on the phone, so it is never marked for syncing.
  Future<void> addWeight(double kg, DateTime at) => insertMetric(
        BodyMetricsCompanion.insert(
          id: const Uuid().v4(),
          type: 'weight',
          value: kg,
          unit: 'kg',
          recordedAt: at,
          updatedAt: at,
          syncStatus: const Value(SyncStatus.synced),
        ),
      );

  /// Like weight, never marked for syncing.
  Future<void> addPulse(int bpm, DateTime at) => insertMetric(
        BodyMetricsCompanion.insert(
          id: const Uuid().v4(),
          type: 'heart_rate',
          value: bpm.toDouble(),
          unit: 'bpm',
          recordedAt: at,
          updatedAt: at,
          syncStatus: const Value(SyncStatus.synced),
        ),
      );

  Stream<List<BodyMetric>> watchByType(String type) => (select(bodyMetrics)
        ..where((t) => t.type.equals(type) & t.deleted.equals(false))
        ..orderBy([(t) => OrderingTerm.asc(t.recordedAt)]))
      .watch();
}
