import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../../core/catalog/exercise_trait.dart';
import '../../../../core/catalog/exercise_traits.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/settings/workout_preferences_store.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/phase_flood.dart';
import '../../data/rep_sensor.dart';
import '../../domain/entities/active_exercise.dart';
import '../../domain/entities/script_segment.dart';
import '../../domain/services/timed_set_tracker.dart';
import '../../domain/repositories/session_repository.dart';
import '../bloc/active_workout_bloc.dart';
import '../bloc/active_workout_event.dart';
import '../bloc/active_workout_state.dart';
import '../bloc/timer_bloc.dart';
import '../bloc/timer_event.dart';
import '../bloc/timer_state.dart';
import '../voice/stt_service.dart';
import '../voice/tts_service.dart';
import '../voice/voice_command.dart';
import '../voice/voice_command_cubit.dart';
import '../../../exercise_motion/motion_view.dart';
import '../widgets/exercise_media_view.dart';
import '../widgets/log_set_sheet.dart';

/// The active workout screen (flows §4). A pure consumer: it expects
/// [TimerBloc], [ActiveWorkoutBloc] and [VoiceCommandCubit] to be provided
/// above it (the route owns construction + session/timer start). Voice is
/// never the only control — the transport row is always on screen.
class ActiveWorkoutScreen extends StatelessWidget {
  const ActiveWorkoutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Back asks first; leaving by accident would end up on another screen
    // with the workout still open.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_confirmStop(context));
      },
      child: Scaffold(
        body: _KeepAwake(
          child: _TimedSetLogger(
            child: _TimerToActiveBridge(
              child: _VoiceForwarder(
                child: BlocBuilder<TimerBloc, TimerState>(
                  builder: (context, state) => _Phase(state: state),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Holds the screen awake while mounted (TDD §5). Guarded so widget tests
/// without the platform channel don't throw.
class _KeepAwake extends StatefulWidget {
  const _KeepAwake({required this.child});
  final Widget child;
  @override
  State<_KeepAwake> createState() => _KeepAwakeState();
}

class _KeepAwakeState extends State<_KeepAwake> {
  @override
  void initState() {
    super.initState();
    WakelockPlus.enable().catchError((_) {});
  }

  @override
  void dispose() {
    WakelockPlus.disable().catchError((_) {});
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Maps terminal timer states onto the session lifecycle so the record is
/// closed exactly once (completed when the timer finishes, abandoned on stop).
class _TimerToActiveBridge extends StatelessWidget {
  const _TimerToActiveBridge({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    return BlocListener<TimerBloc, TimerState>(
      listenWhen: (_, s) => s is TimerRunCompleted || s is TimerRunStopped,
      listener: (context, state) {
        final active = context.read<ActiveWorkoutBloc>();
        active.add(
          ActiveWorkoutEvent.finished(
            state is TimerRunCompleted
                ? SessionOutcome.completed
                : SessionOutcome.abandoned,
          ),
        );
      },
      child: child,
    );
  }
}

/// Logs timed / AMRAP sets the instant their finite-duration work segment
/// completes (TDD §5). The engine auto-advances these, so without this they
/// leave no set_log — breaking resume position and per-set history. Reps sets
/// are open-ended and logged manually via the sheet. Placed as an ancestor of
/// [_TimerToActiveBridge] so a final set is enqueued before the finish event.
class _TimedSetLogger extends StatefulWidget {
  const _TimedSetLogger({required this.child});
  final Widget child;
  @override
  State<_TimedSetLogger> createState() => _TimedSetLoggerState();
}

class _TimedSetLoggerState extends State<_TimedSetLogger> {
  final TimedSetTracker _tracker = TimedSetTracker();

  void _onTimerState(TimerState state) {
    if (state is TimerInitial) _tracker.reset();
    final ScriptSegment? completed = switch (state) {
      TimerRunInProgress(:final segment, :final segmentIndex) => _tracker
          .onSegment(segment: segment, index: segmentIndex, terminal: false),
      TimerRunPaused(:final segment, :final segmentIndex) => _tracker.onSegment(
          segment: segment, index: segmentIndex, terminal: false),
      TimerRunCompleted() ||
      TimerRunStopped() =>
        _tracker.onSegment(terminal: true),
      TimerInitial() => null,
    };
    if (completed != null) _log(completed);
  }

  void _log(ScriptSegment segment) {
    final exerciseIndex = segment.exerciseIndex;
    final setIndex = segment.setIndex;
    if (exerciseIndex == null || setIndex == null) return;
    context.read<ActiveWorkoutBloc>().add(
          ActiveWorkoutEvent.setLogged(
            exerciseIndex: exerciseIndex,
            setIndex: setIndex,
            durationSeconds: segment.duration?.inSeconds,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<TimerBloc, TimerState>(
      listener: (context, state) => _onTimerState(state),
      child: widget.child,
    );
  }
}

/// Forwards recognised voice commands into the TimerBloc (same path as the
/// buttons, TDD §6) and briefly confirms what it did.
class _VoiceForwarder extends StatefulWidget {
  const _VoiceForwarder({required this.child});
  final Widget child;
  @override
  State<_VoiceForwarder> createState() => _VoiceForwarderState();
}

class _VoiceForwarderState extends State<_VoiceForwarder> {
  StreamSubscription<VoiceCommand>? _sub;
  Timer? _goOn;

  /// While resting there are 20 seconds more. In a set, the clock stands
  /// still for 30 seconds and then goes on by itself.
  void _rest(TimerBloc timer) {
    final state = timer.state;
    final segment = switch (state) {
      TimerRunInProgress(:final segment) => segment,
      TimerRunPaused(:final segment) => segment,
      _ => null,
    };
    if (segment == null) return;
    if (segment.type != SegmentType.work) {
      timer
        ..add(const TimerEvent.resumeRequested())
        ..add(const TimerEvent.extendRequested(Duration(seconds: 20)));
      return;
    }
    timer.add(const TimerEvent.pauseRequested());
    _goOn?.cancel();
    final goOn = _goOn = Timer(const Duration(seconds: 30), () {
      if (mounted) timer.add(const TimerEvent.resumeRequested());
    });
    // Going on by hand ends it, or it would undo a later pause.
    unawaited(
      timer.stream
          .skipWhile((s) => s is! TimerRunPaused)
          .firstWhere((s) => s is! TimerRunPaused, orElse: () => timer.state)
          .then((_) => goOn.cancel()),
    );
  }

  @override
  void initState() {
    super.initState();
    _sub = context.read<VoiceCommandCubit>().commands.listen(_onCommand);
  }

  void _onCommand(VoiceCommand command) {
    if (!mounted) return;
    final timer = context.read<TimerBloc>();
    switch (command) {
      // "Stop" holds the workout where it is. Ending it takes "finish
      // workout", so one misheard word cannot throw a session away.
      case VoiceCommand.pause || VoiceCommand.stop:
        timer.add(const TimerEvent.pauseRequested());
      case VoiceCommand.resume:
        timer.add(const TimerEvent.resumeRequested());
      case VoiceCommand.startOver:
        context.read<ActiveWorkoutBloc>().add(
              const ActiveWorkoutEvent.restarted(),
            );
      case VoiceCommand.next || VoiceCommand.skip:
        timer.add(const TimerEvent.skipRequested());
      case VoiceCommand.done:
        _logDoneSet();
        timer.add(const TimerEvent.setDoneRequested());
      case VoiceCommand.finish:
        timer.add(const TimerEvent.stopRequested());
      case VoiceCommand.closeApp:
        // The session stays open, so Today offers to continue it.
        unawaited(_closeApp());
      case VoiceCommand.rest:
        _rest(timer);
    }
    if (command != VoiceCommand.rest) _goOn?.cancel();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            switch (command) {
              VoiceCommand.pause => 'Paused',
              VoiceCommand.stop => 'Stopped',
              VoiceCommand.resume => 'Carrying on',
              VoiceCommand.startOver => 'Starting again',
              VoiceCommand.next || VoiceCommand.skip => 'Skipped',
              VoiceCommand.done => 'Set done',
              VoiceCommand.finish => 'Finishing',
              VoiceCommand.closeApp => 'Closing',
              VoiceCommand.rest => 'Resting. Say “continue” to go on sooner',
            },
          ),
          duration: Duration(seconds: command == VoiceCommand.rest ? 4 : 1),
          behavior: SnackBarBehavior.floating,
          // Clear of the buttons at the bottom.
          margin: const EdgeInsets.fromLTRB(20, 0, 20, 96),
        ),
      );
  }

  Future<void> _closeApp() async {
    // Let go of the microphone before leaving.
    await context.read<VoiceCommandCubit>().disable();
    // A web page may not close itself; the workout waits on Today.
    if (kIsWeb) {
      if (mounted) context.go('/');
      return;
    }
    await SystemNavigator.pop();
  }

  /// Hands-free logging: "done" saves the prescribed reps at the last weight
  /// used. Timed sets are logged by [_TimedSetLogger] instead.
  void _logDoneSet() {
    final state = context.read<TimerBloc>().state;
    if (state is! TimerRunInProgress) return;
    final segment = state.segment;
    if (segment.type != SegmentType.work || !segment.isOpenEnded) return;
    final active = context.read<ActiveWorkoutBloc>();
    final exercise = _at(_exercisesOf(active.state), segment.exerciseIndex);
    if (exercise == null) return;
    active.add(
      ActiveWorkoutEvent.setLogged(
        exerciseIndex: segment.exerciseIndex!,
        setIndex: segment.setIndex!,
        reps: _countedReps() ?? exercise.targetReps,
        weight: exercise.lastWeight,
      ),
    );
  }

  @override
  void dispose() {
    _goOn?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Colours for the current phase, and the text colour that reads on them.
({Color color, Color spent, Color on}) _lookOf(TimerState state) {
  const waiting = (color: Plate.ink, spent: Plate.ink, on: Plate.chalk);
  return switch (state) {
    TimerRunInProgress(:final segment) => switch (segment.type) {
        SegmentType.work => (
            color: Plate.yellow,
            spent: Plate.yellowSpent,
            on: Plate.ink,
          ),
        SegmentType.rest || SegmentType.roundRest => (
            color: Plate.blue,
            spent: Plate.blueSpent,
            on: Colors.white,
          ),
        SegmentType.prepare => waiting,
      },
    TimerRunCompleted() => (
        color: Plate.green,
        spent: Plate.green,
        on: Colors.white,
      ),
    TimerInitial() || TimerRunPaused() || TimerRunStopped() => waiting,
  };
}

class _Phase extends StatelessWidget {
  const _Phase({required this.state});
  final TimerState state;

  @override
  Widget build(BuildContext context) {
    final look = _lookOf(state);
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.apply(
          bodyColor: look.on,
          displayColor: look.on,
        ),
        iconTheme: IconThemeData(color: look.on),
      ),
      child: PhaseFlood(
        color: look.color,
        spent: look.spent,
        progress: switch (state) {
          TimerRunInProgress(:final progress) => progress,
          _ => null,
        },
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Align(
                  alignment: Alignment.centerRight,
                  child: _MicButton(),
                ),
                Expanded(
                  child: switch (state) {
                    TimerInitial() => const _Message('Getting ready'),
                    TimerRunCompleted() => const _Message('Workout complete'),
                    TimerRunStopped() => const _Message('Workout stopped'),
                    TimerRunInProgress(
                      :final segment,
                      :final remaining,
                    ) =>
                      _Segment(segment: segment, remaining: remaining),
                    TimerRunPaused(:final segment, :final remaining) =>
                      _Segment(
                        segment: segment,
                        remaining: remaining,
                        paused: true,
                      ),
                  },
                ),
                _TransportBar(state: state, on: look.on, under: look.color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Text(text, style: Theme.of(context).textTheme.displayMedium),
      );
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.segment,
    required this.remaining,
    this.paused = false,
  });

  final ScriptSegment segment;
  final Duration? remaining;
  final bool paused;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final isRest = segment.type == SegmentType.rest ||
        segment.type == SegmentType.roundRest;
    final exercise = _currentExercise(context, segment.exerciseIndex);
    // While resting or getting ready, show what comes next.
    final shown = segment.type == SegmentType.work
        ? exercise
        : _nextExercise(context, segment);
    final reps = exercise?.targetReps;
    final isReps = segment.isOpenEnded;
    final title = isRest ? 'Rest' : exercise?.name ?? segment.label;
    final hasClip =
        !isRest && (exercise?.videoLocalPath ?? exercise?.videoUrl) != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (paused) Text('Paused', style: text.titleLarge),
        Text(
          title,
          style: text.displaySmall,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 12),
        if (isRest)
          _NextUp(rest: segment)
        else if (segment.totalSets case final total?)
          _SetPlates(done: segment.setIndex ?? 0, total: total),
        if (hasClip) ...[
          const SizedBox(height: 16),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: ExerciseMediaView(
                localPath: exercise?.videoLocalPath,
                url: exercise?.videoUrl,
                label: exercise?.name,
                reduceMotion: MediaQuery.of(context).disableAnimations,
              ),
            ),
          ),
        ],
        if (!hasClip && ExerciseMotionView.has(shown?.exerciseId)) ...[
          const SizedBox(height: 8),
          Expanded(
            flex: 3,
            child: ExerciseMotionView(
              exerciseId: shown!.exerciseId,
              name: shown.name,
              color: text.displaySmall?.color ?? Plate.ink,
              playing: !paused,
            ),
          ),
        ],
        Expanded(
          flex: 2,
          child: Semantics(
            label: isReps
                ? (reps == null ? 'Do your reps' : '$reps reps')
                : '${(remaining ?? Duration.zero).inSeconds} seconds left',
            excludeSemantics: true,
            child: FittedBox(
              alignment: Alignment.centerLeft,
              child: _BigNumber(
                number: isReps
                    ? '${reps ?? 'Go'}'
                    : _fmtDuration(remaining ?? Duration.zero),
                unit: isReps && reps != null ? 'reps' : null,
              ),
            ),
          ),
        ),
        if (isRest && !paused)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Colors.white, width: 1.5),
            ),
            onPressed: () => context.read<TimerBloc>().add(
                  const TimerEvent.extendRequested(Duration(seconds: 20)),
                ),
            icon: const Icon(Icons.add),
            label: const Text('20 seconds'),
          ),
        if (isReps && !isRest && !paused && _countable(exercise))
          _RepCount(key: ValueKey(segment), target: reps),
        if (isReps && !isRest && !paused)
          _LogSetButton(segment: segment, exercise: exercise),
        if (paused) const _PausedOptions(),
        const SizedBox(height: 16),
      ],
    );
  }
}

/// Standing leg moves, where the body itself goes up and down.
bool _countable(ActiveExercise? exercise) {
  final traits = exerciseTraits[exercise?.exerciseId];
  return traits != null &&
      traits.kind == MoveKind.legs &&
      !traits.traits.contains(ExerciseTrait.floor) &&
      !traits.traits.contains(ExerciseTrait.hold);
}

/// Null unless counting is on and something was counted.
int? _countedReps() {
  final count = getIt<RepSensor>().count;
  return count > 0 ? count : null;
}

/// Counts along, if the user turned it on, and says when the set is done.
class _RepCount extends StatefulWidget {
  const _RepCount({super.key, required this.target});
  final int? target;

  @override
  State<_RepCount> createState() => _RepCountState();
}

class _RepCountState extends State<_RepCount> {
  final _sensor = getIt<RepSensor>();
  bool _on = false;

  @override
  void initState() {
    super.initState();
    unawaited(_begin());
  }

  Future<void> _begin() async {
    final p = await getIt<WorkoutPreferencesStore>().load();
    if (!mounted || !p.countReps) return;
    _sensor
      ..addListener(_changed)
      ..start();
    setState(() => _on = true);
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    if (_sensor.count == widget.target) {
      unawaited(getIt<TtsService>().speak('${widget.target} done'));
    }
  }

  @override
  void dispose() {
    if (_on) {
      _sensor
        ..removeListener(_changed)
        ..finish();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _on
      ? Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            'Counted ${_sensor.count}',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
        )
      : const SizedBox.shrink();
}

class _BigNumber extends StatelessWidget {
  const _BigNumber({required this.number, this.unit});
  final String number;
  final String? unit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          number,
          style: text.displayLarge
              ?.copyWith(fontSize: 200, fontFeatures: AppTheme.clock),
        ),
        if (unit case final unit?) ...[
          const SizedBox(width: 12),
          Text(unit, style: text.displayMedium),
        ],
      ],
    );
  }
}

