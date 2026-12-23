import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/injection.dart';
import '../../exercise_motion/exercise_sheet.dart';
import '../data/activity_service.dart';
import '../domain/progress_stats.dart';
import '../domain/progress_summary.dart';
import 'activity_builder.dart';

/// A heading with an explanation behind a small button.
class TitleWithInfo extends StatelessWidget {
  const TitleWithInfo(this.title, {super.key, required this.info});

  final String title;
  final String info;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Flexible(
            child: Text(
              title,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
          IconButton(
            tooltip: 'About “$title”',
            icon: const Icon(Icons.info_outline),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: Text(title),
                content: SingleChildScrollView(child: Text(info)),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
}

/// Weeks and months: totals, balance between muscles, bests and milestones.
class LongerView extends StatefulWidget {
  const LongerView({super.key});

  @override
  State<LongerView> createState() => _LongerViewState();
}

class _LongerViewState extends State<LongerView> {
  ProgressRange _range = ProgressRange.month;
  late Stream<ProgressStats> _stats =
      getIt<ActivityService>().watchProgress(_range);
  bool _allBests = false;

  void _choose(ProgressRange range) => setState(() {
        _range = range;
        _stats = getIt<ActivityService>().watchProgress(range);
      });

  static String _hours(int minutes) => minutes < 100
      ? '$minutes min'
      : '${(minutes / 60).toStringAsFixed(minutes < 600 ? 1 : 0)} h';

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return StreamBuilder<ProgressStats>(
      stream: _stats,
      builder: (context, snapshot) {
        final s = snapshot.data;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TitleWithInfo(
              'Over time',
              info: 'Totals for the time you choose, up to and including '
                  'today. The line under each compares it with the same '
                  'length of time just before.',
            ),
            const SizedBox(height: 8),
            if (s != null && s.isEmpty)
              const Text(
                'Totals, the muscles you train, personal bests and streaks '
                'show here after your first workout or walk.',
              )
            else ...[
            SegmentedButton<ProgressRange>(
              segments: [
                for (final r in ProgressRange.values)
                  ButtonSegment(value: r, label: Text(r.label)),
              ],
              showSelectedIcon: false,
              selected: {_range},
              onSelectionChanged: (v) => _choose(v.first),
            ),
            const SizedBox(height: 20),
            if (s != null) ..._content(context, text, s),
            ],
          ],
        );
      },
    );
  }

