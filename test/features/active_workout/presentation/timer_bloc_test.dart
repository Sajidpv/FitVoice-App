import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:fitvoice/core/services/clock_service.dart';
import 'package:fitvoice/core/services/ticker_service.dart';
import 'package:fitvoice/features/active_workout/domain/entities/script_segment.dart';
import 'package:fitvoice/features/active_workout/domain/services/session_script_compiler.dart';
import 'package:fitvoice/features/active_workout/presentation/bloc/timer_bloc.dart';
import 'package:fitvoice/features/active_workout/presentation/bloc/timer_event.dart';
import 'package:fitvoice/features/active_workout/presentation/bloc/timer_state.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeClockService extends ClockService {
  DateTime current = DateTime(2026, 1, 1, 12);
  @override
  DateTime now() => current;
  void advance(Duration d) => current = current.add(d);
}

/// Ticks only when the test says so.
class ManualTickerService extends TickerService {
  final controller = StreamController<void>.broadcast();
  @override
  Stream<void> tick(Duration interval) => controller.stream;
  void fire() => controller.add(null);
}

Future<void> flush() => Future<void>.delayed(Duration.zero);

void main() {
  late FakeClockService clock;
  late ManualTickerService ticker;
  final compiler = SessionScriptCompiler();

  SessionScript twoSegmentScript() => SessionScript([
        const ScriptSegment(
          type: SegmentType.prepare,
          label: 'First up: Plank',
          duration: Duration(seconds: 10),
        ),
        const ScriptSegment(
          type: SegmentType.work,
          label: 'Plank — set 1 of 1',
          duration: Duration(seconds: 30),
        ),
      ]);

  setUp(() {
    clock = FakeClockService();
    ticker = ManualTickerService();
  });

  tearDown(() => ticker.controller.close());

  TimerBloc build() => TimerBloc(clock, ticker, compiler);

  blocTest<TimerBloc, TimerState>(
    'startRequested emits initial running tick for the prepare segment',
    build: build,
    act: (bloc) async {
      bloc.add(TimerEvent.startRequested(twoSegmentScript()));
      await flush();
    },
    expect: () => [
      isA<TimerRunInProgress>()
          .having((s) => s.segment.type, 'phase', SegmentType.prepare)
          .having((s) => s.remaining, 'remaining',
              const Duration(seconds: 10))
          .having((s) => s.elapsed, 'elapsed', Duration.zero),
    ],
  );

  blocTest<TimerBloc, TimerState>(
    'manual tick after 3s emits updated remaining',
    build: build,
    act: (bloc) async {
      bloc.add(TimerEvent.startRequested(twoSegmentScript()));
      await flush();
      clock.advance(const Duration(seconds: 3));
      ticker.fire();
      await flush();
    },
    skip: 1, // initial tick covered above
    expect: () => [
      isA<TimerRunInProgress>()
          .having((s) => s.remaining, 'remaining',
              const Duration(seconds: 7)),
    ],
  );

  blocTest<TimerBloc, TimerState>(
    'pause freezes a snapshot; resume re-emits running with same remaining',
    build: build,
    act: (bloc) async {
      bloc.add(TimerEvent.startRequested(twoSegmentScript()));
      await flush();
      clock.advance(const Duration(seconds: 4));
      ticker.fire();
      await flush();
      bloc.add(const TimerEvent.pauseRequested());
      await flush();
      clock.advance(const Duration(minutes: 5)); // long pause
      bloc.add(const TimerEvent.resumeRequested());
      await flush();
    },
    skip: 2,
    expect: () => [
      isA<TimerRunPaused>().having(
          (s) => s.remaining, 'remaining', const Duration(seconds: 6)),
      isA<TimerRunInProgress>().having(
          (s) => s.remaining, 'remaining', const Duration(seconds: 6)),
    ],
  );

  blocTest<TimerBloc, TimerState>(
    'skip advances to next segment (same path a voice "skip" will use)',
    build: build,
    act: (bloc) async {
      bloc.add(TimerEvent.startRequested(twoSegmentScript()));
      await flush();
      bloc.add(const TimerEvent.skipRequested());
      await flush();
    },
    skip: 1,
    expect: () => [
      isA<TimerRunInProgress>()
          .having((s) => s.segment.type, 'phase', SegmentType.work)
          .having((s) => s.segmentIndex, 'index', 1),
    ],
  );

  blocTest<TimerBloc, TimerState>(
    'stopRequested emits runStopped',
    build: build,
    act: (bloc) async {
      bloc.add(TimerEvent.startRequested(twoSegmentScript()));
      await flush();
      bloc.add(const TimerEvent.stopRequested());
      await flush();
    },
    skip: 1,
    expect: () => [isA<TimerRunStopped>()],
  );

  blocTest<TimerBloc, TimerState>(
    'durationSubmitted builds a single-segment quick-timer script and '
    'completes after the full duration elapses',
    build: build,
    act: (bloc) async {
      bloc.add(const TimerEvent.durationSubmitted(Duration(minutes: 5)));
      await flush();
      clock.advance(const Duration(minutes: 5));
      ticker.fire();
      await flush();
    },
    expect: () => [
      isA<TimerRunInProgress>()
          .having((s) => s.remaining, 'remaining',
              const Duration(minutes: 5))
          .having((s) => s.segmentIndex, 'index', 0),
      isA<TimerRunCompleted>(),
    ],
  );
}