class _PausedOptions extends StatelessWidget {
  const _PausedOptions();

  @override
  Widget build(BuildContext context) {
    final listening =
        context.select<VoiceCommandCubit, bool>((c) => c.state.isEngaged);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (listening)
          Text(
            'Say “${VoiceCommand.resume.say}” to carry on from here, '
            '“${VoiceCommand.startOver.say}” to start again, or '
            '“${VoiceCommand.finish.say}” to end it.',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: Plate.chalk,
            side: const BorderSide(color: Plate.chalk, width: 1.5),
          ),
          onPressed: () => context
              .read<ActiveWorkoutBloc>()
              .add(const ActiveWorkoutEvent.restarted()),
          icon: const Icon(Icons.replay),
          label: const Text('Start from the beginning'),
        ),
      ],
    );
  }
}

/// One block per set: solid when done, outlined when still to do.
class _SetPlates extends StatelessWidget {
  const _SetPlates({required this.done, required this.total});
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final on = IconTheme.of(context).color!;
    return Semantics(
      label: 'Set ${done + 1} of $total',
      excludeSemantics: true,
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (var i = 0; i < total; i++)
            Container(
              width: i == done ? 36 : 14,
              height: 28,
              decoration: BoxDecoration(
                color: i <= done ? on : null,
                border: Border.all(color: on, width: 2),
                borderRadius: BorderRadius.circular(5),
              ),
            ),
          const SizedBox(width: 4),
          Text(
            'Set ${done + 1} of $total',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ],
      ),
    );
  }
}

