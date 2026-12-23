import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/database/app_database.dart';
import '../../../core/di/injection.dart';
import '../data/activity_service.dart';
import '../domain/progress_summary.dart';
import '../domain/step_analysis.dart';
import 'activity_builder.dart';
import 'day_screen.dart';
import 'longer_view.dart';
import 'weight_dialog.dart';

/// This week at a glance: totals, day by day, what stands out, walks, weight.
class WeekPanel extends StatelessWidget {
  const WeekPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ActivityBuilder(
      builder: (context, data) {
        final s = data.summary;
        final walks = data.walks.take(10).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TitleWithInfo(
              'This week',
              info: 'An active minute is one in which you move enough to '
                  'breathe faster: a workout, or walking at about 100 steps a '
                  'minute. Adults are advised to get 150 to 300 a week, and '
                  'muscle training on two days.',
            ),
            const SizedBox(height: 4),
            Text(
              '${s.weekMinutes} of ${ProgressSummary.weeklyMinutes} active '
              'minutes',
              style: text.titleLarge,
            ),
            Text(
              [
                '${s.weekWorkouts} ${s.weekWorkouts == 1 ? 'workout' : 'workouts'}',
                if (s.weekSteps > 0) '${grouped(s.weekSteps)} steps',
              ].join(', '),
            ),
            const SizedBox(height: 16),
            _WeekBars(days: s.thisWeek, today: s.today.day),
            if (s.insights.isNotEmpty) ...[
              const SizedBox(height: 28),
              Text('What stands out', style: text.headlineSmall),
              const SizedBox(height: 8),
              for (final insight in s.insights)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(insight, style: text.bodyLarge),
                ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    data.weights.isEmpty
                        ? 'No weight logged yet'
                        : 'Weight: ${data.weights.last.kg.toStringAsFixed(1)} kg',
                    style: text.titleMedium,
                  ),
                ),
                TextButton(
                  onPressed: () => showWeightDialog(context),
                  child: const Text('Log weight'),
                ),
              ],
            ),
            if (data.weights.length >= 2)
              WeightChart(weights: data.weights),
            if (walks.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text('Walks and runs', style: text.headlineSmall),
              for (final w in walks)
                WalkTile(
                  walk: w,
                  heightCm: data.profile?.heightCm,
                ),
            ],
            const SizedBox(height: 28),
          ],
        );
      },
    );
  }
}

/// Active minutes for each day, with the number on top.
class _WeekBars extends StatelessWidget {
  const _WeekBars({required this.days, required this.today});

  final List<DaySummary> days;
  final DateTime today;

  static const _height = 96.0;
  static const _names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    // A quiet week should look quiet, so the scale never drops below this.
    final top =
        days.fold(30, (m, d) => d.activeMinutes > m ? d.activeMinutes : m);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final (i, d) in days.indexed)
          Expanded(
            child: InkWell(
              onTap:
                  d.day.isAfter(today) ? null : () => openDay(context, d.day),
              child: Semantics(
                label: '${_names[i]}: ${d.activeMinutes} active minutes, '
                    '${d.steps} steps',
                excludeSemantics: true,
                child: Column(
                  children: [
                    Text(
                      d.day.isAfter(today) ? '' : '${d.activeMinutes}',
                      style: text.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    Container(
                      height: 3 + (_height - 3) * d.activeMinutes / top,
                      margin: const EdgeInsets.symmetric(horizontal: 5),
                      decoration: BoxDecoration(
                        color: d.activeMinutes > 0
                            ? scheme.primary
                            : scheme.outlineVariant,
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4)),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _names[i],
                      style: d.day == today
                          ? text.bodySmall
                              ?.copyWith(fontWeight: FontWeight.w600)
                          : text.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class WalkTile extends StatelessWidget {
  const WalkTile({super.key, required this.walk, required this.heightCm});

  final Walk walk;
  final double? heightCm;

  @override
  Widget build(BuildContext context) {
    final km = StepAnalysis.kilometres(
      walk.steps,
      heightCm: heightCm,
      isRun: walk.isRun,
    );
    final d = walk.startedAt;
    final time = TimeOfDay.fromDateTime(d).format(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: () => context.push('/history/walk/${walk.id}'),
      leading: Icon(walk.isRun ? Icons.directions_run : Icons.directions_walk),
      title: Text(
        '${walk.seconds ~/ 60} minutes'
        '${walk.metres != null ? ', ${(walk.metres! / 1000).toStringAsFixed(2)} km' : walk.steps > 0 ? ', about ${km.toStringAsFixed(1)} km' : ''}',
      ),
      subtitle: Text(
        '${d.day}/${d.month}, $time'
        '${walk.isAutomatic ? ', noticed automatically' : ''}',
      ),
      trailing: walk.isAutomatic
          ? null
          : IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.close),
              onPressed: () => getIt<ActivityService>().deleteWalk(walk.id),
            ),
    );
  }
}
