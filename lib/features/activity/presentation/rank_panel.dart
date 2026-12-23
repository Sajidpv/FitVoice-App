import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../data/activity_service.dart';
import '../domain/training_rank.dart';
import 'activity_builder.dart';
import 'body_map.dart';
import 'longer_view.dart';

/// The rank of whoever uses this phone, kept up to date.
class MyRank extends StatefulWidget {
  const MyRank({super.key});

  @override
  State<MyRank> createState() => _MyRankState();
}

class _MyRankState extends State<MyRank> {
  final _rank = getIt<ActivityService>().watchRank();

  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: _rank,
        builder: (context, snapshot) => switch (snapshot.data) {
          null => const SizedBox.shrink(),
          (:final rank, :final woman) => RankPanel(rank: rank, woman: woman),
        },
      );
}

/// What the workout just finished did for the rank.
class RankAfterWorkout extends StatefulWidget {
  const RankAfterWorkout({super.key});

  @override
  State<RankAfterWorkout> createState() => _RankAfterWorkoutState();
}

class _RankAfterWorkoutState extends State<RankAfterWorkout> {
  final _rank = getIt<ActivityService>().watchRank();

  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: _rank,
        builder: (context, snapshot) {
          final rank = snapshot.data?.rank;
          if (rank == null) return const SizedBox.shrink();
          final text = Theme.of(context).textTheme;
          final next = rank.rank.next;
          return Padding(
            padding: const EdgeInsets.fromLTRB(8, 24, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  rank.rankIsNew
                      ? 'New rank: ${rank.rank.label}'
                      : rank.rank.label,
                  style: text.headlineMedium,
                ),
                const SizedBox(height: 8),
                _Ladder(rank: rank),
                const SizedBox(height: 8),
                Text(
                  [
                    if (rank.lastPoints > 0) '+${rank.lastPoints} points',
                    if (next != null)
                      '${grouped(next.points - rank.points)} to ${next.label}',
                  ].join(', '),
                  style: text.titleMedium,
                ),
              ],
            ),
          );
        },
      );
}

/// Rank, and the body map that fills in week by week.
class RankPanel extends StatefulWidget {
  const RankPanel({super.key, required this.rank, required this.woman});

  final TrainingRank rank;
  final bool woman;

  @override
  State<RankPanel> createState() => _RankPanelState();
}

class _RankPanelState extends State<RankPanel>
    with SingleTickerProviderStateMixin {
  /// From the first week, 0, to now, 1.
  late final AnimationController _time =
      AnimationController(vsync: this, value: 1);

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  void _play() {
    final weeks = widget.rank.history.length;
    _time
      ..duration = Duration(milliseconds: (weeks * 220).clamp(1500, 6000))
      ..forward(from: 0);
  }

  Map<BodyPart, double> _at(double t) {
    final history = widget.rank.history;
    final x = t * (history.length - 1);
    final i = min(x.floor(), max(0, history.length - 2));
    final a = history[i], b = history[min(i + 1, history.length - 1)];
    return {
      for (final p in BodyPart.values) p: a[p]! + (b[p]! - a[p]!) * (x - i),
    };
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final r = widget.rank;
    final next = r.rank.next;
    final last = r.history.length - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TitleWithInfo(
          'Your rank',
          info: '${TrainingRank.perWorkout} points for a finished workout, up '
              'to two a day. ${TrainingRank.perWeekOnPlan} more for a week in '
              'which you did as many as your plan asks for. Time off '
              'does not cost points.\n\n'
              '${Rank.values.map((r) => '${r.label}: ${grouped(r.points)}').join('\n')}',
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Text(r.rank.label, style: text.displayMedium),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '${grouped(r.points)} points',
                style: text.titleMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _Ladder(rank: r),
        const SizedBox(height: 10),
        Text(
          next == null
              ? 'That is the highest rank.'
              : '${grouped(next.points - r.points)} points to ${next.label}',
          style: text.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          '${grouped(r.workoutsCounted)} '
          '${r.workoutsCounted == 1 ? 'workout' : 'workouts'}, '
          '${r.weeksOnPlan} ${r.weeksOnPlan == 1 ? 'week' : 'weeks'} on plan',
          style: text.bodyMedium,
        ),
        const SizedBox(height: 28),
        const TitleWithInfo(
          'Your muscles',
          info: 'The map shows how long and how steadily you have trained each '
              'part, from the strength sets you logged. It cannot see your '
              'body: how much a muscle really grows also depends on effort, '
              'protein, sleep and genes.\n\n'
              'Ten sets a week for a part count as one good week, fewer as '
              'part of one. Four weeks without any do not cost you anything; '
              'after that the level slowly falls. Warm-ups, stretches and '
              'cardio are not counted.\n\n'
              'Started: 1 good week\nBuilding: 4\nSolid: 10\nStrong: 20\n'
              'Peak: 36',
        ),
        AnimatedBuilder(
          animation: _time,
          builder: (context, _) {
            final week = (_time.value * last).round();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BodyMap(weeks: _at(_time.value), woman: widget.woman),
                const SizedBox(height: 8),
                const _Legend(),
                if (last >= 2)
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Play from the start',
                        onPressed: _play,
                        icon: const Icon(Icons.play_arrow),
                      ),
                      Expanded(
                        child: Slider(
                          value: _time.value,
                          onChanged: (v) => _time.value = v,
                        ),
                      ),
                      SizedBox(
                        width: 72,
                        child: Text(
                          week == last ? 'Now' : 'Week $week',
                          style: text.titleMedium,
                        ),
                      ),
                    ],
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        for (final p in BodyPart.values) _part(context, p, r.muscles[p]!),
      ],
    );
  }

  Widget _part(BuildContext context, BodyPart part, double weeks) {
    final text = Theme.of(context).textTheme;
    final level = MuscleLevel.of(weeks);
    final next = level.next;
    final left = next == null ? 0 : (next.weeks - weeks).ceil();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: BodyMap.ramp(Theme.of(context).brightness)[level.index],
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(part.label, style: text.bodyLarge)),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(level.label, style: text.titleMedium),
              if (next != null)
                Text(
                  '$left good ${left == 1 ? 'week' : 'weeks'} to ${next.label}',
                  style: text.bodySmall,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// All ranks as steps, the reached ones filled.
class _Ladder extends StatelessWidget {
  const _Ladder({required this.rank});
  final TrainingRank rank;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Rank ${rank.rank.index + 1} of ${Rank.values.length}',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final r in Rank.values)
            Expanded(
              child: Container(
                height: 14.0 + 5 * r.index,
                margin: const EdgeInsets.only(right: 4),
                alignment: Alignment.centerLeft,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: FractionallySizedBox(
                  widthFactor: r.index < rank.rank.index
                      ? 1
                      : r == rank.rank
                          ? max(.08, rank.toNext)
                          : 0,
                  child: ColoredBox(
                    color: scheme.primaryContainer,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final ramp = BodyMap.ramp(Theme.of(context).brightness);
    final style = Theme.of(context).textTheme.labelSmall;
    return Row(
      children: [
        for (final l in MuscleLevel.values)
          Expanded(
            child: Column(
              children: [
                Container(
                  height: 8,
                  margin: const EdgeInsets.symmetric(horizontal: 1),
                  color: ramp[l.index],
                ),
                const SizedBox(height: 4),
                Text(l.label, style: style),
              ],
            ),
          ),
      ],
    );
  }
}