  List<Widget> _content(BuildContext context, TextTheme text, ProgressStats s) {
    final scheme = Theme.of(context).colorScheme;
    final before = s.before;
    Widget total(String label, String value, int now, int? then) {
      final change = then == null ? null : now - then;
      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, style: text.displaySmall),
            Text(label, style: text.titleMedium),
            Text(
              switch (change) {
                null => 'No earlier record',
                0 => 'Same as before',
                > 0 => '$change more',
                _ => '${-change} fewer',
              },
              style: text.bodySmall,
            ),
          ],
        ),
      );
    }

    final most = s.muscles.fold(1, (m, x) => max(m, x.$2));
    final bests = _allBests ? s.bests : s.bests.take(5).toList();
    final next = s.nextMilestone;
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          total(
            'Workouts',
            '${s.now.workouts}',
            s.now.workouts,
            before?.workouts,
          ),
          total(
            'Active time',
            _hours(s.now.minutes),
            s.now.minutes,
            before?.minutes,
          ),
        ],
      ),
      const SizedBox(height: 16),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          total('Sets', grouped(s.now.sets), s.now.sets, before?.sets),
          total(
            'Active days',
            '${s.now.activeDays}',
            s.now.activeDays,
            before?.activeDays,
          ),
        ],
      ),
      const SizedBox(height: 28),
      Text(
        _range == ProgressRange.year
            ? 'Active minutes, four weeks at a time'
            : 'Active minutes each week',
        style: text.titleMedium,
      ),
      const SizedBox(height: 8),
      _Bars(bars: s.bars),
      if (s.insights.isNotEmpty) ...[
        const SizedBox(height: 28),
        Text('What it tells you', style: text.headlineSmall),
        const SizedBox(height: 8),
        for (final i in s.insights)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(i, style: text.bodyLarge),
          ),
      ],
      const SizedBox(height: 20),
      const TitleWithInfo(
        'Muscles you trained',
        info: 'How many sets worked each part of the body in the time you '
            'chose. One set can count for several parts. Around ten sets a '
            'week for each is plenty for most people, and four already build '
            'strength.',
      ),
      if (s.now.sets == 0)
        const Text('Finish a workout and it shows here.')
      else
        for (final (name, sets) in s.muscles)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Semantics(
              label: '$name: $sets sets',
              excludeSemantics: true,
              child: Row(
                children: [
                  SizedBox(
                    width: 124,
                    child: Text(name, style: text.bodyLarge),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) => Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          height: 16,
                          width: max(2, box.maxWidth * sets / most),
                          decoration: BoxDecoration(
                            color: sets == 0
                                ? scheme.outlineVariant
                                : scheme.primary,
                            borderRadius: const BorderRadius.horizontal(
                              right: Radius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 48,
                    child: Text(
                      '$sets',
                      textAlign: TextAlign.end,
                      style: text.titleMedium,
                    ),
                  ),
                ],
              ),
            ),
          ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          onPressed: () => context.push('/plans/exercises'),
          child: const Text('Find an exercise for a muscle'),
        ),
      ),
      const SizedBox(height: 20),
      const TitleWithInfo(
        'Personal bests',
        info: 'Your heaviest set in each exercise, or the most reps when there '
            'is no weight. Only sets counted in reps can be a best. Tap one to '
            'see the exercise.',
      ),
      if (s.bests.isEmpty)
        const Text(
          'Log the reps and weight of a set, and your best shows here.',
        )
      else ...[
        for (final b in bests)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(b.name),
            subtitle: Text(
              '${MaterialLocalizations.of(context).formatMediumDate(b.at)}'
              '${b.recent ? ', new' : ''}',
            ),
            trailing: Text(b.what, style: text.titleMedium),
            onTap: () => showExerciseSheet(context, b.exerciseId, b.name),
          ),
        if (s.bests.length > 5)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _allBests = !_allBests),
              child: Text(_allBests ? 'Show fewer' : 'Show all ${s.bests.length}'),
            ),
          ),
      ],
      const SizedBox(height: 20),
      const TitleWithInfo(
        'Keeping it up',
        info: 'A week counts when it has at least one finished workout. The '
            'week that is still running cannot break a streak.',
      ),
      Text(
        s.weekStreak == 0
            ? 'No weeks in a row yet. One workout this week starts it.'
            : '${s.weekStreak} ${s.weekStreak == 1 ? 'week' : 'weeks in a row'}'
                ' with a workout.'
                '${s.longestStreak > s.weekStreak ? ' Your longest is ${s.longestStreak}.' : ''}',
        style: text.bodyLarge,
      ),
      const SizedBox(height: 12),
      Text(
        s.allWorkouts == 0
            ? 'Finish a workout to the end and it counts here.'
            : '${grouped(s.allWorkouts)} finished '
                '${s.allWorkouts == 1 ? 'workout' : 'workouts'} in all'
                '${next == null ? '.' : ', ${next - s.allWorkouts} more to '
                    'reach $next.'}',
        style: text.bodyLarge,
      ),
      if (next != null) ...[
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: (s.allWorkouts - (s.lastMilestone ?? 0)) /
              (next - (s.lastMilestone ?? 0)),
          minHeight: 10,
          borderRadius: BorderRadius.circular(5),
          semanticsLabel: 'On the way to $next workouts',
        ),
      ],
    ];
  }
}

/// One bar for each stretch of time. Tap for the exact number.
class _Bars extends StatefulWidget {
  const _Bars({required this.bars});
  final List<({DateTime from, int minutes})> bars;

  @override
  State<_Bars> createState() => _BarsState();
}

class _BarsState extends State<_Bars> {
  static const _height = 112.0;
  int? _chosen;