class _NextUp extends StatelessWidget {
  const _NextUp({required this.rest});
  final ScriptSegment rest;

  @override
  Widget build(BuildContext context) {
    final segment = _nextWork(context, rest);
    if (segment == null) return const SizedBox.shrink();
    final name =
        _currentExercise(context, segment.exerciseIndex)?.name ?? segment.label;
    return Text(
      'Next: $name, set ${(segment.setIndex ?? 0) + 1}',
      style: Theme.of(context).textTheme.titleLarge,
    );
  }
}

/// The work after [rest], from the script, which knows supersets.
ScriptSegment? _nextWork(BuildContext context, ScriptSegment rest) {
  final segments = switch (context.watch<ActiveWorkoutBloc>().state) {
    ActiveWorkoutInProgress(:final script?) => script.segments,
    _ => const <ScriptSegment>[],
  };
  for (final segment in segments.skip(segments.indexOf(rest) + 1)) {
    if (segment.type == SegmentType.work) return segment;
  }
  return null;
}

ActiveExercise? _nextExercise(BuildContext context, ScriptSegment rest) =>
    _currentExercise(context, _nextWork(context, rest)?.exerciseIndex);

class _LogSetButton extends StatelessWidget {
  const _LogSetButton({required this.segment, required this.exercise});
  final ScriptSegment segment;
  final ActiveExercise? exercise;

