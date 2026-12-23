/// Steps in one minute.
typedef StepMinute = ({DateTime at, int steps});

typedef Span = ({DateTime from, DateTime to});

class FoundWalk {
  const FoundWalk({
    required this.from,
    required this.to,
    required this.steps,
    required this.isRun,
  });

  final DateTime from;
  final DateTime to;
  final int steps;
  final bool isRun;
}

/// Makes sense of raw step counts. Pure.
abstract final class StepAnalysis {
  /// About 100 steps a minute is where walking becomes moderate exercise.
  static const briskCadence = 100;

  /// Slower than this is pottering about, not a walk.
  static const walkCadence = 60;
  static const runCadence = 140;
  static const _shortestWalk = 10;

  /// A red light or a chat does not end a walk.
  static const _allowedGap = 2;

  static String dayKey(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static bool _inside(DateTime at, List<Span> spans) =>
      spans.any((s) => !at.isBefore(s.from) && at.isBefore(s.to));

  static int totalSteps(List<StepMinute> minutes) =>
      minutes.fold(0, (sum, m) => sum + m.steps);

  /// Brisk minutes outside [workouts], whose minutes are counted already.
  static int briskMinutes(
    List<StepMinute> minutes, {
    List<Span> workouts = const [],
  }) =>
      minutes
          .where((m) => m.steps >= briskCadence && !_inside(m.at, workouts))
          .length;

  /// Walks of ten minutes or more that nobody asked to track.
  static List<FoundWalk> findWalks(
    List<StepMinute> minutes, {
    List<Span> ignore = const [],
  }) {
    final moving = [
      for (final m in minutes)
        if (m.steps >= walkCadence && !_inside(m.at, ignore)) m,
    ]..sort((a, b) => a.at.compareTo(b.at));
    final walks = <FoundWalk>[];
    var group = <StepMinute>[];
    void close() {
      if (group.isNotEmpty) {
        final to = group.last.at.add(const Duration(minutes: 1));
        final length = to.difference(group.first.at).inMinutes;
        if (length >= _shortestWalk) {
          final steps = totalSteps(group);
          walks.add(
            FoundWalk(
              from: group.first.at,
              to: to,
              steps: steps,
              isRun: steps / group.length >= runCadence,
            ),
          );
        }
      }
      group = [];
    }

    for (final m in moving) {
      if (group.isNotEmpty &&
          m.at.difference(group.last.at).inMinutes > _allowedGap + 1) {
        close();
      }
      group.add(m);
    }
    close();
    return walks;
  }

  /// A rough distance from height; stride grows with height and pace.
  static double kilometres(int steps, {double? heightCm, bool isRun = false}) =>
      steps * (heightCm ?? 168) / 100 * (isRun ? 0.65 : 0.414) / 1000;
}
