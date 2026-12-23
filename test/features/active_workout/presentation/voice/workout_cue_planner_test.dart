import 'package:fitvoice/features/active_workout/presentation/voice/workout_cue_planner.dart';
import 'package:flutter_test/flutter_test.dart';

List<CueKind> kinds(List<SpokenCue> cues) => cues.map((c) => c.kind).toList();

void main() {
  group('segment intros', () {
    test('intro fires once on entering a segment, not on later ticks', () {
      final p = WorkoutCuePlanner();
      final first = p.onTick(
          index: 0, label: 'Push-ups — set 1', isOpenEnded: false,
          remaining: const Duration(seconds: 30), progress: 0);
      final second = p.onTick(
          index: 0, label: 'Push-ups — set 1', isOpenEnded: false,
          remaining: const Duration(seconds: 29), progress: 0.03);

      expect(kinds(first), contains(CueKind.segmentIntro));
      expect(first.first.text, 'Push-ups — set 1');
      expect(kinds(second), isNot(contains(CueKind.segmentIntro)));
    });

    test('a new index announces again', () {
      final p = WorkoutCuePlanner();
      p.onTick(index: 0, label: 'Work', isOpenEnded: false,
          remaining: const Duration(seconds: 30), progress: 0);
      final next = p.onTick(index: 1, label: 'Rest', isOpenEnded: false,
          remaining: const Duration(seconds: 15), progress: 0);
      expect(kinds(next), contains(CueKind.segmentIntro));
      expect(next.first.text, 'Rest');
    });

    test('intro fires at every verbosity, including minimal', () {
      final p = WorkoutCuePlanner(verbosity: TtsVerbosity.minimal);
      final cues = p.onTick(index: 0, label: 'Squats', isOpenEnded: false,
          remaining: const Duration(seconds: 40), progress: 0);
      expect(kinds(cues), [CueKind.segmentIntro]);
    });
  });

  group('open-ended (reps) segments', () {
    test('only an intro — no time cues', () {
      final p = WorkoutCuePlanner(verbosity: TtsVerbosity.full);
      final intro = p.onTick(
          index: 0, label: 'Squats — set 1', isOpenEnded: true);
      final later = p.onTick(
          index: 0, label: 'Squats — set 1', isOpenEnded: true);
      expect(kinds(intro), [CueKind.segmentIntro]);
      expect(later, isEmpty);
    });
  });

  group('ten-seconds-left', () {
    test('fires once at exactly 10s under normal verbosity', () {
      final p = WorkoutCuePlanner(); // normal
      p.onTick(index: 0, label: 'Work', isOpenEnded: false,
          remaining: const Duration(seconds: 30), progress: 0);
      final at11 = p.onTick(index: 0, label: 'Work', isOpenEnded: false,
          remaining: const Duration(seconds: 11), progress: 0.63);
      final at10 = p.onTick(index: 0, label: 'Work', isOpenEnded: false,
          remaining: const Duration(seconds: 10), progress: 0.67);
      final at10b = p.onTick(index: 0, label: 'Work', isOpenEnded: false,
          remaining: const Duration(seconds: 10), progress: 0.67);

      expect(kinds(at11), isNot(contains(CueKind.tenSecondsLeft)));
      expect(kinds(at10), contains(CueKind.tenSecondsLeft));
      expect(kinds(at10b), isNot(contains(CueKind.tenSecondsLeft)));
    });

    test('suppressed under minimal verbosity', () {
      final p = WorkoutCuePlanner(verbosity: TtsVerbosity.minimal);
      p.onTick(index: 0, label: 'Work', isOpenEnded: false,
          remaining: const Duration(seconds: 30), progress: 0);
      final at10 = p.onTick(index: 0, label: 'Work', isOpenEnded: false,
          remaining: const Duration(seconds: 10), progress: 0.67);
      expect(at10, isEmpty);
    });
  });

  group('3-2-1 countdown', () {
    test('fires Three/Two/One once each (normal)', () {
      final p = WorkoutCuePlanner();
      p.onTick(index: 0, label: 'Work', isOpenEnded: false,
          remaining: const Duration(seconds: 20), progress: 0);

      SpokenCue countdownAt(int s) => p
          .onTick(index: 0, label: 'Work', isOpenEnded: false,
              remaining: Duration(seconds: s), progress: 1 - s / 20)
          .singleWhere((c) => c.kind == CueKind.countdown);

      expect(countdownAt(3).text, 'Three');
      expect(countdownAt(2).text, 'Two');
      expect(countdownAt(1).text, 'One');

      // Re-emitting the same second does not repeat.
      final repeat = p.onTick(index: 0, label: 'Work', isOpenEnded: false,
          remaining: const Duration(seconds: 1), progress: 0.95);
      expect(kinds(repeat), isNot(contains(CueKind.countdown)));
    });

    test('a backgrounding jump that skips seconds just drops those cues', () {
      final p = WorkoutCuePlanner();
      p.onTick(index: 0, label: 'Work', isOpenEnded: false,
          remaining: const Duration(seconds: 30), progress: 0);
      // Jump 30s → 2s (one catch-up tick): no "10s", no "Three", but "Two" fires.
      final jumped = p.onTick(index: 0, label: 'Work', isOpenEnded: false,
          remaining: const Duration(seconds: 2), progress: 0.93);
      expect(kinds(jumped), isNot(contains(CueKind.tenSecondsLeft)));
      expect(jumped.where((c) => c.kind == CueKind.countdown).single.text, 'Two');
    });
  });

  group('halfway', () {
    test('fires only at full verbosity, once, at progress ≥ 0.5', () {
      final p = WorkoutCuePlanner(verbosity: TtsVerbosity.full);
      p.onTick(index: 0, label: 'Work', isOpenEnded: false,
          remaining: const Duration(seconds: 60), progress: 0.2);
      final at50 = p.onTick(index: 0, label: 'Work', isOpenEnded: false,
          remaining: const Duration(seconds: 30), progress: 0.5);
      final at60 = p.onTick(index: 0, label: 'Work', isOpenEnded: false,
          remaining: const Duration(seconds: 24), progress: 0.6);
      expect(kinds(at50), contains(CueKind.halfway));
      expect(kinds(at60), isNot(contains(CueKind.halfway)));
    });

    test('never fires under normal verbosity', () {
      final p = WorkoutCuePlanner(); // normal
      final at50 = p.onTick(index: 0, label: 'Work', isOpenEnded: false,
          remaining: const Duration(seconds: 30), progress: 0.5);
      expect(kinds(at50), isNot(contains(CueKind.halfway)));
    });
  });

  group('reset', () {
    test('re-announces the same index after reset (new session)', () {
      final p = WorkoutCuePlanner();
      final a = p.onTick(index: 0, label: 'Timer', isOpenEnded: false,
          remaining: const Duration(seconds: 30), progress: 0);
      expect(kinds(a), contains(CueKind.segmentIntro));

      p.reset();
      final b = p.onTick(index: 0, label: 'Timer', isOpenEnded: false,
          remaining: const Duration(seconds: 30), progress: 0);
      expect(kinds(b), contains(CueKind.segmentIntro));
    });
  });

  test('time-only coaching skips names but keeps the countdown', () {
    final p = WorkoutCuePlanner(verbosity: TtsVerbosity.countdown);
    final start = p.onTick(
        index: 0, label: 'Squats', isOpenEnded: false,
        remaining: const Duration(seconds: 30), progress: 0);
    final three = p.onTick(
        index: 0, label: 'Squats', isOpenEnded: false,
        remaining: const Duration(seconds: 3), progress: 0.9);
    expect(start, isEmpty);
    expect(kinds(three), [CueKind.countdown]);
  });
}
