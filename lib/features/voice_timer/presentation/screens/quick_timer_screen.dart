import 'dart:async';

import 'package:fitvoice/core/di/injection.dart';
import 'package:fitvoice/core/theme/app_theme.dart';
import 'package:fitvoice/core/theme/phase_flood.dart';
import 'package:fitvoice/features/active_workout/presentation/bloc/timer_bloc.dart';
import 'package:fitvoice/features/active_workout/presentation/bloc/timer_event.dart';
import 'package:fitvoice/features/active_workout/presentation/bloc/timer_state.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/timer_sound_player.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Standalone quick timer (flows §5). Voice input (STT "five minutes")
/// attaches in Phase 4 and dispatches the SAME TimerDurationSubmitted event.
/// Buttons are always rendered; voice is sugar (TDD §6).
class QuickTimerScreen extends StatelessWidget {
  const QuickTimerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => getIt<TimerBloc>(),
      child: const _QuickTimerView(),
    );
  }
}

class _QuickTimerView extends StatefulWidget {
  const _QuickTimerView();

  @override
  State<_QuickTimerView> createState() => _QuickTimerViewState();
}

class _QuickTimerViewState extends State<_QuickTimerView> {
  final _sounds = getIt<TimerSoundPlayer>();

  @override
  void initState() {
    super.initState();
    unawaited(_sounds.prepare());
  }

  @override
  void dispose() {
    unawaited(_sounds.stop());
    super.dispose();
  }

  static String _fmt(Duration d) {
    final m = d.inMinutes.toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Quick Timer')),
      body: Center(
        child: BlocConsumer<TimerBloc, TimerState>(
          listener: (_, state) => _sounds.follow(state),
          builder: (context, state) {
            final bloc = context.read<TimerBloc>();
            return switch (state) {
              TimerInitial() => _DurationPicker(
                  onPick: (d) =>
                      bloc.add(TimerEvent.durationSubmitted(d))),
              TimerRunInProgress(:final remaining, :final progress) =>
                _RunningView(
                  time: _fmt(remaining ?? Duration.zero),
                  progress: progress,
                  paused: false,
                  onPause: () =>
                      bloc.add(const TimerEvent.pauseRequested()),
                  onResume: () =>
                      bloc.add(const TimerEvent.resumeRequested()),
                  onStop: () => bloc.add(const TimerEvent.stopRequested()),
                ),
              TimerRunPaused(:final remaining, :final progress) =>
                _RunningView(
                  time: _fmt(remaining ?? Duration.zero),
                  progress: progress,
                  paused: true,
                  onPause: () =>
                      bloc.add(const TimerEvent.pauseRequested()),
                  onResume: () =>
                      bloc.add(const TimerEvent.resumeRequested()),
                  onStop: () => bloc.add(const TimerEvent.stopRequested()),
                ),
              TimerRunCompleted() => _DoneView(
                  label: 'Time!',
                  onRestart: () =>
                      bloc.add(const TimerEvent.durationSubmitted(
                          Duration(minutes: 5)))),
              TimerRunStopped() => _DoneView(
                  label: 'Stopped',
                  onRestart: () =>
                      bloc.add(const TimerEvent.durationSubmitted(
                          Duration(minutes: 5)))),
            };
          },
        ),
      ),
    );
  }
}

class _DurationPicker extends StatelessWidget {
  const _DurationPicker({required this.onPick});
  final void Function(Duration) onPick;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Pick a duration'),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          children: [
            for (final minutes in const [1, 3, 5, 10])
              FilledButton(
                // ≥48dp targets (PDD §7)
                style: FilledButton.styleFrom(
                    minimumSize: const Size(72, 48)),
                onPressed: () => onPick(Duration(minutes: minutes)),
                child: Text('$minutes min'),
              ),
          ],
        ),
      ],
    );
  }
}

class _RunningView extends StatelessWidget {
  const _RunningView({
    required this.time,
    required this.progress,
    required this.paused,
    required this.onPause,
    required this.onResume,
    required this.onStop,
  });

  final String time;
  final double? progress;
  final bool paused;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return PhaseFlood(
      color: Plate.yellow,
      spent: Plate.yellowSpent,
      progress: progress,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Expanded(
              child: FittedBox(
                child: Text(
                  time,
                  style: text.displayLarge?.copyWith(
                    fontSize: 200,
                    color: Plate.ink,
                    fontFeatures: AppTheme.clock,
                  ),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Plate.ink,
                      side: const BorderSide(color: Plate.ink, width: 1.5),
                      minimumSize: const Size.fromHeight(64),
                    ),
                    onPressed: onStop,
                    child: const Text('Stop'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Plate.ink,
                      foregroundColor: Plate.yellow,
                      minimumSize: const Size.fromHeight(64),
                    ),
                    onPressed: paused ? onResume : onPause,
                    child: Text(paused ? 'Continue' : 'Pause'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DoneView extends StatelessWidget {
  const _DoneView({required this.label, required this.onRestart});
  final String label;
  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: Theme.of(context).textTheme.displaySmall),
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(160, 48)),
          onPressed: onRestart,
          child: const Text('Start 5 min'),
        ),
      ],
    );
  }
}
