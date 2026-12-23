import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/di/injection.dart';
import '../../../activity/presentation/day_screen.dart';
import '../../../activity/presentation/longer_view.dart';
import '../../../activity/presentation/rank_panel.dart';
import '../../../activity/presentation/week_panel.dart';
import '../../domain/history_repository.dart';
import '../history_cubit.dart';
import '../widgets/contribution_heatmap.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => getIt<HistoryCubit>()..watch(),
      child: Scaffold(
        appBar: AppBar(title: const Text('Progress')),
        body: SafeArea(
          child: BlocBuilder<HistoryCubit, HistoryState>(
            builder: (context, state) => switch (state) {
              HistoryLoading() =>
                const Center(child: CircularProgressIndicator()),
              HistoryFailure(:final failure) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(failure.message, textAlign: TextAlign.center),
                  ),
                ),
              HistoryLoaded(:final entries, :final intensities) =>
                _History(entries: entries, intensities: intensities),
            },
          ),
        ),
      ),
    );
  }
}

class _History extends StatefulWidget {
  const _History({required this.entries, required this.intensities});

  final List<WorkoutHistoryEntry> entries;
  final Map<DateTime, double> intensities;

  @override
  State<_History> createState() => _HistoryState();
}

class _HistoryState extends State<_History> {
  static const _few = 5;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final entries = widget.entries;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const WeekPanel(),
        const MyRank(),
        const SizedBox(height: 28),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Workouts', style: text.titleMedium),
                const SizedBox(height: 12),
                ContributionHeatmap(
                  intensities: widget.intensities,
                  onDay: (day) => openDay(context, day),
                ),
                const SizedBox(height: 8),
                const Text('Tap a day to see everything you did.'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (entries.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: Column(
              children: [
                Icon(Icons.history,
                    size: 40,
                    color: Theme.of(context).colorScheme.onSurfaceVariant),
                const SizedBox(height: 12),
                Text('No workouts logged yet',
                    style: text.titleMedium, textAlign: TextAlign.center),
                const SizedBox(height: 4),
                Text('Finish a session and it will show up here.',
                    style: text.bodyMedium, textAlign: TextAlign.center),
              ],
            ),
          )
        else ...[
          for (final entry in _all ? entries : entries.take(_few))
            WorkoutTile(entry: entry),
          if (entries.length > _few)
            TextButton(
              onPressed: () => setState(() => _all = !_all),
              child: Text(
                _all ? 'Show fewer' : 'Show all ${entries.length} workouts',
              ),
            ),
        ],
        const SizedBox(height: 28),
        const LongerView(),
        const SizedBox(height: 32),
      ],
    );
  }
}

class WorkoutTile extends StatelessWidget {
  const WorkoutTile({super.key, required this.entry});

  final WorkoutHistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtitle = [
      _fmtDate(entry.startedAt),
      if (entry.duration != null) _fmtDuration(entry.duration!),
      '${entry.sets} ${entry.sets == 1 ? 'set' : 'sets'}',
      if (entry.totalVolume != null) '${_n(entry.totalVolume!)} kg',
      if (!entry.completed) 'ended early',
    ].join(', ');

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: scheme.primaryContainer,
          child: Icon(Icons.fitness_center, color: scheme.onPrimaryContainer),
        ),
        title: Text(entry.name),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push('/history/workout/${entry.sessionId}'),
      ),
    );
  }
}

String _n(num n) =>
    n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(1);

String _fmtDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  return h > 0 ? '${h}h ${m}m' : '$m min';
}

String _fmtDate(DateTime d) {
  const days = ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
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
  ];
  return '${days[d.weekday]}, ${months[d.month]} ${d.day}';
}
