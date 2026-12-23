import 'package:fitvoice/features/active_workout/domain/entities/script_segment.dart';
import 'package:fitvoice/features/active_workout/domain/services/timed_set_tracker.dart';
import 'package:flutter_test/flutter_test.dart';

ScriptSegment _work({Duration? duration, int exercise = 0, int set = 0}) =>
    ScriptSegment(
      type: SegmentType.work,
      label: 'work',
      duration: duration,
      exerciseIndex: exercise,
      setIndex: set,
    );

const _rest = ScriptSegment(type: SegmentType.rest, label: 'rest', duration: Duration(seconds: 15));

void main() {
  test('a finite work segment logs once when the timer advances past it', () {
    final tracker = TimedSetTracker();
    final work = _work(duration: const Duration(seconds: 40), set: 0);

    // Enter + tick within the work segment: nothing yet.
    expect(tracker.onSegment(segment: work, index: 0, terminal: false), isNull);
    expect(tracker.onSegment(segment: work, index: 0, terminal: false), isNull);

    // Advance to rest at the next index: the work set completed.
    final logged = tracker.onSegment(segment: _rest, index: 1, terminal: false);
    expect(logged, isNotNull);
    expect(logged!.setIndex, 0);
    expect(logged.duration, const Duration(seconds: 40));

    // Resting: no further logs.
    expect(tracker.onSegment(segment: _rest, index: 1, terminal: false), isNull);
  });

  test('reps (open-ended) work segments are never logged', () {
    final tracker = TimedSetTracker();
    final reps = _work(duration: null); // open-ended

    expect(tracker.onSegment(segment: reps, index: 0, terminal: false), isNull);
    // advancing past it still produces nothing
    expect(tracker.onSegment(segment: _rest, index: 1, terminal: false), isNull);
  });

  test('the final work segment logs when the run completes', () {
    final tracker = TimedSetTracker();
    final work = _work(duration: const Duration(seconds: 30), set: 2);

    expect(tracker.onSegment(segment: work, index: 4, terminal: false), isNull);
    final logged = tracker.onSegment(terminal: true);
    expect(logged?.setIndex, 2);
  });

  test('pause/resume on the same segment does not double-log', () {
    final tracker = TimedSetTracker();
    final work = _work(duration: const Duration(seconds: 40));

    tracker.onSegment(segment: work, index: 0, terminal: false);
    // paused then resumed — same index throughout
    expect(tracker.onSegment(segment: work, index: 0, terminal: false), isNull);
    expect(tracker.onSegment(segment: work, index: 0, terminal: false), isNull);
    // only the advance logs, exactly once
    expect(tracker.onSegment(segment: _rest, index: 1, terminal: false), isNotNull);
    expect(tracker.onSegment(terminal: true), isNull);
  });

  test('back-to-back work segments each log (supersets)', () {
    final tracker = TimedSetTracker();
    final a = _work(duration: const Duration(seconds: 20), exercise: 0, set: 0);
    final b = _work(duration: const Duration(seconds: 20), exercise: 1, set: 0);

    expect(tracker.onSegment(segment: a, index: 0, terminal: false), isNull);
    final firstLogged = tracker.onSegment(segment: b, index: 1, terminal: false);
    expect(firstLogged?.exerciseIndex, 0);
    final secondLogged = tracker.onSegment(terminal: true);
    expect(secondLogged?.exerciseIndex, 1);
  });
}
