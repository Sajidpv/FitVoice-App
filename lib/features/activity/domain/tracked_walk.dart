import 'dart:convert';

/// A walk or run in progress. Works from the clock and the phone's running
/// step total, so it stays right with the screen off or the app closed.
class TrackedWalk {
  const TrackedWalk({
    required this.startedAt,
    required this.isRun,
    required this.movingSince,
    this.lastCount,
    this.steps = 0,
    this.before = Duration.zero,
  });

  factory TrackedWalk.start(DateTime now, {required bool isRun}) =>
      TrackedWalk(startedAt: now, isRun: isRun, movingSince: now);

  static TrackedWalk? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      DateTime? time(String key) =>
          json[key] == null ? null : DateTime.parse(json[key] as String);
      return TrackedWalk(
        startedAt: time('startedAt')!,
        isRun: json['isRun'] as bool,
        movingSince: time('movingSince'),
        lastCount: json['lastCount'] as int?,
        steps: json['steps'] as int,
        before: Duration(seconds: json['before'] as int),
      );
    } catch (_) {
      return null;
    }
  }

  final DateTime startedAt;
  final bool isRun;

  /// Null while paused.
  final DateTime? movingSince;

  /// The phone's step total when [steps] was last brought up to date.
  final int? lastCount;
  final int steps;

  /// Time moving before the last pause.
  final Duration before;

  bool get isPaused => movingSince == null;

  Duration elapsed(DateTime now) =>
      before +
      (movingSince == null ? Duration.zero : now.difference(movingSince!));

  /// Takes a new step total from the phone.
  TrackedWalk counted(int count) {
    final last = lastCount;
    // The total starts again from zero when the phone restarts.
    final added = last == null
        ? 0
        : count >= last
            ? count - last
            : count;
    return _copy(lastCount: count, steps: isPaused ? steps : steps + added);
  }

  TrackedWalk pause(DateTime now) => isPaused
      ? this
      : TrackedWalk(
          startedAt: startedAt,
          isRun: isRun,
          movingSince: null,
          lastCount: lastCount,
          steps: steps,
          before: elapsed(now),
        );

  TrackedWalk resume(DateTime now) => isPaused ? _copy(movingSince: now) : this;

  TrackedWalk _copy({DateTime? movingSince, int? lastCount, int? steps}) =>
      TrackedWalk(
        startedAt: startedAt,
        isRun: isRun,
        movingSince: movingSince ?? this.movingSince,
        lastCount: lastCount ?? this.lastCount,
        steps: steps ?? this.steps,
        before: before,
      );

  String encode() => jsonEncode({
        'startedAt': startedAt.toIso8601String(),
        'isRun': isRun,
        'movingSince': movingSince?.toIso8601String(),
        'lastCount': lastCount,
        'steps': steps,
        'before': before.inSeconds,
      });
}
