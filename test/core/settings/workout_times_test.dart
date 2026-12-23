import 'package:fitvoice/core/settings/workout_preferences.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('one reminder from an older version becomes one workout time', () {
    final p = WorkoutPreferences.decode(
      '{"coach":"full","coachVolume":1,"rest":"planned","voiceControl":true,'
      '"reminderDays":[1,3],"reminderMinute":390}',
    );
    expect(p.times, [
      const WorkoutTime(minute: 390, days: {1, 3}),
    ]);
  });

  test('several times survive storage, earliest first', () {
    final p = const WorkoutPreferences().copyWith(
      times: const [
        WorkoutTime(minute: 1080, days: {1, 2}, planId: 'plan-stretch-0001'),
        WorkoutTime(minute: 420, days: {2}),
      ],
      reminderSound: ReminderSound.phone,
    );
    final back = WorkoutPreferences.decode(p.encode());
    expect([for (final t in back.times) t.partOfDay], ['Morning', 'Evening']);
    expect(back.timesOn(1).single.planId, 'plan-stretch-0001');
    expect(back.timesOn(2), hasLength(2));
    expect(back.timesOn(5), isEmpty);
    expect(back.reminderSound, ReminderSound.phone);
  });

  test('animations are realistic once the sex is known, until chosen', () {
    const p = WorkoutPreferences();
    expect(p.figureFor(sexKnown: true), FigureStyle.human);
    expect(p.figureFor(sexKnown: false), FigureStyle.lines);
    final chosen = WorkoutPreferences.decode(
      p.copyWith(figure: FigureStyle.lines).encode(),
    );
    expect(chosen.figureFor(sexKnown: true), FigureStyle.lines);
    expect(WorkoutPreferences.decode(p.encode()).figure, isNull);
  });
}
