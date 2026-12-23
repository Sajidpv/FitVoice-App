import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:injectable/injectable.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../settings/workout_preferences.dart';

/// Workout reminders, scheduled by the phone itself: no account, no server.
abstract class ReminderService {
  /// [onOpen] runs when the user taps a notification, also when that is what
  /// started the app, with the plan it was about.
  Future<void> start({required void Function(String? planId) onOpen});

  /// Whether notifications may be shown, asking the user if needed.
  Future<bool> askPermission();

  /// Makes the scheduled reminders match [preferences].
  Future<void> apply(WorkoutPreferences preferences);

  Future<void> showNow({required String title, required String body});
}

/// The next time [weekday] comes round at [minute] past midnight.
tz.TZDateTime nextReminder(tz.TZDateTime now, int weekday, int minute) {
  var at = tz.TZDateTime(
    now.location,
    now.year,
    now.month,
    now.day,
    minute ~/ 60,
    minute % 60,
  );
  while (at.weekday != weekday || !at.isAfter(now)) {
    at = tz.TZDateTime(
      now.location,
      at.year,
      at.month,
      at.day + 1,
      minute ~/ 60,
      minute % 60,
    );
  }
  return at;
}

@LazySingleton(as: ReminderService)
class LocalReminderService implements ReminderService {
  final _plugin = FlutterLocalNotificationsPlugin();
  static const _pushId = 100;

  /// Android fixes a channel's sound when it is first made, so each choice
  /// has a channel of its own.
  static NotificationDetails _details(ReminderSound sound) =>
      NotificationDetails(
        android: AndroidNotificationDetails(
          'workout_reminders_${sound.name}',
          switch (sound) {
            ReminderSound.chime => 'Workout reminders, FitVoice sound',
            ReminderSound.phone => 'Workout reminders, phone sound',
            ReminderSound.silent => 'Workout reminders, silent',
          },
          channelDescription: 'Reminders at the times you choose',
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
          playSound: sound != ReminderSound.silent,
          sound: sound == ReminderSound.chime
              ? const RawResourceAndroidNotificationSound('reminder')
              : null,
        ),
        iOS: DarwinNotificationDetails(
          presentSound: sound != ReminderSound.silent,
        ),
      );

  @override
  Future<void> start({required void Function(String? planId) onOpen}) async {
    tz.initializeTimeZones();
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (_) {
      // Unknown zone name: match the phone's current offset instead.
      final offset = DateTime.now().timeZoneOffset;
      tz.setLocalLocation(
        tz.timeZoneDatabase.locations.values.firstWhere(
          (l) => tz.TZDateTime.now(l).timeZoneOffset == offset,
          orElse: () => tz.UTC,
        ),
      );
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
        iOS: DarwinInitializationSettings(
          // Asked for when the user turns reminders on, not at launch.
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (r) => onOpen(_plan(r.payload)),
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      onOpen(_plan(launch!.notificationResponse?.payload));
    }
  }

  @override
  Future<bool> askPermission() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(alert: true, sound: true) ?? false;
  }

  @override
  Future<void> apply(WorkoutPreferences preferences) async {
    // Numbers 1 to 7 were used before there could be several times.
    for (var id = 1; id < 10 * (WorkoutPreferences.maxTimes + 1); id++) {
      await _plugin.cancel(id: id);
    }
    final details = _details(preferences.reminderSound);
    for (final (i, time) in preferences.times.indexed) {
      for (final day in time.days) {
        await _plugin.zonedSchedule(
          id: 10 * (i + 1) + day,
          title: '${time.partOfDay} workout',
          body: 'Tap to start, or say “start my workout”.',
          payload: 'plan:${time.planId ?? ''}',
          scheduledDate: nextReminder(
            tz.TZDateTime.now(tz.local),
            day,
            time.minute,
          ),
          notificationDetails: details,
          // Exact alarms need a special permission; a few minutes either way
          // is fine for a reminder.
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        );
      }
    }
    _sound = preferences.reminderSound;
  }

  ReminderSound _sound = ReminderSound.chime;

  /// "plan:" alone is the user's own plan; anything else opens Today.
  static String? _plan(String? payload) =>
      payload != null && payload.startsWith('plan:')
          ? payload.substring('plan:'.length)
          : null;

  @override
  Future<void> showNow({required String title, required String body}) =>
      _plugin.show(
        id: _pushId,
        title: title,
        body: body,
        notificationDetails: _details(_sound),
      );
}
