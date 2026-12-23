import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/injection.dart';
import '../../../core/platform.dart';
import '../../../core/settings/workout_preferences_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../active_workout/presentation/voice/stt_service.dart';
import '../../active_workout/presentation/voice/voice_command.dart';
import '../../profile/profile_service.dart';
import '../data/walk_tracker.dart';
import '../domain/route.dart';
import '../domain/step_analysis.dart';
import 'route_map.dart';

/// A walk or run being tracked. The phone can go in a pocket: time and steps
/// are caught up when the screen comes back.
class WalkScreen extends StatefulWidget {
  const WalkScreen({super.key, required this.isRun});

  final bool isRun;

  @override
  State<WalkScreen> createState() => _WalkScreenState();
}

class _WalkScreenState extends State<WalkScreen> {
  static const _screenNote = hasPhoneSensors
      ? 'You can lock the phone; tracking goes on.'
      : 'Keep this page open with the screen on, or the route stops.';

  final _tracker = getIt<WalkTracker>();
  final _stt = getIt<SttService>();
  StreamSubscription<VoiceCommand>? _commands;
  Timer? _clock;
  double? _heightCm;
  bool _listening = false;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    _tracker.addListener(_changed);
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => _changed());
    unawaited(_begin());
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _begin() async {
    await _tracker.start(isRun: widget.isRun);
    _heightCm = (await getIt<ProfileService>().load())?.heightCm;
    final preferences = await getIt<WorkoutPreferencesStore>().load();
    if (!mounted || !preferences.voiceControl) return;
    _commands = _stt.commands.listen(_onCommand);
    if (await _stt.initialize() && mounted) {
      await _stt.startListening();
      if (mounted) setState(() => _listening = true);
    }
  }

  void _onCommand(VoiceCommand command) {
    switch (command) {
      case VoiceCommand.pause || VoiceCommand.stop:
        unawaited(_tracker.pause());
      case VoiceCommand.resume:
        unawaited(_tracker.resume());
      case VoiceCommand.finish || VoiceCommand.done:
        unawaited(_finish());
      case VoiceCommand.startOver ||
            VoiceCommand.next ||
            VoiceCommand.skip ||
            VoiceCommand.closeApp ||
            VoiceCommand.rest:
        break; // nothing they could mean on a walk
    }
  }

  /// Says why before the phone asks, and that it stays here.
  Future<void> _toggleRoute() async {
    if (_tracker.mapsRoute) return _tracker.stopMapping();
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Track your route?'),
        content: const Text(
          'FitVoice uses your location only while a walk or run is being '
          'tracked${hasPhoneSensors ? ', also with the screen off,' : ''} to '
          'measure distance, pace and the shape of your route. The route stays '
          '$onThisDevice. The map pictures come from OpenStreetMap, which can '
          'tell roughly which area you look at. GPS uses more battery.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Not now'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Turn on'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    if (await _tracker.mapRoute() || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Turn on location, and allow it for FitVoice in $deviceSettings.',
        ),
      ),
    );
  }

  Future<void> _finish() async {
    if (_finishing) return;
    _finishing = true;
    final done = await _tracker.finish();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            done == null
                ? 'Less than a minute, so it was not saved.'
                : 'Saved: ${done.before.inMinutes} minutes'
                    '${done.steps > 0 ? ', ${done.steps} steps' : ''}.',
          ),
        ),
      );
    context.canPop() ? context.pop() : context.go('/');
  }

  @override
  void dispose() {
    _clock?.cancel();
    _tracker.removeListener(_changed);
    unawaited(_commands?.cancel());
    unawaited(_stt.stopListening());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final walk = _tracker.walk;
    final text = Theme.of(context).textTheme;
    final paused = walk?.isPaused ?? false;
    final isRun = walk?.isRun ?? widget.isRun;
    final time = _tracker.elapsed;
    final steps = walk?.steps ?? 0;
    final km =
        StepAnalysis.kilometres(steps, heightCm: _heightCm, isRun: isRun);
    final gps = _tracker.route.metres;
    final pace = WalkRoute.pace(gps, time);
    final (color, on) =
        paused ? (Plate.ink, Plate.chalk) : (Plate.yellow, Plate.ink);
    final clock = '${time.inMinutes}:'
        '${(time.inSeconds % 60).toString().padLeft(2, '0')}';

    return Scaffold(
      backgroundColor: color,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                paused ? 'Paused' : (isRun ? 'Running' : 'Walking'),
                style: text.displaySmall?.copyWith(color: on),
              ),
              Expanded(
                child: FittedBox(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    clock,
                    semanticsLabel: '${time.inMinutes} minutes',
                    style: text.displayLarge?.copyWith(
                      color: on,
                      fontSize: 200,
                      fontFeatures: AppTheme.clock,
                    ),
                  ),
                ),
              ),
              if (_tracker.mapsRoute || _tracker.route.points.length > 1)
                Expanded(
                  flex: 3,
                  child: _tracker.route.points.isEmpty
                      ? Center(
                          child: Text(
                            'Finding where you are. This is quicker outdoors.',
                            textAlign: TextAlign.center,
                            style: text.titleMedium?.copyWith(color: on),
                          ),
                        )
                      : RouteMap(route: _tracker.route, live: true),
                ),
              if (gps > 50)
                Text(
                  '${(gps / 1000).toStringAsFixed(2)} km'
                  '${pace == null ? '' : ', $pace a kilometre'}',
                  style: text.headlineMedium?.copyWith(color: on),
                ),
              Text(
                _tracker.countsSteps
                    ? '$steps steps${gps > 50 ? '' : ', about '
                        '${km.toStringAsFixed(1)} km'}'
                    : hasPhoneSensors
                        ? 'Only the time is tracked. Steps need a step sensor '
                            'and the physical activity permission.'
                        : 'Steps need the phone app.',
                style: text.headlineSmall?.copyWith(color: on),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: on,
                    padding: EdgeInsets.zero,
                  ),
                  onPressed: walk == null ? null : _toggleRoute,
                  icon: Icon(
                    _tracker.mapsRoute
                        ? Icons.location_on
                        : Icons.location_off_outlined,
                  ),
                  label: Text(
                    _tracker.mapsRoute
                        ? 'Route on. Tap to stop'
                        : 'Track my route with GPS',
                  ),
                ),
              ),
              Text(
                _listening
                    ? 'Say “${VoiceCommand.pause.say}”, “continue” or “finish '
                        'workout”. $_screenNote'
                    : _screenNote,
                style: text.bodyLarge?.copyWith(color: on),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  for (final (label, icon, action) in [
                    (
                      paused ? 'Continue' : 'Pause',
                      paused ? Icons.play_arrow : Icons.pause,
                      paused ? _tracker.resume : _tracker.pause,
                    ),
                    ('Finish', Icons.stop, _finish),
                  ]) ...[
                    if (label == 'Finish') const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(64),
                          backgroundColor: on.withValues(alpha: .14),
                          foregroundColor: on,
                        ),
                        onPressed: walk == null ? null : action,
                        icon: Icon(icon),
                        label: Text(label),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
