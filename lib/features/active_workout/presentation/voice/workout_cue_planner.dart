/// How chatty the spoken coaching is (TDD §6 "configurable verbosity").
enum TtsVerbosity {
  /// Time calls only, no exercise names: for users who play music.
  countdown,

  /// Segment intros only — the bare "what am I doing now".
  minimal,

  /// Intros + the 10-seconds-left warning + the 3-2-1 countdown.
  normal,

  /// Everything in [normal] plus a halfway call on timed segments.
  full,
}

enum CueKind { segmentIntro, halfway, tenSecondsLeft, countdown }

/// A single thing to say, decided by [WorkoutCuePlanner].
class SpokenCue {
  const SpokenCue(this.kind, this.text);
  final CueKind kind;
  final String text;

  @override
  bool operator ==(Object other) =>
      other is SpokenCue && other.kind == kind && other.text == text;

  @override
  int get hashCode => Object.hash(kind, text);

  @override
  String toString() => 'SpokenCue($kind, "$text")';
}

/// Turns the stream of timer ticks into spoken cues, firing each cue at most
/// once per segment (TDD §6). Pure and deterministic: feed it the current
/// segment position and it returns what to say *now*. The TTS service owns the
/// actual speaking; this owns the "what and when".
///
/// Fires on exact whole-second crossings (`== 10`, `== 3/2/1`) rather than
/// `<=`, so a short segment never blurts "ten seconds left" the instant it
/// starts, and a backgrounding jump that skips a second simply skips that cue
/// (correct — you weren't watching).
class WorkoutCuePlanner {
  WorkoutCuePlanner({this.verbosity = TtsVerbosity.normal});

  TtsVerbosity verbosity;

  /// Off when the timer beeps through the last seconds by itself. Saying
  /// them too would cover the user's voice.
  bool countsDown = true;

  int? _segmentIndex;
  bool _halfwaySpoken = false;
  bool _tenSpoken = false;
  final Set<int> _countdownSpoken = {};

  /// Call on each in-progress tick. Returns the cues to speak this tick
  /// (usually zero or one).
  List<SpokenCue> onTick({
    required int index,
    required String label,
    required bool isOpenEnded,
    Duration? remaining,
    double? progress,
  }) {
    final cues = <SpokenCue>[];

    if (index != _segmentIndex) {
      _enterSegment(index);
      if (verbosity != TtsVerbosity.countdown) {
        cues.add(SpokenCue(CueKind.segmentIntro, label));
      }
    }

    // Open-ended (reps) segments have no clock, so no time-based cues.
    if (isOpenEnded || remaining == null) return cues;

    final secondsLeft = remaining.inSeconds;

    if (verbosity == TtsVerbosity.full &&
        !_halfwaySpoken &&
        progress != null &&
        progress >= 0.5) {
      _halfwaySpoken = true;
      cues.add(const SpokenCue(CueKind.halfway, 'Halfway'));
    }

    if (verbosity != TtsVerbosity.minimal) {
      if (!_tenSpoken && secondsLeft == 10) {
        _tenSpoken = true;
        cues.add(const SpokenCue(CueKind.tenSecondsLeft, 'Ten seconds left'));
      }
      if (countsDown &&
          secondsLeft >= 1 &&
          secondsLeft <= 3 &&
          !_countdownSpoken.contains(secondsLeft)) {
        _countdownSpoken.add(secondsLeft);
        cues.add(SpokenCue(CueKind.countdown, _countWord(secondsLeft)));
      }
    }

    return cues;
  }

  /// Reset between sessions so the first segment of a new run re-announces
  /// even if it shares an index with the previous run's last segment.
  void reset() {
    _segmentIndex = null;
    _resetSegmentCues();
  }

  void _enterSegment(int index) {
    _segmentIndex = index;
    _resetSegmentCues();
  }

  void _resetSegmentCues() {
    _halfwaySpoken = false;
    _tenSpoken = false;
    _countdownSpoken.clear();
  }

  String _countWord(int n) => switch (n) {
        3 => 'Three',
        2 => 'Two',
        _ => 'One',
      };
}
