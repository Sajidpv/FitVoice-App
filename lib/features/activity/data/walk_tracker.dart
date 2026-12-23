import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart' show PermissionDeniedException;
import 'package:injectable/injectable.dart';

import '../../../core/database/app_database.dart';
import '../../../core/services/clock_service.dart';
import '../../../core/settings/workout_preferences_store.dart';
import '../domain/tracked_walk.dart';
import '../domain/route.dart';
import 'activity_service.dart';
import 'location_source.dart';
import 'step_source.dart';

/// The walk or run the user asked to track, if there is one. Every change is
/// stored, so closing the app does not lose it.
@lazySingleton
class WalkTracker extends ChangeNotifier {
  WalkTracker(
    this._db,
    this._source,
    this._activity,
    this._clock,
    this._location,
    this._preferences,
  );

  static const _routeKey = 'walk.route';

  static const _key = 'walk.open';

  final AppDatabase _db;
  final StepSource _source;
  final ActivityService _activity;
  final ClockService _clock;
  final LocationSource _location;
  final WorkoutPreferencesStore _preferences;

  TrackedWalk? _walk;
  StreamSubscription<int>? _steps;
  bool _hasSensor = false;

  StreamSubscription<Fix>? _fixes;
  WalkRoute _route = WalkRoute();

  TrackedWalk? get walk => _walk;

  WalkRoute get route => _route;
  bool get mapsRoute => _fixes != null;

  /// Turns GPS on for this and later walks. False if it is not allowed.
  Future<bool> mapRoute() async {
    if (!await _location.askPermission()) return false;
    await _preferences.update((p) => p.copyWith(trackRoute: true));
    await _follow();
    return mapsRoute;
  }

  Future<void> stopMapping() async {
    await _preferences.update((p) => p.copyWith(trackRoute: false));
    await _fixes?.cancel();
    _fixes = null;
    _route.lift();
    notifyListeners();
  }

  Future<void> _follow() async {
    if (_fixes != null || _walk == null) return;
    if (!(await _preferences.load()).trackRoute) return;
    if (!await _location.allowed() || _walk == null) return;
    _fixes = _location.watch().listen(
      (fix) {
        if (_walk?.isPaused ?? true) return;
        final kept =
            _route.add(fix.lat, fix.lng, fix.at, accuracy: fix.accuracy);
        if (!kept) return;
        notifyListeners();
        // Now and then is enough: at worst a minute is lost.
        if (_route.points.length % 10 == 0) unawaited(_saveRoute());
      },
      onError: (Object error) {
        // Losing the signal for a moment is normal, e.g. between buildings.
        // The route itself notices when it was gone for long.
        if (error is! PermissionDeniedException) return;
        _route.lift();
        unawaited(_fixes?.cancel());
        _fixes = null;
        notifyListeners();
      },
      onDone: () {
        _fixes = null;
        _route.lift();
        notifyListeners();
      },
    );
    notifyListeners();
  }

  Future<void> _saveRoute() =>
      _db.settingsDao.setValue(_routeKey, _route.encode());

  /// False when only time can be tracked.
  bool get countsSteps => _hasSensor;
  Duration get elapsed => _walk?.elapsed(_clock.now()) ?? Duration.zero;

  /// Picks up a walk left running when the app was closed.
  Future<void> restore() async {
    if (_walk != null) return;
    final open = TrackedWalk.decode(await _db.settingsDao.getValue(_key));
    if (open == null || _walk != null) return;
    _route = WalkRoute.decode(await _db.settingsDao.getValue(_routeKey)) ??
        WalkRoute();
    _route.lift();
    await _set(open);
    await _listen();
    await _follow();
  }

  Future<void> start({required bool isRun}) async {
    await restore();
    if (_walk != null) return;
    // Without the permission the time is still tracked.
    try {
      await _source.askPermission();
    } catch (_) {}
    _route = WalkRoute();
    await _saveRoute();
    await _set(TrackedWalk.start(_clock.now(), isRun: isRun));
    await _listen();
    await _follow();
  }

  Future<void> pause() {
    _route.lift();
    return _change((w) => w.pause(_clock.now()));
  }

  Future<void> resume() => _change((w) => w.resume(_clock.now()));

  /// Saves the walk. Returns null if it was too short to be worth keeping.
  Future<TrackedWalk?> finish() async {
    final done = _walk;
    if (done == null) return null;
    await _steps?.cancel();
    _steps = null;
    await _fixes?.cancel();
    _fixes = null;
    final route = _route;
    _route = WalkRoute();
    await _db.settingsDao.setValue(_routeKey, '');
    final now = _clock.now();
    final moving = done.elapsed(now);
    await _set(null);
    if (moving < const Duration(minutes: 1)) return null;
    await _activity.saveWalk(
      startedAt: done.startedAt,
      endedAt: now,
      moving: moving,
      steps: done.steps,
      isRun: done.isRun,
      route: route.metres >= 50 ? route : null,
    );
    return done.pause(now);
  }

  Future<void> _listen() async {
    final support = await _source.support();
    _hasSensor = support.live && support.permission;
    if (_hasSensor) {
      await _steps?.cancel();
      _steps = _source.liveCount().listen(
            (count) => _change((w) => w.counted(count)),
            onError: (Object _) => _hasSensor = false,
          );
    }
    notifyListeners();
  }

  Future<void> _change(TrackedWalk Function(TrackedWalk) change) async {
    final walk = _walk;
    if (walk != null) await _set(change(walk));
  }

  Future<void> _set(TrackedWalk? walk) async {
    _walk = walk;
    notifyListeners();
    await _db.settingsDao.setValue(_key, walk?.encode() ?? '');
  }
}
