import 'dart:async';

import 'package:injectable/injectable.dart';

import '../bloc/timer_state.dart';
import 'coach_voice.dart';
import 'workout_cue_planner.dart';

/// Spoken coaching for a run (TDD §6). Two faces:
///  - a generic speaker ([speak]/[stop]) for one-off lines, and
///  - [announce], fed [TimerState] transitions, which emits the segment
///    intros / halfway / 10-seconds / 3-2-1 cues via the pure cue planner.
///
/// [speaking] is the half-duplex signal: STT mutes itself while this is true
/// so the recogniser never transcribes our own voice.
abstract class TtsService {
  Future<void> speak(String text);
  Future<void> stop();

  /// True for the duration of an utterance (start → completion/cancel/error).
  Stream<bool> get speaking;
  bool get isSpeaking;

  TtsVerbosity get verbosity;
  set verbosity(TtsVerbosity value);

  /// Whether to say "three, two, one".
  set countsDown(bool value);

  /// 0 to 1, on top of the phone's own volume.
  Future<void> setVolume(double value);

  /// React to a timer state; speaks any cues due this tick.
  void announce(TimerState state);

  /// Clear per-session cue memory so a new run re-announces from its first
  /// segment. Call when a fresh session starts.
  void reset();

  Future<void> dispose();
}

@LazySingleton(as: TtsService)
class DeviceTtsService implements TtsService {
  late final CoachVoice _voice = CoachVoice(_setSpeaking);
  final StreamController<bool> _speakingController =
      StreamController<bool>.broadcast();
  final WorkoutCuePlanner _planner = WorkoutCuePlanner();

  bool _isSpeaking = false;

  @override
  Stream<bool> get speaking => _speakingController.stream;

  @override
  bool get isSpeaking => _isSpeaking;

  @override
  TtsVerbosity get verbosity => _planner.verbosity;

  @override
  set verbosity(TtsVerbosity value) => _planner.verbosity = value;

  @override
  set countsDown(bool value) => _planner.countsDown = value;

  @override
  Future<void> speak(String text) async {
    if (text.trim().isEmpty) return;
    // Cues are time-critical (a "Two" must not queue behind a stale intro),
    // so this interrupts anything in flight.
    await _voice.speak(text);
  }

  @override
  Future<void> stop() => _voice.stop();

  @override
  Future<void> setVolume(double value) => _voice.setVolume(value);

  @override
  void announce(TimerState state) {
    switch (state) {
      case TimerRunInProgress(
          :final segmentIndex,
          :final segment,
          :final remaining,
          :final progress,
        ):
        final cues = _planner.onTick(
          index: segmentIndex,
          label: segment.label,
          isOpenEnded: segment.isOpenEnded,
          remaining: remaining,
          progress: progress,
        );
        for (final cue in cues) {
          unawaited(speak(cue.text));
        }
      case TimerRunCompleted():
      case TimerRunStopped():
        // Cut any in-flight cue when the run ends.
        unawaited(stop());
      case TimerInitial():
      case TimerRunPaused():
        break;
    }
  }

  @override
  void reset() => _planner.reset();

  void _setSpeaking(bool value) {
    _isSpeaking = value;
    if (!_speakingController.isClosed) _speakingController.add(value);
  }

  @override
  @disposeMethod
  Future<void> dispose() async {
    await _voice.stop();
    await _speakingController.close();
  }
}
