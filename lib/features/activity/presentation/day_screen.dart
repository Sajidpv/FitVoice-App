import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/injection.dart';
import '../../food/food_guide.dart';
import '../../food/food_screen.dart';
import '../../food/food_service.dart';
import '../../history/domain/history_repository.dart';
import '../../history/presentation/screens/history_screen.dart';
import '../data/activity_service.dart';
import '../domain/progress_summary.dart';
import '../domain/step_analysis.dart';
import 'activity_builder.dart';
import 'week_panel.dart';

void openDay(BuildContext context, DateTime day) =>
    context.push('/history/day/${StepAnalysis.dayKey(day)}');

/// Everything recorded on one day.
class DayScreen extends StatefulWidget {
  const DayScreen({super.key, required this.day});

  final DateTime day;

  @override
  State<DayScreen> createState() => _DayScreenState();
}

class _DayScreenState extends State<DayScreen> {
  late final Stream<DayRecord> _record =
      getIt<ActivityService>().watchDay(widget.day);
  late final Stream<List<WorkoutHistoryEntry>> _workouts =
      getIt<HistoryRepository>().watchHistory();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget heading(String title) => Padding(
          padding: const EdgeInsets.only(top: 28, bottom: 8),
          child: Text(title, style: text.headlineSmall),
        );
    return Scaffold(
      appBar: AppBar(
        title: Text(
          MaterialLocalizations.of(context).formatFullDate(widget.day),
        ),
      ),
      body: StreamBuilder<DayRecord>(
        stream: _record,
        builder: (context, record) => StreamBuilder<List<WorkoutHistoryEntry>>(
          stream: _workouts,
          builder: (context, history) {
            final r = record.data;
            final all = history.data;
            if (r == null || all == null) {
              return const Center(child: CircularProgressIndicator());
            }
            final key = StepAnalysis.dayKey(widget.day);
            final workouts = [
              for (final w in all)
                if (StepAnalysis.dayKey(w.startedAt) == key) w,
            ];
            Iterable<DiaryNote> diary(String kind) =>
                r.diary.where((e) => e.kind == kind);
            final habits = {
              for (final e in diary(FoodService.habit)) e.note,
            };
            final meals = diary(FoodService.meal).toList();
            final nothing = workouts.isEmpty &&
                r.walks.isEmpty &&
                r.steps == 0 &&
                r.diary.isEmpty &&
                r.weight == null &&
                r.sleep == null &&
                r.pulses.isEmpty &&
                r.done.isEmpty;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
              children: [
                if (nothing)
                  Padding(
                    padding: const EdgeInsets.only(top: 32),
                    child: Text(
                      'Nothing was recorded on this day.',
                      style: text.titleLarge,
                    ),
                  ),
                if (r.steps > 0 || r.activeMinutes > 0) ...[
                  heading('Moving'),
                  if (r.steps > 0)
                    Text('${grouped(r.steps)} steps', style: text.titleLarge),
                  Text('${r.activeMinutes} active minutes'),
                ],
                if (r.sleep case final night?) ...[
                  heading('Sleep'),
                  Text(
                    ProgressSummary.hours(night.to.difference(night.from)),
                    style: text.titleLarge,
                  ),
                  Text(
                    '${TimeOfDay.fromDateTime(night.from).format(context)} to '
                    '${TimeOfDay.fromDateTime(night.to).format(context)}, '
                    'estimated by your phone',
                  ),
                ],
                if (r.pulses.isNotEmpty) ...[
                  heading('Heart rate'),
                  Text(
                    '${r.pulses.join(', ')} beats a minute',
                    style: text.titleMedium,
                  ),
                ],
                if (workouts.isNotEmpty) ...[
                  heading('Workouts'),
                  for (final w in workouts) WorkoutTile(entry: w),
                ],
                if (r.walks.isNotEmpty) ...[
                  heading('Walks and runs'),
                  for (final w in r.walks)
                    WalkTile(walk: w, heightCm: r.heightCm),
                ],
                if (r.water > 0 || meals.isNotEmpty || habits.isNotEmpty) ...[
                  heading('Food and water'),
                  if (r.water > 0)
                    Text(
                      '${litres(r.water)} of water',
                      style: text.titleMedium,
                    ),
                  for (final h in FoodGuide.all)
                    if (habits.contains(h.id)) _Line(h.title, Icons.check),
                  for (final m in meals) _Line(m.note, Icons.restaurant),
                ],
                if (r.done.isNotEmpty) ...[
                  heading('To-dos finished'),
                  for (final t in r.done) _Line(t, Icons.check),
                ],
                if (r.weight case final kg?) ...[
                  heading('Weight'),
                  Text('${kg.toStringAsFixed(1)} kg', style: text.titleMedium),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.title, this.icon);
  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(title)),
          ],
        ),
      );
}
