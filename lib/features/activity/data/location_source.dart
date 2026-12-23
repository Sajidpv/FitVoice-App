import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:injectable/injectable.dart';

typedef Fix = ({double lat, double lng, double accuracy, DateTime at});

/// GPS, used only while a walk or run is being tracked.
abstract class LocationSource {
  /// Whether it can be used, asking the user if needed.
  Future<bool> askPermission();
  Future<bool> allowed();

  /// Goes on with the screen off; Android shows a notification meanwhile.
  Stream<Fix> watch();
}

@LazySingleton(as: LocationSource)
class GpsLocationSource implements LocationSource {
  static bool _fine(LocationPermission p) =>
      p == LocationPermission.always || p == LocationPermission.whileInUse;

  @override
  Future<bool> allowed() async {
    try {
      return await Geolocator.isLocationServiceEnabled() &&
          _fine(await Geolocator.checkPermission());
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> askPermission() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      return _fine(permission) && await Geolocator.isLocationServiceEnabled();
    } catch (_) {
      return false;
    }
  }

  @override
  Stream<Fix> watch() => Geolocator.getPositionStream(
        locationSettings: kIsWeb
            ? WebSettings(accuracy: LocationAccuracy.best)
            : defaultTargetPlatform == TargetPlatform.android
            ? AndroidSettings(
                accuracy: LocationAccuracy.best,
                intervalDuration: const Duration(seconds: 2),
                foregroundNotificationConfig:
                    const ForegroundNotificationConfig(
                  notificationTitle: 'Tracking your route',
                  notificationText: 'Open FitVoice to pause or finish.',
                  notificationChannelName: 'Route tracking',
                  notificationIcon: AndroidResource(
                    name: 'ic_notification',
                    defType: 'drawable',
                  ),
                  enableWakeLock: true,
                  setOngoing: true,
                ),
              )
            : AppleSettings(
                accuracy: LocationAccuracy.best,
                activityType: ActivityType.fitness,
              ),
      ).map(
        (p) => (
          lat: p.latitude,
          lng: p.longitude,
          accuracy: p.accuracy,
          at: p.timestamp.toLocal(),
        ),
      );
}
