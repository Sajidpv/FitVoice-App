import '../entities/script_segment.dart';

/// Decides when a timed set has completed, given the stream of timer segments.
///
/// The engine auto-advances finite-duration `work` segments (time/AMRAP), so
/// they leave no set_log unless something records them on completion — which
/// is what this drives. Open-ended work segments are reps-based (logged
/// manually via the set sheet) and rest segments are never logged.
///
/// Pure and stateful: feed it each timer observation via [onSegment]; it
/// returns the work segment that just *finished* (to be logged), or null.
class TimedSetTracker {
  ScriptSegment? _pendingWork;
  int? _pendingIndex;

  /// Forgets the set in progress without completing it, for a fresh start.
  void reset() {
    _pendingWork = null;
    _pendingIndex = null;
  }

  /// [segment]/[index] describe the currently-active segment (null when there
  /// is none, e.g. the run ended or hasn't started). [terminal] is true when
  /// the run completed or was stopped.
  ///
  /// Returns the finite-duration work segment that just completed, if the
  /// observation marks the end of the one being tracked; otherwise null.
  ScriptSegment? onSegment({
    ScriptSegment? segment,
    int? index,
    required bool terminal,
  }) {
    ScriptSegment? completed;

    // The tracked work set ends when the timer moves to a different segment or
    // the run finishes.
    if (_pendingWork != null &&
        (terminal || (index != null && index != _pendingIndex))) {
      completed = _pendingWork;
      _pendingWork = null;
      _pendingIndex = null;
    }

    // Begin tracking a newly-entered finite-duration work segment.
    if (!terminal &&
        segment != null &&
        segment.type == SegmentType.work &&
        segment.duration != null &&
        index != _pendingIndex) {
      _pendingWork = segment;
      _pendingIndex = index;
    }

    return completed;
  }
}
