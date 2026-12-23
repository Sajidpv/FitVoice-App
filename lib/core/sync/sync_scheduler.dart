import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:injectable/injectable.dart';
import 'package:workmanager/workmanager.dart';

import '../auth/auth_service.dart';
import '../di/injection.dart';
import 'sync_engine.dart';

const String _periodicSyncTask = 'fitvoice.sync.periodic';
const String _periodicSyncName = 'fitvoice-periodic-sync';

/// WorkManager entry point. Runs in a FRESH background isolate, so it must
/// re-initialise the binding, Firebase, and DI from scratch — nothing from the
/// UI isolate is shared. Returning false asks WorkManager to retry with
/// backoff.
@pragma('vm:entry-point')
void syncCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    await Firebase.initializeApp();
    await configureDependencies();
    try {
      await getIt<AuthService>().ensureSignedIn();
      final engine = getIt<SyncEngine>();
      await engine.drainOnce();
      await engine.pullUserData();
      return true;
    } catch (_) {
      return false;
    }
  });
}

/// Schedules background sync (TDD §4). WorkManager only fires when its network
/// constraint is met, so drains/pulls don't run offline. Android honours the
/// 15-minute minimum period; iOS runs these as best-effort BGTasks (the task
/// identifiers must be declared in Info.plist).
@lazySingleton
class SyncScheduler {
  Future<void> initialise() =>
      Workmanager().initialize(syncCallbackDispatcher);

  Future<void> schedulePeriodicSync() => Workmanager().registerPeriodicTask(
        _periodicSyncName,
        _periodicSyncTask,
        frequency: const Duration(minutes: 15),
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
        backoffPolicy: BackoffPolicy.exponential,
      );

  Future<void> cancel() =>
      Workmanager().cancelByUniqueName(_periodicSyncName);
}