  @override
  Widget build(BuildContext context) {
    final listening =
        context.select<VoiceCommandCubit, bool>((c) => c.state.isEngaged);
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: Plate.ink,
          foregroundColor: Plate.yellow,
          minimumSize: const Size.fromHeight(64),
        ),
        onPressed: () => _log(context),
        child: Text(listening
            ? 'Log set, or say “${VoiceCommand.done.say}”'
            : 'Log set'),
      ),
    );
  }

  Future<void> _log(BuildContext context) async {
    final timer = context.read<TimerBloc>();
    final active = context.read<ActiveWorkoutBloc>();
    final result = await showLogSetSheet(
      context,
      exerciseName: exercise?.name ?? segment.label,
      targetReps: _countedReps() ?? exercise?.targetReps,
      lastReps: exercise?.lastReps,
      lastWeight: exercise?.lastWeight,
    );
    if (result == null) return;
    active.add(
      ActiveWorkoutEvent.setLogged(
        exerciseIndex: segment.exerciseIndex ?? 0,
        setIndex: segment.setIndex ?? 0,
        reps: result.reps,
        weight: result.weight,
      ),
    );
    timer.add(const TimerEvent.skipRequested());
  }
}

class _MicButton extends StatelessWidget {
  const _MicButton();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<VoiceCommandCubit, VoiceCommandState>(
      builder: (context, state) {
        final (icon, label) = switch (state.status) {
          SttStatus.listening || SttStatus.mutedWhileSpeaking => (
              Icons.mic,
              'Listening'
            ),
          SttStatus.ready => (Icons.mic_none, 'Voice off'),
          SttStatus.permissionDenied => (Icons.mic_off, 'Microphone blocked'),
          SttStatus.error => (Icons.mic_off, 'Tap to listen again'),
          SttStatus.unavailable => (Icons.mic_off, 'Voice off'),
        };
        final text = Theme.of(context).textTheme;
        return TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: text.bodyLarge?.color),
          onPressed: () => context.read<VoiceCommandCubit>().toggle(),
          icon: Icon(icon),
          label: Text(label),
        );
      },
    );
  }
}

