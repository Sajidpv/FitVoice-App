import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/settings/workout_preferences.dart';
import '../../../../core/settings/workout_preferences_store.dart';
import '../../domain/entities/script_segment.dart';
import '../bloc/active_workout_bloc.dart';
import '../bloc/active_workout_event.dart';
import '../bloc/active_workout_state.dart';
import '../bloc/timer_bloc.dart';
import '../bloc/timer_event.dart';
import '../bloc/timer_state.dart';
import '../voice/timer_sound_player.dart';
import '../voice/tts_service.dart';
import '../voice/voice_command.dart';
import '../voice/voice_command_cubit.dart';
import '../voice/workout_cue_planner.dart';
import 'active_workout_screen.dart';

/// Owns construction + lifecycle for a workout (flows §4). The screen itself is
/// a pure consumer; this coordinator provides [TimerBloc], [ActiveWorkoutBloc]
/// and [VoiceCommandCubit], starts the session for [planId], hands the compiled
/// script to the timer once it's ready, and routes to the summary on finish.
class WorkoutSessionScreen extends StatelessWidget {
  const WorkoutSessionScreen({super.key, required String this.planId});

  /// Continues the interrupted session instead of opening a new one.
  const WorkoutSessionScreen.resume({super.key}) : planId = null;

  final String? planId;

  @override
  Widget build(BuildContext context) {
    final planId = this.planId;
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) => getIt<ActiveWorkoutBloc>()
            ..add(planId == null
                ? const ActiveWorkoutEvent.resumed()
                : ActiveWorkoutEvent.started(planId: planId)),
        ),
        BlocProvider(create: (_) => getIt<TimerBloc>()),
        BlocProvider(create: (_) => getIt<VoiceCommandCubit>()),
      ],
      child: const _WorkoutCoordinator(),
    );
  }
}

class _WorkoutCoordinator extends StatefulWidget {
  const _WorkoutCoordinator();

  @override
  State<_WorkoutCoordinator> createState() => _WorkoutCoordinatorState();
}

class _WorkoutCoordinatorState extends State<_WorkoutCoordinator> {
  int _run = 0;
  String? _sessionId;
  CoachMode _coach = CoachMode.off;
  final TtsService _tts = getIt<TtsService>();
  final TimerSoundPlayer _sounds = getIt<TimerSoundPlayer>();
  late final VoiceCommandCubit _voice;
  StreamSubscription<VoiceCommand>? _commands;

  @override
  void initState() {
    super.initState();
    _voice = context.read<VoiceCommandCubit>();
    _commands = _voice.commands.listen(_onCommand);
  }

  /// The user may be across the room, so confirm it out loud. Kept to one
  /// word: the microphone is deaf while the coach speaks.
  void _onCommand(VoiceCommand command) {
    if (_coach == CoachMode.off || command != VoiceCommand.stop) return;
    unawaited(_tts.speak('Stopped'));
  }

  @override
  void dispose() {
    unawaited(_commands?.cancel());
    // Both services outlive this screen. Without this the microphone would
    // stay on after the workout.
    unawaited(_voice.disable());
    unawaited(_tts.stop());
    unawaited(_sounds.stop());
    super.dispose();
  }

  Future<void> _begin(SessionScript script) async {
    final timer = context.read<TimerBloc>();
    final preferences = await getIt<WorkoutPreferencesStore>().load();
    if (!mounted) return;

    _coach = preferences.coach;
    _tts
      ..reset()
      ..countsDown = preferences.timerSounds == TimerSounds.off
      ..verbosity = _coach == CoachMode.countdown
          ? TtsVerbosity.countdown
          : TtsVerbosity.full;
    if (_coach != CoachMode.off) {
      unawaited(_tts.setVolume(preferences.coachVolume));
    }
    await _sounds.prepare();
    if (!mounted) return;
    timer.add(TimerEvent.startRequested(script));
    if (preferences.voiceControl) unawaited(_voice.enable());
  }

  /// Refreshing the page must carry on with this workout, not start another.
  void _rememberInAddress() {
    if (!kIsWeb) return;
    unawaited(
      SystemNavigator.routeInformationUpdated(
        uri: Uri.parse('/workout?resume=true'),
        replace: true,
      ),
    );
  }

  /// Onboarding opens this screen with `go`, leaving nothing to pop to.
  void _leave(BuildContext context) =>
      context.canPop() ? context.pop() : context.go('/');

  @override
  Widget build(BuildContext context) {
    return BlocListener<ActiveWorkoutBloc, ActiveWorkoutState>(
      listener: (context, state) {
        switch (state) {
          case ActiveWorkoutInProgress(
              :final sessionId,
              :final script,
              :final run,
            ):
            _sessionId = sessionId;
            // Play the script once per run, not on every logged set.
            if (run != _run && script != null) {
              _run = run;
              _rememberInAddress();
              unawaited(_begin(script));
            }
          case ActiveWorkoutDone():
            final id = _sessionId;
            if (id != null) {
              context.pushReplacement('/summary?sessionId=$id');
            } else {
              _leave(context);
            }
          case ActiveWorkoutFailure(:final failure):
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text(failure.message)));
            _leave(context);
          case ActiveWorkoutInitial():
            _leave(context); // nothing to resume
        }
      },
      child: BlocBuilder<ActiveWorkoutBloc, ActiveWorkoutState>(
        builder: (context, state) => switch (state) {
          ActiveWorkoutInProgress() => BlocListener<TimerBloc, TimerState>(
              listener: (_, state) {
                if (_coach != CoachMode.off) _tts.announce(state);
                _sounds.follow(state);
              },
              child: const ActiveWorkoutScreen(),
            ),
          ActiveWorkoutFailure(:final failure) => Scaffold(
              appBar: AppBar(),
              body: Center(child: Text(failure.message)),
            ),
          _ => const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            ),
        },
      ),
    );
  }
}
