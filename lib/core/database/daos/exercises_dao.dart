import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'exercises_dao.g.dart';

@DriftAccessor(tables: [Exercises])
class ExercisesDao extends DatabaseAccessor<AppDatabase>
    with _$ExercisesDaoMixin {
  ExercisesDao(super.db);

  Stream<List<Exercise>> watchAll() =>
      (select(exercises)..orderBy([(t) => OrderingTerm.asc(t.name)])).watch();

  Future<Exercise?> getById(String id) =>
      (select(exercises)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<int> countAll() async {
    final c = exercises.id.count();
    final row = await (selectOnly(exercises)..addColumns([c])).getSingle();
    return row.read(c) ?? 0;
  }

  /// Catalog pulls and asset seeding are upserts — `updated_at` from the
  /// source wins; local rows are never authoritative for catalog data.
  Future<void> upsertAll(List<ExercisesCompanion> rows) =>
      batch((b) => b.insertAllOnConflictUpdate(exercises, rows));
}