enum _StopChoice { later, end }

class _TransportBar extends StatelessWidget {
  const _TransportBar({
    required this.state,
    required this.on,
    required this.under,
  });

  final TimerState state;
  final Color on;
  final Color under;

  @override
  Widget build(BuildContext context) {
    final timer = context.read<TimerBloc>();
    final running = state is TimerRunInProgress;
    if (!running && state is! TimerRunPaused) return const SizedBox.shrink();

    ButtonStyle style(Color background, Color foreground) =>
        FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(64),
          padding: EdgeInsets.zero,
          backgroundColor: background,
          foregroundColor: foreground,
        );
    final quiet = style(on.withValues(alpha: 0.14), on);

    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            style: quiet,
            onPressed: () => _confirmStop(context),
            icon: const Icon(Icons.stop),
            label: const Text('Stop'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: running ? 1 : 2,
          child: FilledButton.icon(
            style: running ? quiet : style(Plate.yellow, Plate.ink),
            onPressed: () => timer.add(
              running
                  ? const TimerEvent.pauseRequested()
                  : const TimerEvent.resumeRequested(),
            ),
            icon: Icon(running ? Icons.pause : Icons.play_arrow),
            label: Text(running ? 'Pause' : 'Continue'),
          ),
        ),
        if (running) ...[
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.icon(
              style: quiet,
              onPressed: () => timer.add(const TimerEvent.skipRequested()),
              icon: const Icon(Icons.skip_next),
              label: const Text('Skip'),
            ),
          ),
        ],
      ],
    );
  }
}

