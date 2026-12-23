import 'package:fitvoice/core/settings/workout_preferences.dart';
import 'package:fitvoice/features/active_workout/domain/entities/script_segment.dart';
import 'package:fitvoice/features/active_workout/presentation/bloc/timer_state.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/tick_planner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late TickPlanner planner;
  setUp(() => planner = TickPlanner());

  TimerState at(int index, int? millis) => TimerState.runInProgress(
        segment: ScriptSegment(
          type: SegmentType.work,
          label: 'x',
          duration: millis == null ? null : const Duration(seconds: 14),
        ),
        segmentIndex: index,
        elapsed: Duration.zero,
        remaining: millis == null ? null : Duration(milliseconds: millis),
      );

  /// Every 200 ms, like the real timer.
  List<TimerSound> run(int seconds, TimerSounds mode, {int index = 0}) => [
        for (var ms = seconds * 1000; ms > 0; ms -= 200)
          if (planner.next(at(index, ms), mode) case final s?) s,
      ];

  test('one soft tick a second, one beep a second at the end', () {
    // The first moment is exactly 13.0 s, so it has a second of its own.
    final heard = run(13, TimerSounds.always);
    expect(heard, [
      for (var i = 0; i < 9; i++) TimerSound.tick,
      for (var i = 0; i < 5; i++) TimerSound.beep,
    ]);
    expect(planner.next(at(1, 20000), TimerSounds.always), TimerSound.end);
    expect(planner.next(at(1, 19800), TimerSounds.always), TimerSound.tick);
  });

  test('can keep quiet until the end, or altogether', () {
    expect(run(13, TimerSounds.lastTen), hasLength(5));
    expect(run(13, TimerSounds.off, index: 1), isEmpty);
    expect(
      planner.next(const TimerState.runCompleted(), TimerSounds.off),
      isNull,
    );
  });

  test('the end is only for time that ran out', () {
    run(5, TimerSounds.always);
    expect(
      planner.next(const TimerState.runCompleted(), TimerSounds.always),
      TimerSound.end,
    );
    planner.next(at(0, 9000), TimerSounds.always);
    expect(planner.next(at(1, 30000), TimerSounds.always), TimerSound.tick);
  });

  test('sets counted in reps are silent', () {
    expect(planner.next(at(0, null), TimerSounds.always), isNull);
  });
}
