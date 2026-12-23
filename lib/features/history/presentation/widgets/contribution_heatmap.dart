import 'package:material_ui/material_ui.dart';

/// A calendar heatmap (flows §7): one cell per day, columns are weeks
/// (Sun–Sat), shaded by that day's training volume. Scrolls horizontally and
/// shows the most recent weeks by default.
class ContributionHeatmap extends StatelessWidget {
  const ContributionHeatmap({
    super.key,
    required this.intensities,
    this.weeks = 16,
    this.onDay,
  });

  /// Date-only → intensity (e.g. daily volume). Missing days read as zero.
  final Map<DateTime, double> intensities;
  final int weeks;

  /// Called when a day is tapped.
  final ValueChanged<DateTime>? onDay;

  static const double _cell = 18;
  static const double _gap = 3;
  static const double _col = _cell + _gap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final labelStyle = Theme.of(context).textTheme.labelSmall;
    final today = DateUtils.dateOnly(DateTime.now());
    final currentWeekStart = today.subtract(Duration(days: today.weekday % 7));
    final firstWeekStart =
        currentWeekStart.subtract(Duration(days: (weeks - 1) * 7));
    final maxV = intensities.values.fold<double>(0, (a, b) => b > a ? b : a);

    Color cellColor(DateTime d) {
      if (d.isAfter(today)) return Colors.transparent;
      final v = intensities[d] ?? 0;
      if (v <= 0) return scheme.surfaceContainerHighest;
      final ratio = maxV <= 0 ? 0.0 : v / maxV;
      final alpha = ratio >= 0.75
          ? 1.0
          : ratio >= 0.5
              ? 0.7
              : ratio >= 0.25
                  ? 0.45
                  : 0.22;
      return scheme.primary.withValues(alpha: alpha);
    }

    final headerCells = <Widget>[];
    final columns = <Widget>[];
    int? lastMonth;
    for (var w = 0; w < weeks; w++) {
      final weekStart = firstWeekStart.add(Duration(days: w * 7));
      final showLabel = weekStart.month != lastMonth;
      if (showLabel) lastMonth = weekStart.month;
      headerCells.add(SizedBox(
        width: _col,
        child: Text(showLabel ? _monthAbbr(weekStart.month) : '',
            style: labelStyle, softWrap: false, overflow: TextOverflow.visible),
      ));

      final days = <Widget>[
        for (var d = 0; d < 7; d++)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: weekStart.add(Duration(days: d)).isAfter(today)
                ? null
                : () => onDay?.call(weekStart.add(Duration(days: d))),
            child: Padding(
              padding: const EdgeInsets.all(_gap / 2),
              child: Container(
                width: _cell,
                height: _cell,
                decoration: BoxDecoration(
                  color: cellColor(weekStart.add(Duration(days: d))),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
      ];
      columns.add(Column(children: days));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          reverse: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: headerCells),
              Row(children: columns),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _Legend(scheme: scheme),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final labelStyle = Theme.of(context).textTheme.labelSmall;
    Widget swatch(Color c) => Container(
          width: 12,
          height: 12,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration:
              BoxDecoration(color: c, borderRadius: BorderRadius.circular(3)),
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Less', style: labelStyle),
        const SizedBox(width: 4),
        swatch(scheme.surfaceContainerHighest),
        swatch(scheme.primary.withValues(alpha: 0.22)),
        swatch(scheme.primary.withValues(alpha: 0.45)),
        swatch(scheme.primary.withValues(alpha: 0.7)),
        swatch(scheme.primary),
        const SizedBox(width: 4),
        Text('More', style: labelStyle),
      ],
    );
  }
}

String _monthAbbr(int m) => const [
      '',
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ][m];
