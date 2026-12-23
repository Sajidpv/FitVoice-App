import 'package:fitvoice/features/active_workout/domain/entities/script_segment.dart';
import 'package:fitvoice/features/active_workout/domain/services/workout_timer_engine.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeClock {
  DateTime current = DateTime(2026, 1, 1, 12);
  DateTime now() => current;
  void advance(Duration d) => current = current.add(d);
}

Future<void> flush() => Future<void>.delayed(Duration.zero);

ScriptSegment seg(SegmentType type, String label, [int? seconds]) =>
    ScriptSegment(
      type: type,
      label: label,
      duration: seconds == null ? null : Duration(seconds: seconds),
    );

void main() {
  late FakeClock clock;

  /// prepare 10s → work 30s → rest 15s → work 30s (no trailing rest)
  SessionScript timedScript() => SessionScript([
        seg(SegmentType.prepare, 'First up: Push-ups', 10),
        seg(SegmentType.work, 'Push-ups — set 1 of 2', 30),
        seg(SegmentType.rest, 'Rest', 15),
        seg(SegmentType.work, 'Push-ups — set 2 of 2', 30),
      ]);

  setUp(() => clock = FakeClock());

  WorkoutTimerEngine build(SessionScript script) =>
      WorkoutTimerEngine(script, now: clock.now);

  group('segment transitions', () {
    test('start enters prepare and emits SegmentChanged + initial tick',
        () async {
      final engine = build(timedScript());
      final events = <EngineEvent>[];
      engine.events.listen(events.add);

      engine.start();
      await flush();

      expect(engine.status, EngineStatus.running);
      expect(events[0], isA<SegmentChanged>());
      expect((events[0] as SegmentChanged).segment.type, SegmentType.prepare);
      final tick = events[1] as EngineTick;
      expect(tick.remaining, const Duration(seconds: 10));
      expect(tick.elapsed, Duration.zero);
    });

    test('tick before boundary stays in segment with correct remaining',
        () async {
      final engine = build(timedScript())..start();
      final events = <EngineEvent>[];
      engine.events.listen(events.add);

      clock.advance(const Duration(seconds: 4));
      engine.tick();
      await flush();

      final tick = events.whereType<EngineTick>().last;
      expect(tick.segment.type, SegmentType.prepare);
      expect(tick.remaining, const Duration(seconds: 6));
      expect(tick.progress, closeTo(0.4, 0.001));
    });

    test('boundary crossing carries overflow into next segment', () async {
      final engine = build(timedScript())..start();
      final events = <EngineEvent>[];
      engine.events.listen(events.add);

      // 12s past start = 2s into the 30s work segment.
      clock.advance(const Duration(seconds: 12));
      engine.tick();
      await flush();

      final tick = events.whereType<EngineTick>().last;
      expect(tick.segment.type, SegmentType.work);
      expect(tick.remaining, const Duration(seconds: 28));
    });
  });

  group('pause math', () {
    test('paused span does not consume segment time', () async {
      final engine = build(timedScript())..start();

      clock.advance(const Duration(seconds: 5));
      engine.pause();
      expect(engine.status, EngineStatus.paused);

      // Long pause; must not eat into the prepare segment.
      clock.advance(const Duration(minutes: 30));
      engine.resume();

      final events = <EngineEvent>[];
      engine.events.listen(events.add);
      engine.tick();
      await flush();

      final tick = events.whereType<EngineTick>().last;
      expect(tick.segment.type, SegmentType.prepare);
      expect(tick.remaining, const Duration(seconds: 5));
    });

    test('tick while paused emits nothing and changes nothing', () async {
      final engine = build(timedScript())..start();
      engine.pause();
      final events = <EngineEvent>[];
      engine.events.listen(events.add);

      clock.advance(const Duration(seconds: 99));
      engine.tick();
      await flush();

      expect(events.whereType<EngineTick>(), isEmpty);
      expect(engine.status, EngineStatus.paused);
    });

    test('skip is ignored while paused', () {
      final engine = build(timedScript())..start();
      engine.pause();
      final indexBefore = engine.currentIndex;
      engine.skip();
      expect(engine.currentIndex, indexBefore);
    });
  });

  group('wall-clock resume after fake backgrounding', () {
    test('one tick after long gap fast-forwards through multiple segments',
        () async {
      final engine = build(timedScript())..start();
      final events = <EngineEvent>[];
      engine.events.listen(events.add);

      // 10+30+15 = 55s consumed; 70s puts us 15s into final 30s work.
      clock.advance(const Duration(seconds: 70));
      engine.tick();
      await flush();

      final changes = events.whereType<SegmentChanged>().toList();
      expect(changes.length, 3); // work1, rest, work2
      final tick = events.whereType<EngineTick>().last;
      expect(tick.index, 3);
      expect(tick.remaining, const Duration(seconds: 15));
    });

    test('gap past the end completes the session exactly once', () async {
      final engine = build(timedScript())..start();
      final events = <EngineEvent>[];
      engine.events.listen(events.add);

      clock.advance(const Duration(minutes: 10));
      engine.tick();
      engine.tick(); // second tick after completion must be a no-op
      await flush();

      expect(events.whereType<EngineCompleted>().length, 1);
      expect(engine.status, EngineStatus.completed);
    });
  });

  group('open-ended (reps) segments', () {
    SessionScript repsScript() => SessionScript([
          seg(SegmentType.work, 'Squats — set 1 of 1'), // no duration
        ]);

    test('never auto-advances; elapsed grows, remaining null', () async {
      final engine = build(repsScript())..start();
      final events = <EngineEvent>[];
      engine.events.listen(events.add);

      clock.advance(const Duration(minutes: 8));
      engine.tick();
      await flush();

      expect(engine.status, EngineStatus.running);
      final tick = events.whereType<EngineTick>().last;
      expect(tick.remaining, isNull);
      expect(tick.progress, isNull);
      expect(tick.elapsed, const Duration(minutes: 8));
    });

    test('skip completes an open-ended final segment', () async {
      final engine = build(repsScript())..start();
      final events = <EngineEvent>[];
      engine.events.listen(events.add);

      engine.skip();
      await flush();

      expect(events.whereType<EngineCompleted>().length, 1);
      expect(engine.status, EngineStatus.completed);
    });
  });

  group('dynamic durations (quick timer)', () {
    test('single 5-minute segment runs and completes', () async {
      final engine = build(SessionScript(
          [seg(SegmentType.work, 'Timer', 300)]))
        ..start();
      final events = <EngineEvent>[];
      engine.events.listen(events.add);

      clock.advance(const Duration(minutes: 5));
      engine.tick();
      await flush();

      expect(events.whereType<EngineCompleted>().length, 1);
    });
  });

  group('stop', () {
    test('stop is terminal; later ticks/skips ignored', () async {
      final engine = build(timedScript())..start();
      final events = <EngineEvent>[];
      engine.events.listen(events.add);

      engine.stop();
      clock.advance(const Duration(seconds: 30));
      engine.tick();
      engine.skip();
      await flush();

      expect(events.whereType<EngineStopped>().length, 1);
      expect(events.whereType<EngineTick>(), isEmpty);
      expect(engine.status, EngineStatus.stopped);
    });
  });

  test('extend adds time to a rest, and only to that rest', () {
    var now = DateTime(2026);
    const rest = ScriptSegment(
        type: SegmentType.rest, label: 'Rest', duration: Duration(seconds: 30));
    final engine =
        WorkoutTimerEngine(SessionScript(const [rest, rest]), now: () => now)
          ..start()
          ..extend(const Duration(seconds: 20));

    now = now.add(const Duration(seconds: 45));
    engine.tick();
    expect(engine.currentIndex, 0);

    now = now.add(const Duration(seconds: 5));
    engine.tick();
    expect(engine.currentIndex, 1);

    now = now.add(const Duration(seconds: 30));
    engine.tick();
    expect(engine.status, EngineStatus.completed);
    engine.dispose();
  });
}
