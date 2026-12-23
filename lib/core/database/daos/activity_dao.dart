import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'activity_dao.g.dart';

@DriftAccessor(tables: [ActivityDays, Walks, Todos, DiaryEntries, SleepNights])
class ActivityDao extends DatabaseAccessor<AppDatabase>
    with _$ActivityDaoMixin {
  ActivityDao(super.db);

  Stream<List<ActivityDay>> watchDaysFrom(String day) =>
      (select(activityDays)..where((t) => t.day.isBiggerOrEqualValue(day)))
          .watch();

  Stream<List<Walk>> watchWalksFrom(DateTime from) => (select(walks)
        ..where((t) => t.startedAt.isBiggerOrEqualValue(from))
        ..orderBy([(t) => OrderingTerm.desc(t.startedAt)]))
      .watch();

  Future<List<Walk>> trackedWalksBetween(DateTime from, DateTime to) =>
      (select(walks)
            ..where(
              (t) =>
                  t.isAutomatic.equals(false) &
                  t.startedAt.isSmallerThanValue(to) &
                  t.endedAt.isBiggerThanValue(from),
            ))
          .get();

  Future<Walk?> walkById(String id) =>
      (select(walks)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<void> addWalk(WalksCompanion walk) =>
      into(walks).insertOnConflictUpdate(walk);

  Future<void> deleteWalk(String id) =>
      (delete(walks)..where((t) => t.id.equals(id))).go();

  /// Replaces what was worked out for one day, leaving tracked walks alone.
  Future<void> replaceDay(
    ActivityDaysCompanion day, {
    required DateTime from,
    required DateTime to,
    required List<WalksCompanion> automatic,
  }) =>
      transaction(() async {
        await into(activityDays).insertOnConflictUpdate(day);
        await (delete(walks)
              ..where(
                (t) =>
                    t.isAutomatic.equals(true) &
                    t.startedAt.isBiggerOrEqualValue(from) &
                    t.startedAt.isSmallerThanValue(to),
              ))
            .go();
        for (final walk in automatic) {
          await into(walks).insertOnConflictUpdate(walk);
        }
      });

  Stream<List<SleepNight>> watchSleepFrom(String day) => (select(sleepNights)
        ..where((t) => t.day.isBiggerOrEqualValue(day))
        ..orderBy([(t) => OrderingTerm.asc(t.day)]))
      .watch();

  Future<void> saveSleep(SleepNightsCompanion night) =>
      into(sleepNights).insertOnConflictUpdate(night);

  Stream<List<DiaryEntry>> watchDiaryFrom(String day) => (select(diaryEntries)
        ..where((t) => t.day.isBiggerOrEqualValue(day))
        ..orderBy([(t) => OrderingTerm.asc(t.at)]))
      .watch();

  Future<void> addDiary(DiaryEntriesCompanion entry) =>
      into(diaryEntries).insertOnConflictUpdate(entry);

  Future<void> deleteDiary(String id) =>
      (delete(diaryEntries)..where((t) => t.id.equals(id))).go();

  Stream<List<Todo>> watchTodos() =>
      (select(todos)..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).watch();

  Future<void> addTodo(TodosCompanion todo) => into(todos).insert(todo);

  Future<void> setTodoDone(String id, String? day) =>
      (update(todos)..where((t) => t.id.equals(id)))
          .write(TodosCompanion(doneOn: Value(day)));

  Future<void> deleteTodo(String id) =>
      (delete(todos)..where((t) => t.id.equals(id))).go();
}
