@Tags(['golden'])
library;

import 'package:bloc_test/bloc_test.dart';
import 'package:fitvoice/core/theme/app_theme.dart';
import 'package:fitvoice/features/active_workout/domain/entities/active_exercise.dart';
import 'package:fitvoice/features/active_workout/domain/entities/exercise_prescription.dart'
    show SchemeType;
import 'package:fitvoice/features/active_workout/domain/entities/script_segment.dart';
import 'package:fitvoice/features/active_workout/domain/repositories/session_repository.dart';
import 'package:fitvoice/features/active_workout/presentation/bloc/active_workout_bloc.dart';
import 'package:fitvoice/features/active_workout/presentation/bloc/active_workout_event.dart';
import 'package:fitvoice/features/active_workout/presentation/bloc/active_workout_state.dart';
import 'package:fitvoice/features/active_workout/presentation/bloc/timer_bloc.dart';
import 'package:fitvoice/features/active_workout/presentation/bloc/timer_event.dart';
import 'package:fitvoice/features/active_workout/presentation/bloc/timer_state.dart';
import 'package:fitvoice/features/active_workout/presentation/screens/active_workout_screen.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/keyword_detector.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/stt_service.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/voice_command.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/voice_profile.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/voice_command_cubit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockTimerBloc extends MockBloc<TimerEvent, TimerState>
    implements TimerBloc {}

class MockActiveWorkoutBloc
    extends MockBloc<ActiveWorkoutEvent, ActiveWorkoutState>
    implements ActiveWorkoutBloc {}

/// Inert STT so the real VoiceCommandCubit can be used without plugins.
class _NoopStt implements SttService {
  @override
  int heard = 0;
  @override
  int notYou = 0;

  @override
  Stream<VoiceCommand> get commands => Stream<VoiceCommand>.empty();
  @override
  Stream<SttStatus> get status => Stream<SttStatus>.empty();
  @override
  SttStatus get currentStatus => SttStatus.unavailable;
  @override
  Stream<HeardTake> get takes => const Stream.empty();
  @override
  void teach(int? phrase) {}
  @override
  Future<VoiceProfile?> finishTeaching() async => null;
  @override
  Future<bool> initialize() async => false;
  @override
  Future<void> startListening() async {}
  @override
  Future<void> stopListening() async {}
  @override
  Future<void> dispose() async {}
}

const _exercises = [
  ActiveExercise(
      exerciseId: 'e1', name: 'Push-ups', scheme: SchemeType.reps, sets: 3, targetReps: 12),
  ActiveExercise(
      exerciseId: 'e2', name: 'Plank', scheme: SchemeType.time, sets: 1, workSeconds: 60),
];

final _workSegment = ScriptSegment(
  type: SegmentType.work,
  label: 'Plank — set 1 of 1',
  duration: const Duration(seconds: 60),
  exerciseIndex: 1,
  setIndex: 0,
  totalSets: 1,
);

final _restSegment = ScriptSegment(
  type: SegmentType.rest,
  label: 'Rest',
  duration: const Duration(seconds: 30),
  exerciseIndex: 0,
  setIndex: 0,
);

void main() {
  setUpAll(() {
    registerFallbackValue(const TimerEvent.pauseRequested());
    registerFallbackValue(
        const ActiveWorkoutEvent.finished(SessionOutcome.completed));
  });

  Future<void> pumpScreen(WidgetTester tester, TimerState timerState) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final timer = MockTimerBloc();
    whenListen(timer, Stream<TimerState>.empty(), initialState: timerState);
    final active = MockActiveWorkoutBloc();
    whenListen(
      active,
      Stream<ActiveWorkoutState>.empty(),
      initialState: const ActiveWorkoutState.inProgress(
          sessionId: 's1', exercises: _exercises),
    );
    final voice = VoiceCommandCubit(_NoopStt());
    addTearDown(() async {
      await timer.close();
      await active.close();
      await voice.close();
    });

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<TimerBloc>.value(value: timer),
          BlocProvider<ActiveWorkoutBloc>.value(value: active),
          BlocProvider<VoiceCommandCubit>.value(value: voice),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          debugShowCheckedModeBanner: false,
          home: const ActiveWorkoutScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }

  // NOTE: baselines do not exist yet. Generate them on a consistent renderer
  // with `flutter test --update-goldens`. The video_player widget never
  // initialises in a widget test, so the media area renders its placeholder.

  testWidgets('working state', (tester) async {
    await pumpScreen(
      tester,
      TimerState.runInProgress(
        segment: _workSegment,
        segmentIndex: 2,
        elapsed: const Duration(seconds: 24),
        remaining: const Duration(seconds: 36),
        progress: 0.4,
      ),
    );
    await expectLater(
      find.byType(ActiveWorkoutScreen),
      matchesGoldenFile('goldens/active_workout_working.png'),
    );
  });

  testWidgets('resting state', (tester) async {
    await pumpScreen(
      tester,
      TimerState.runInProgress(
        segment: _restSegment,
        segmentIndex: 3,
        elapsed: const Duration(seconds: 18),
        remaining: const Duration(seconds: 12),
        progress: 0.6,
      ),
    );
    await expectLater(
      find.byType(ActiveWorkoutScreen),
      matchesGoldenFile('goldens/active_workout_resting.png'),
    );
  });

  testWidgets('paused state', (tester) async {
    await pumpScreen(
      tester,
      TimerState.runPaused(
        segment: _workSegment,
        segmentIndex: 2,
        elapsed: const Duration(seconds: 24),
        remaining: const Duration(seconds: 36),
        progress: 0.4,
      ),
    );
    await expectLater(
      find.byType(ActiveWorkoutScreen),
      matchesGoldenFile('goldens/active_workout_paused.png'),
    );
  });

  testWidgets('completed state', (tester) async {
    await pumpScreen(tester, const TimerState.runCompleted());
    await expectLater(
      find.byType(ActiveWorkoutScreen),
      matchesGoldenFile('goldens/active_workout_completed.png'),
    );
  });
}
