import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../data/activity_service.dart';
import '../data/pulse_camera.dart';
import '../domain/pulse_estimator.dart';

/// Measures the pulse from a fingertip on the camera.
class PulseScreen extends StatefulWidget {
  const PulseScreen({super.key});

  @override
  State<PulseScreen> createState() => _PulseScreenState();
}

class _PulseScreenState extends State<PulseScreen> {
  final _estimator = PulseEstimator();
  StreamSubscription<PulseSample>? _sub;
  Duration _from = Duration.zero;
  bool _finger = false;
  int? _result;
  String? _problem;

  bool get _measuring => _sub != null;

  void _start() {
    _estimator.clear();
    setState(() {
      _result = null;
      _problem = null;
      _finger = false;
    });
    _sub = getIt<PulseCamera>().watch().listen(
          _onSample,
          onError: (Object _) => _stop(
            problem: 'The camera could not be used. Allow the camera for '
                'FitVoice in your phone settings.',
          ),
        );
    setState(() {});
  }

  void _onSample(PulseSample s) {
    if (!mounted) return;
    if (!s.finger) {
      // Lifting the finger spoils the measurement, so begin again.
      _estimator.clear();
      if (_finger) setState(() => _finger = false);
      return;
    }
    if (!_finger) {
      _from = s.at;
      setState(() => _finger = true);
    }
    // Settling the finger moves the light about.
    if (s.at - _from < const Duration(seconds: 2)) return;
    final before = _estimator.covered.floor();
    _estimator.add(s.at, s.brightness);
    if (_estimator.covered.floor() != before) setState(() {});
    if (_estimator.covered >= PulseEstimator.seconds) {
      final bpm = _estimator.estimate();
      _stop(
        result: bpm,
        problem: bpm == null
            ? 'No clear beat. Rest your hand on a table, press lightly and '
                'keep still.'
            : null,
      );
      if (bpm != null) unawaited(getIt<ActivityService>().logPulse(bpm));
    }
  }

  void _stop({int? result, String? problem}) {
    unawaited(_sub?.cancel());
    _sub = null;
    if (mounted) {
      setState(() {
        _result = result;
        _problem = problem;
      });
    }
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final result = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('Heart rate')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Text(
                result != null
                    ? '$result beats a minute'
                    : _measuring
                        ? (_finger
                            ? 'Keep still'
                            : 'Cover the back camera and its light with a '
                                'fingertip')
                        : _problem ?? 'Check your heart rate with the camera',
                style: text.displaySmall,
              ),
              const SizedBox(height: 20),
              if (_measuring)
                LinearProgressIndicator(
                  value: _finger
                      ? (_estimator.covered / PulseEstimator.seconds)
                          .clamp(0, 1)
                          .toDouble()
                      : 0,
                  minHeight: 12,
                  borderRadius: BorderRadius.circular(6),
                )
              else
                Text(
                  result != null
                      ? 'Saved with today. For a resting pulse, sit quietly '
                          'for five minutes first.'
                      : 'It takes about 20 seconds. The light may feel warm.',
                  style: text.bodyLarge,
                ),
              const Spacer(flex: 2),
              const Text(
                'An estimate for fitness, not a medical device. It cannot '
                'check your heart. If you feel unwell, get medical help '
                'whatever it says.',
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _measuring ? _stop : _start,
                child: Text(
                  _measuring
                      ? 'Cancel'
                      : result == null && _problem == null
                          ? 'Start'
                          : 'Measure again',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