  @override
  void didUpdateWidget(_Bars old) {
    super.didUpdateWidget(old);
    if (old.bars.length != widget.bars.length) _chosen = null;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final bars = widget.bars;
    // A quiet month should look quiet.
    final top = bars.fold(60, (m, b) => max(m, b.minutes));
    final chosen = _chosen ?? bars.length - 1;
    String day(DateTime d) => '${d.day}/${d.month}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: _height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, b) in bars.indexed)
                Expanded(
                  child: Semantics(
                    button: true,
                    label: 'From ${day(b.from)}: ${b.minutes} active minutes',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _chosen = i),
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Container(
                          height: max(3, _height * b.minutes / top),
                          margin: EdgeInsets.symmetric(
                            horizontal: bars.length > 6 ? 2 : 8,
                          ),
                          decoration: BoxDecoration(
                            color: b.minutes == 0
                                ? scheme.outlineVariant
                                : scheme.primary
                                    .withValues(alpha: i == chosen ? 1 : .55),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(day(bars.first.from), style: text.bodySmall),
            Text('Today', style: text.bodySmall),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'From ${day(bars[chosen].from)}: ${bars[chosen].minutes} min',
          style: text.titleMedium,
        ),
      ],
    );
  }
}

/// Weight as a line. Tap or drag to read a point.
class WeightChart extends StatefulWidget {
  const WeightChart({super.key, required this.weights});
  final List<WeightEntry> weights;

  @override
  State<WeightChart> createState() => _WeightChartState();
}

class _WeightChartState extends State<WeightChart> {
  int? _chosen;

  static String _kg(double v) => '${v.toStringAsFixed(1)} kg';

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final list = widget.weights.length > 60
        ? widget.weights.sublist(widget.weights.length - 60)
        : widget.weights;
    final i = (_chosen ?? list.length - 1).clamp(0, list.length - 1);
    final dates = MaterialLocalizations.of(context);
    return Semantics(
      label: 'Weight from ${_kg(list.first.kg)} to ${_kg(list.last.kg)}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              void read(Offset at) {
                final points = _WeightPainter.place(list, box.biggest.width);
                var best = 0;
                for (var k = 1; k < points.length; k++) {
                  if ((points[k].dx - at.dx).abs() <
                      (points[best].dx - at.dx).abs()) {
                    best = k;
                  }
                }
                setState(() => _chosen = best);
              }

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => read(d.localPosition),
                onHorizontalDragUpdate: (d) => read(d.localPosition),
                child: CustomPaint(
                  size: Size(box.maxWidth, _WeightPainter.height),
                  painter: _WeightPainter(
                    list,
                    i,
                    scheme.primary,
                    scheme.surface,
                    scheme.outlineVariant,
                  ),
                ),
              );
            },
          ),
          Text(
            '${dates.formatMediumDate(list[i].at)}: ${_kg(list[i].kg)}',
            style: text.titleMedium,
          ),
        ],
      ),
    );
  }
}

class _WeightPainter extends CustomPainter {
  _WeightPainter(this.list, this.chosen, this.line, this.surface, this.grid);

  final List<WeightEntry> list;
  final int chosen;
  final Color line;
  final Color surface;
  final Color grid;

  static const height = 110.0;
  static const _pad = 10.0;

  static List<Offset> place(List<WeightEntry> list, double width) {
    final first = list.first.at.millisecondsSinceEpoch;
    final span = max(1, list.last.at.millisecondsSinceEpoch - first);
    var low = list.map((w) => w.kg).reduce(min);
    var high = list.map((w) => w.kg).reduce(max);
    // Daily ups and downs of a kilo must not look like a mountain range.
    if (high - low < 4) {
      final middle = (high + low) / 2;
      low = middle - 2;
      high = middle + 2;
    }
    return [
      for (final w in list)
        Offset(
          _pad +
              (width - 2 * _pad) *
                  (w.at.millisecondsSinceEpoch - first) /
                  span,
          height - _pad - (height - 2 * _pad) * (w.kg - low) / (high - low),
        ),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final points = place(list, size.width);
    canvas.drawLine(
      Offset(0, size.height - 1),
      Offset(size.width, size.height - 1),
      Paint()..color = grid,
    );
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    canvas
      ..drawCircle(points[chosen], 7, Paint()..color = surface)
      ..drawCircle(points[chosen], 5, Paint()..color = line);
  }

  @override
  bool shouldRepaint(_WeightPainter old) =>
      old.list != list || old.chosen != chosen || old.line != line;
}
