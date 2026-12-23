import 'package:fitvoice/core/settings/workout_preferences.dart';
import 'package:fitvoice/features/history/data/workout_export.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('preferences survive being saved and loaded', () {
    const saved = WorkoutPreferences(
      coach: CoachMode.countdown,
      coachVolume: 0.4,
      rest: RestMode.short,
      voiceControl: false,
      equipment: {'dumbbell'},
      hiddenExercises: {'ex-1'},
    );
    final loaded = WorkoutPreferences.decode(saved.encode());
    expect(loaded.encode(), saved.encode());
  });

  test('missing or damaged preferences fall back to defaults', () {
    expect(WorkoutPreferences.decode(null).coach, CoachMode.full);
    expect(WorkoutPreferences.decode('{oops').rest, RestMode.planned);
  });

  test('rest modes', () {
    int rest(RestMode mode) => WorkoutPreferences(rest: mode).restSeconds(45);
    expect(rest(RestMode.planned), 45);
    expect(rest(RestMode.short), 23);
    expect(rest(RestMode.off), 0);
  });

  test('csv quotes commas, quotes and line breaks', () {
    expect(
      csvOf([
        ['Push-up, wide', 'a "b"', null, 12],
      ]),
      '"Push-up, wide","a ""b""",,12',
    );
  });
}
