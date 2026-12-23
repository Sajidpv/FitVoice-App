import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'daos/activity_dao.dart';
import 'daos/body_metrics_dao.dart';
import 'daos/exercises_dao.dart';
import 'daos/plans_dao.dart';
import 'daos/sessions_dao.dart';
import 'daos/settings_dao.dart';
import 'daos/sync_queue_dao.dart';
import 'tables.dart';

part 'app_database.g.dart';

/// drift is the offline source of truth (TDD §1/§4). All reads in the app
/// hit this database; Firestore only feeds it (catalog pull) or drains
/// from it (sync queue).
@DriftDatabase(
  tables: [
    Exercises,
    Plans,
    PlanItems,
    WorkoutSessions,
    SetLogs,
    BodyMetrics,
    ActivityDays,
    Walks,
    Todos,
    DiaryEntries,
    SleepNights,
    SyncQueue,
    AppSettings,
  ],
  daos: [
    ExercisesDao,
    PlansDao,
    SessionsDao,
    BodyMetricsDao,
    ActivityDao,
    SyncQueueDao,
    SettingsDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// Lets browsers keep the web files; set by `tool/build_web.py`.
  static const _version = '?v=${String.fromEnvironment('FILES_VERSION')}';

  /// Inject any executor — tests pass `NativeDatabase.memory()`.
  AppDatabase(super.e);

  /// Production database, file-backed in the app documents directory.
  /// On the web it is kept by the browser.
  factory AppDatabase.open() => AppDatabase(
        driftDatabase(
          name: 'fitvoice',
          web: DriftWebOptions(
            sqlite3Wasm: Uri.parse('sqlite3.wasm$_version'),
            driftWorker: Uri.parse('drift_worker.js$_version'),
          ),
        ),
      );

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async => m.createAll(),
        onUpgrade: (m, from, to) async {
          // Migration scaffolding: one case per future schema bump, applied
          // sequentially so any from→to path works. Each shipped version
          // gets a matching test in test/core/database/migrations/.
          for (var target = from + 1; target <= to; target++) {
            switch (target) {
              case 2:
                await m.createTable(activityDays);
                await m.createTable(walks);
                await m.createTable(todos);
                await m.createTable(diaryEntries);
              case 3:
                // Step 2 above already makes the walks table with these.
                if (from >= 2) {
                  await m.addColumn(walks, walks.metres);
                  await m.addColumn(walks, walks.route);
                }
                await m.createTable(sleepNights);
              default:
                break;
            }
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}
