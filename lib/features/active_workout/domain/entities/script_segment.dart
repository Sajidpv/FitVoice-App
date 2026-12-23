import 'package:equatable/equatable.dart';

/// Segment kinds (TDD §5). `roundRest` reserved for circuit schemes.
enum SegmentType { prepare, work, rest, roundRest }

/// One step of a compiled session.
///
/// [duration] == null means open-ended (reps-based work): the engine never
/// auto-advances it; it ends only via skip/complete (user taps
/// "Done — log set", flows §4).
class ScriptSegment extends Equatable {
  const ScriptSegment({
    required this.type,
    required this.label,
    this.duration,
    this.exerciseIndex,
    this.setIndex,
    this.totalSets,
  });

  final SegmentType type;

  /// Human/TTS-facing label ("Push-ups — set 2 of 3", "Rest").
  final String label;
  final Duration? duration;

  /// Hooks for set logging in the active_workout feature (Phase 4).
  final int? exerciseIndex;
  final int? setIndex;
  final int? totalSets;

  bool get isOpenEnded => duration == null;

  @override
  List<Object?> get props =>
      [type, label, duration, exerciseIndex, setIndex, totalSets];
}

/// Compiled, immutable list of segments the engine consumes (TDD §5).
class SessionScript extends Equatable {
  SessionScript(List<ScriptSegment> segments)
      : segments = List.unmodifiable(segments) {
    if (segments.isEmpty) {
      throw ArgumentError('SessionScript requires at least one segment');
    }
  }

  final List<ScriptSegment> segments;

  Duration? get totalTimedDuration {
    if (segments.any((s) => s.isOpenEnded)) return null;
    return segments.fold<Duration>(Duration.zero, (acc, s) => acc + s.duration!);
  }

  @override
  List<Object?> get props => [segments];
}
