import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/widgets/message_page.dart';
import '../../domain/history_repository.dart';
import '../session_detail/session_detail_cubit.dart';

class SessionDetailScreen extends StatelessWidget {
  const SessionDetailScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => getIt<SessionDetailCubit>()..load(sessionId),
      child: BlocBuilder<SessionDetailCubit, SessionDetailState>(
        builder: (context, state) => switch (state) {
          SessionDetailFailure() => const MessagePage.notFound(),
          SessionDetailLoading() => _frame(
              const Center(child: CircularProgressIndicator()),
            ),
          SessionDetailLoaded(:final detail) => _frame(_Detail(detail: detail)),
        },
      ),
    );
  }

  static Widget _frame(Widget child) => Scaffold(
        appBar: AppBar(title: const Text('Workout')),
        body: SafeArea(child: child),
      );
}

class _Detail extends StatelessWidget {
  const _Detail({required this.detail});

  final SessionDetail detail;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final duration = detail.endedAt?.difference(detail.startedAt);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(_fmtDate(detail.startedAt), style: text.titleLarge),
        const SizedBox(height: 4),
        Text(
          [
            if (duration != null) _fmtDuration(duration),
            if (detail.totalVolume != null)
              '${_n(detail.totalVolume!)} kg total',
          ].join(' · '),
          style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        for (final exercise in detail.exercises)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(exercise.name, style: text.titleMedium),
                  const SizedBox(height: 8),
                  for (final set in exercise.sets)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 56,
                            child: Text('Set ${set.setIndex + 1}',
                                style: text.bodyMedium
                                    ?.copyWith(color: scheme.onSurfaceVariant)),
                          ),
                          Text(_setLine(set), style: text.bodyLarge),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

String _setLine(LoggedSet s) {
  if (s.reps != null) {
    return s.weight != null
        ? '${s.reps} × ${_n(s.weight!)} kg'
        : '${s.reps} reps';
  }
  if (s.durationSeconds != null) {
    final m = s.durationSeconds! ~/ 60;
    final sec = s.durationSeconds! % 60;
    return m > 0
        ? '$m:${sec.toString().padLeft(2, '0')}'
        : '${s.durationSeconds}s';
  }
  return 'Not recorded';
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
