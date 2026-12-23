import 'package:drift/drift.dart';

/// Set-scheme for a plan item (TDD §3: reps|time|amrap).
enum SchemeType { reps, time, amrap }

/// Lifecycle of a workout session. `incomplete` = user stopped early
/// (flows §4: "partial session saved as incomplete").
enum SessionStatus { inProgress, completed, incomplete }

/// Sync bookkeeping for two-way synced rows.
enum SyncStatus { pending, synced, failed }

/// Shared columns for every two-way synced table (TDD §3 rules):
/// client-generated UUID PK, `updated_at` on every write, soft-delete
/// tombstone, sync status.
mixin SyncColumns on Table {
  TextColumn get id => text()(); // client-generated UUID v4
  DateTimeColumn get updatedAt => dateTime()();
  TextColumn get syncStatus =>
      textEnum<SyncStatus>().withDefault(Constant(SyncStatus.pending.name))();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Catalog content — one-way down from Firestore (TDD §4), so no
/// tombstone/sync_status; `updated_at` supports delta pulls.
class Exercises extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get muscleGroupsJson => text()(); // JSON array of group names
  TextColumn get equipment => text()();
  TextColumn get difficulty => text()();
  TextColumn get instructions => text()();
  TextColumn get videoUrl => text().nullable()();
  TextColumn get videoLocalPath => text().nullable()(); // set by video cache
  TextColumn get thumbUrl => text().nullable()();
  BoolColumn get isPremium => boolean().withDefault(const Constant(false))();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class Plans extends Table with SyncColumns {
  TextColumn get name => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get level => text()();
  TextColumn get goal => text()();
  IntColumn get daysPerWeek => integer()();
  BoolColumn get isPremium => boolean().withDefault(const Constant(false))();
  BoolColumn get isCustom => boolean().withDefault(const Constant(false))();
  TextColumn get ownerUid => text().nullable()();
  TextColumn get scheduleJson => text().nullable()();
}

class PlanItems extends Table with SyncColumns {
  TextColumn get planId => text().references(Plans, #id)();
  IntColumn get dayIndex => integer()();
  IntColumn get orderIndex => integer()();
  TextColumn get exerciseId => text().references(Exercises, #id)();
  TextColumn get schemeType => textEnum<SchemeType>()();
  IntColumn get sets => integer().nullable()();
  IntColumn get reps => integer().nullable()();
  IntColumn get workSeconds => integer().nullable()();
  IntColumn get restSeconds => integer().nullable()();
  IntColumn get supersetGroup => integer().nullable()();
  TextColumn get notes => text().nullable()();
}

class WorkoutSessions extends Table with SyncColumns {
  TextColumn get planId => text().nullable().references(Plans, #id)();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get endedAt => dateTime().nullable()();
  TextColumn get status => textEnum<SessionStatus>()();

  /// Immutable snapshot written once at session close (TDD §3 rules);
  /// all other derived stats come from queries, never storage.
  RealColumn get totalVolume => real().nullable()();
  TextColumn get notes => text().nullable()();
}

class SetLogs extends Table with SyncColumns {
  TextColumn get sessionId => text().references(WorkoutSessions, #id)();
  TextColumn get planItemId => text().nullable().references(PlanItems, #id)();
  TextColumn get exerciseId => text().references(Exercises, #id)();
  IntColumn get setIndex => integer()();
  IntColumn get reps => integer().nullable()();
  RealColumn get weight => real().nullable()();
  IntColumn get durationSeconds => integer().nullable()();
  DateTimeColumn get completedAt => dateTime()();
}

/// Premium body measurements (TDD §3).
class BodyMetrics extends Table with SyncColumns {
  TextColumn get type => text()(); // weight | bodyfat | chest | ...
  RealColumn get value => real()();
  TextColumn get unit => text()();
  DateTimeColumn get recordedAt => dateTime()();
}

/// Steps and brisk minutes for one calendar day. This and the two tables
/// below stay on the phone: they are health data and are never synced.
class ActivityDays extends Table {
  TextColumn get day => text()(); // yyyy-mm-dd, local time
  IntColumn get steps => integer()();
  IntColumn get activeMinutes => integer()();

  @override
  Set<Column> get primaryKey => {day};
}

/// A walk or run, either started by the user or noticed in the step data.
class Walks extends Table {
  TextColumn get id => text()();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get endedAt => dateTime()();

  /// Time actually moving, without pauses.
  IntColumn get seconds => integer()();
  IntColumn get steps => integer()();
  BoolColumn get isRun => boolean()();
  BoolColumn get isAutomatic => boolean()();

  /// Measured by GPS; null when only steps are known.
  IntColumn get metres => integer().nullable()();
  TextColumn get route => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// What the user drank and ate. Phone only, like the tables above.
class DiaryEntries extends Table {
  TextColumn get id => text()();
  TextColumn get day => text()(); // yyyy-mm-dd
  TextColumn get kind => text()(); // water | meal | habit

  /// Millilitres for water, otherwise unused.
  IntColumn get amount => integer().withDefault(const Constant(0))();

  /// What was eaten, or which habit was kept.
  TextColumn get note => text().withDefault(const Constant(''))();
  DateTimeColumn get at => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A night's sleep, estimated by the phone. Phone only.
class SleepNights extends Table {
  TextColumn get day => text()(); // the day of waking, yyyy-mm-dd
  DateTimeColumn get asleepAt => dateTime()();
  DateTimeColumn get wokeAt => dateTime()();

  @override
  Set<Column> get primaryKey => {day};
}

/// The user's own to-dos. Workout and step to-dos are worked out, not stored.
class Todos extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();

  /// Comes back every day; otherwise it is done once.
  BoolColumn get daily => boolean()();

  /// The day it was last ticked off, yyyy-mm-dd.
  TextColumn get doneOn => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Outbound sync queue (TDD §4): append-only, drained in `seq` order.
class SyncQueue extends Table {
  IntColumn get seq => integer().autoIncrement()();
  // Not `tableName`: that would clash with drift's own Table.tableName.
  TextColumn get targetTable => text()();
  TextColumn get rowId => text()();
  TextColumn get op => text()(); // upsert | delete
  TextColumn get payloadJson => text()();
  DateTimeColumn get queuedAt => dateTime().withDefault(currentDateAndTime)();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
}

/// Key-value app settings (voice prefs, units, theme, seed version...).
class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}
