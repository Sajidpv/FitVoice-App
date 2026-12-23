import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:fitvoice/app.dart';
import 'package:fitvoice/core/auth/auth_service.dart';
import 'package:fitvoice/core/database/app_database.dart';
import 'package:fitvoice/core/database/seed/catalog_seed_loader.dart';
import 'package:fitvoice/core/di/injection.dart';
import 'package:fitvoice/core/notifications/push_service.dart';
import 'package:fitvoice/core/notifications/reminder_service.dart';
import 'package:fitvoice/core/services/entitlement_service.dart';
import 'package:fitvoice/core/settings/workout_preferences_store.dart';
import 'package:fitvoice/core/sync/sync_engine.dart';
import 'package:fitvoice/core/sync/sync_scheduler.dart';
import 'package:fitvoice/core/utils/browser_storage.dart';
import 'package:fitvoice/features/activity/data/home_widget.dart';
import 'package:fitvoice/features/profile/profile_service.dart';
import 'package:fitvoice/router.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';

Future<void> main() async {
  usePathUrlStrategy();
  // So that refresh and back work on pages opened from another one.
  GoRouter.optionURLReflectsImperativeAPIs = kIsWeb;
  WidgetsFlutterBinding.ensureInitialized();

  // Only local work happens before the first frame, so the app opens offline
  // and without any Firebase or RevenueCat setup.
  await configureDependencies();
  await getIt<CatalogSeedLoader>().seedIfNeeded();

  _keepSplashUntilReady();
  runApp(const FitVoiceApp());

  getIt<HomeWidgets>().opened.listen(_openFromWidget);
  if (kIsWeb) {
    unawaited(_optional('Safe storage', keepBrowserData));
  } else {
    unawaited(_optional('Reminders', _startReminders));
  }
  unawaited(_optional('Purchases', getIt<EntitlementService>().configure));
  unawaited(_optional('Cloud sync', _startSync));
}

/// Where to go first is looked up in the database. Without this there would be
/// an empty screen between the splash and the first page.
void _keepSplashUntilReady() {
  final binding = WidgetsBinding.instance..deferFirstFrame();
  var waiting = true;
  void show() {
    if (!waiting) return;
    waiting = false;
    binding.allowFirstFrame();
  }

  appRouter.routerDelegate.addListener(show);
  Timer(const Duration(seconds: 4), show);
}

/// Only these, so nothing outside the app can open an arbitrary screen.
void _openFromWidget(String route) {
  const allowed = {'/', '/walk', '/food'};
  if (!allowed.contains(route)) return;
  appRouter.go('/');
  if (route != '/') appRouter.push(route);
}

void _openToday() => appRouter.go('/');

/// From a reminder: the workout chosen for that time.
Future<void> _openPlan(String? planId) async {
  appRouter.go('/');
  if (planId == null) return;
  final id = planId.isEmpty ? ProfileService.planId : planId;
  // There may be no plan yet, or it may have been deleted since.
  if (await getIt<AppDatabase>().plansDao.getById(id) == null) return;
  unawaited(appRouter.push('/plans/view?planId=$id'));
}

Future<void> _startReminders() async {
  final reminders = getIt<ReminderService>();
  await reminders.start(onOpen: _openPlan);
  // Again on every launch, in case the phone changed time zone.
  await reminders.apply(await getIt<WorkoutPreferencesStore>().load());
}

Future<void> _startSync() async {
  // The web needs its own Firebase settings, passed to initializeApp. Until
  // there are some, do not download Firebase for nothing.
  if (kIsWeb) return;
  await Firebase.initializeApp();
  unawaited(
    _optional(
      'Push',
      () => getIt<PushService>().start(onOpen: _openToday),
    ),
  );
  final engine = getIt<SyncEngine>()..start();
  await getIt<AuthService>().ensureSignedIn();
  engine.startRealtimeSync();
  await engine.drainOnce();
  await engine.pullUserData();

  final scheduler = getIt<SyncScheduler>();
  await scheduler.initialise();
  await scheduler.schedulePeriodicSync();
}

/// Runs a service the app can live without, logging why it did not start.
Future<void> _optional(String name, Future<void> Function() start) async {
  try {
    await start();
  } catch (error) {
    debugPrint('$name is off: $error');
  }
}
