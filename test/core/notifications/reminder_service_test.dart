import 'package:fitvoice/core/notifications/reminder_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

void main() {
  setUpAll(tz.initializeTimeZones);

  test('picks later today, or the same day next week once it has passed', () {
    final india = tz.getLocation('Asia/Kolkata');
    // A Tuesday, 17:00.
    final now = tz.TZDateTime(india, 2026, 12, 22, 17);
    final tonight = nextReminder(now, DateTime.tuesday, 18 * 60);
    expect(tonight, tz.TZDateTime(india, 2026, 12, 22, 18));
    final nextWeek = nextReminder(now, DateTime.tuesday, 16 * 60 + 30);
    expect(nextWeek, tz.TZDateTime(india, 2026, 12, 29, 16, 30));
    final monday = nextReminder(now, DateTime.monday, 7 * 60);
    expect(monday, tz.TZDateTime(india, 2026, 12, 28, 7));
  });
}
