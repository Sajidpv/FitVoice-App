import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/injection.dart';
import '../../core/platform.dart';
import '../../core/theme/app_theme.dart';
import '../active_workout/presentation/voice/keyword_detector.dart';
import '../active_workout/presentation/voice/stt_service.dart';
import '../active_workout/presentation/voice/voice_command.dart';
import '../active_workout/presentation/voice/voice_profile_store.dart';

/// Learns how the user says each command: three times each, hands-free.
class LearnVoiceScreen extends StatefulWidget {
  const LearnVoiceScreen({super.key, this.next = '/'});

  /// Where to go when there is nothing to return to, as in onboarding.
  final String next;

  @override
  State<LearnVoiceScreen> createState() => _LearnVoiceScreenState();
}

enum _Stage { starting, listening, saving, done, failed }

class _LearnVoiceScreenState extends State<LearnVoiceScreen> {
  final _stt = getIt<SttService>();
  StreamSubscription<HeardTake>? _sub;
  StreamSubscription<VoiceCommand>? _practice;
  VoiceCommand? _heard;
  _Stage _stage = _Stage.starting;
  String _problem = '';
  int _phrase = 0;
  int _takes = 0;
  bool _different = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    final ok = await _stt.initialize();
    if (!mounted) return;
    if (!ok) {
      return _fail(
        _stt.currentStatus == SttStatus.permissionDenied
            ? 'Allow the microphone for FitVoice in $deviceSettings, then '
                'come back.'
            : 'Voice control is not available '
                '${hasPhoneSensors ? 'on this phone' : 'in this browser'}.',
      );
    }
    _sub = _stt.takes.listen(_onTake);
    await _stt.startListening();
    _stt.teach(_phrase);
    if (mounted) setState(() => _stage = _Stage.listening);
  }

  void _fail(String problem) => setState(() {
        _stage = _Stage.failed;
        _problem = problem;
      });

  void _onTake(HeardTake take) {
    if (!mounted || _stage != _Stage.listening || take.phrase != _phrase) {
      return;
    }
    setState(() {
      _takes = take.takes;
      _different = !take.accepted;
    });
    if (take.takes >= KeywordDetector.takesNeeded) unawaited(_advance());
  }

  Future<void> _advance() async {
    if (_phrase + 1 < taughtPhrases.length) {
      setState(() {
        _phrase++;
        _takes = 0;
        _different = false;
      });
      _stt.teach(_phrase);
      return;
    }
    setState(() => _stage = _Stage.saving);
    final profile = await _stt.finishTeaching();
    await _stt.stopListening();
    if (profile != null) await getIt<VoiceProfileStore>().save(profile);
    if (!mounted) return;
    if (profile == null) {
      return _fail('That did not work. Please try again in a quieter place.');
    }
    // Practice straight away, with nothing at stake.
    _stt.teach(null);
    _practice = _stt.commands.listen((command) {
      if (mounted) setState(() => _heard = command);
    });
    await _stt.startListening();
    if (mounted) setState(() => _stage = _Stage.done);
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    unawaited(_practice?.cancel());
    _stt.teach(null);
    unawaited(_stt.stopListening());
    super.dispose();
  }

  void _leave() => context.canPop() ? context.pop() : context.go(widget.next);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final listening = _stage == _Stage.listening;
    final (title, detail) = switch (_stage) {
      _Stage.starting => (
          'Getting ready',
          hasPhoneSensors ? '' : 'The first time, this downloads about 10 MB.',
        ),
      _Stage.listening => (
          '“${taughtPhrases[_phrase].say}”',
          _different
              ? 'That sounded different. Say it the way you will in a workout.'
              : 'Say it ${KeywordDetector.takesNeeded} times, with a short '
                  'pause each time.',
        ),
      _Stage.saving => ('Learning your voice', 'A few seconds.'),
      _Stage.done => (
          _heard == null ? 'Now try it' : 'Heard: ${_heard!.label}',
          'Put the phone where it lies when you train, step back, and say '
              '“pause”, “stop” or “continue”. If it often '
              'gets one wrong, teach it again from Settings.',
        ),
      _Stage.failed => ('Not possible right now', _problem),
    };
    return Scaffold(
      appBar: AppBar(
        title: const Text('Teach my voice'),
        actions: [
          if (_stage != _Stage.done)
            TextButton(onPressed: _leave, child: const Text('Not now')),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (listening)
                Text(
                  '${_phrase + 1} of ${taughtPhrases.length}',
                  style: text.titleMedium,
                ),
              const Spacer(),
              Text(title, style: text.displayMedium),
              const SizedBox(height: 24),
              if (listening) ...[
                Semantics(
                  label: '$_takes of ${KeywordDetector.takesNeeded} heard',
                  child: Row(
                    children: [
                      for (var i = 0; i < KeywordDetector.takesNeeded; i++)
                        Expanded(
                          child: Container(
                            height: 20,
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              color: i < _takes
                                  ? Plate.green
                                  : Theme.of(context)
                                      .colorScheme
                                      .outlineVariant,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
              ],
              Text(detail, style: text.titleLarge),
              const Spacer(flex: 2),
              if (listening)
                const Text(
                  'Hold the phone at arm’s length in a quiet room. Recordings are not kept or sent anywhere.',
                ),
              if (_stage == _Stage.done)
                FilledButton(onPressed: _leave, child: const Text('Done')),
            ],
          ),
        ),
      ),
    );
  }
}
