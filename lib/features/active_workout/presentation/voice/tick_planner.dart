import '../../../../core/settings/workout_preferences.dart';
import '../bloc/timer_state.dart';

/// The names are those of the files in assets/sounds. One for each second.
enum TimerSound {
  /// A soft tick, for most of the time.
  tick,

  /// The time is nearly up: a clear beep.
  beep,

  /// The time is up: one long beep.
  end,
}

/// Decides which sound belongs to this moment of the timer. Pure.
class TickPlanner {
  /// The last seconds, which beep.
  static const nearlyUp = 5;

  int? _index;
  int? _second;
  Duration? _left;

  /// The sound to start now, or null.
  TimerSound? next(TimerState state, TimerSounds mode) {
    if (state is! TimerRunInProgress) {
      final ranOut = state is TimerRunCompleted && _ranOut;
      if (state is! TimerRunPaused) _index = null;
      _second = null;
      _left = null;
      return ranOut && mode != TimerSounds.off ? TimerSound.end : null;
    }
    final ranOut = state.segmentIndex != _index && _index != null && _ranOut;
    if (state.segmentIndex != _index) _second = null;
    _index = state.segmentIndex;
    _left = state.remaining;
    if (mode == TimerSounds.off) return null;
    final left = state.remaining;
    final second = left?.inSeconds;
    if (ranOut) {
      // The long beep takes the place of this second's tick.
      _second = second;
      return TimerSound.end;
    }
    // Sets counted in reps have no clock.
    if (left == null || second == _second || left <= Duration.zero) {
      return null;
    }
    _second = second;
    if (second! < nearlyUp) return TimerSound.beep;
    return mode == TimerSounds.always ? TimerSound.tick : null;
  }

  /// Whether the last part ended by itself, not by being skipped.
  bool get _ranOut => _left != null && _left! < const Duration(seconds: 1);
}