Future<void> _confirmStop(BuildContext context) async {
  final timer = context.read<TimerBloc>();
  final choice = await showDialog<_StopChoice>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Stop workout?'),
      content: const Text(
        'The sets you finished are saved. Choose “Finish later” to carry on '
        'from this set next time.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Keep going'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_StopChoice.later),
          child: const Text('Finish later'),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Plate.red),
          onPressed: () => Navigator.of(context).pop(_StopChoice.end),
          child: const Text('Stop workout'),
        ),
      ],
    ),
  );
  switch (choice) {
    case _StopChoice.end:
      timer.add(const TimerEvent.stopRequested());
    case _StopChoice.later:
      // The session stays open, and Today offers to resume it.
      if (context.mounted) context.go('/');
    case null:
      break;
  }
}

ActiveExercise? _currentExercise(BuildContext context, int? index) =>
    _at(_exercisesOf(context.watch<ActiveWorkoutBloc>().state), index);

ActiveExercise? _at(List<ActiveExercise> exercises, int? index) {
  if (index == null || index < 0 || index >= exercises.length) return null;
  return exercises[index];
}

List<ActiveExercise> _exercisesOf(ActiveWorkoutState state) => switch (state) {
      ActiveWorkoutInProgress(:final exercises) => exercises,
      _ => const <ActiveExercise>[],
    };

String _fmtDuration(Duration d) {
  final total = d.inSeconds;
  final m = total ~/ 60;
  final s = total % 60;
  return m > 0 ? '$m:${s.toString().padLeft(2, '0')}' : '$s';
}
