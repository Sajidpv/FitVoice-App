import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:injectable/injectable.dart';

import 'reminder_service.dart';

/// Messages sent from a server through Firebase. Starts only once the app
/// has a Firebase project; until then reminders still work without it.
@lazySingleton
class PushService {
  PushService(this._reminders);

  final ReminderService _reminders;

  /// Everyone with notifications on. Send to it from the Firebase console.
  static const topic = 'everyone';

  Future<void> start({required void Function() onOpen}) async {
    final messaging = FirebaseMessaging.instance;
    // Never prompts here; the user is asked when turning reminders on.
    final settings = await messaging.getNotificationSettings();
    if (settings.authorizationStatus != AuthorizationStatus.authorized) return;

    // The system shows messages itself unless the app is open.
    FirebaseMessaging.onMessage.listen((message) {
      final n = message.notification;
      if (n == null) return;
      _reminders.showNow(title: n.title ?? 'FitVoice', body: n.body ?? '');
    });
    FirebaseMessaging.onMessageOpenedApp.listen((_) => onOpen());
    await messaging.subscribeToTopic(topic);
  }
}
