import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/injection.dart';
import '../../../core/platform.dart';
import '../../food/food_screen.dart';
import '../../food/food_service.dart';
import '../../profile/profile_service.dart';
import '../data/activity_service.dart';
import '../data/walk_tracker.dart';
import '../domain/daily_todos.dart';
import '../domain/progress_summary.dart';
import 'activity_builder.dart';
import 'weight_dialog.dart';

/// How today is going, and what is left to do.
class TodayPanel extends StatefulWidget {
  const TodayPanel({super.key});

  @override
  State<TodayPanel> createState() => _TodayPanelState();
}

class _TodayPanelState extends State<TodayPanel> {
  final _activity = getIt<ActivityService>();
  final _tracker = getIt<WalkTracker>();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    unawaited(_activity.refresh());
    unawaited(_tracker.restore());
    _lifecycle = AppLifecycleListener(
      onShow: () => unawaited(_activity.refresh()),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _turnOn() async {
    var on = false;
    try {
      on = await _activity.turnOn();
    } catch (_) {
      on = false;
    }
    if (on || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Steps cannot be counted yet. Allow physical activity for FitVoice '
          'in your phone settings, and update Google Play services.',
        ),
      ),
    );
  }

  Future<void> _open(TodoItem item) async {
    switch (item.kind) {
      case TodoKind.workout:
        await context.push('/plans/view?planId=${ProfileService.planId}');
      case TodoKind.steps:
        await context.push('/walk');
      case TodoKind.weight:
        await showWeightDialog(context);
      case TodoKind.own:
        await _activity.tick(item, done: !item.done);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ActivityBuilder(
      builder: (context, data) {
        final today = data.summary.today;
        return Padding(
          padding: const EdgeInsets.only(bottom: 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListenableBuilder(
                listenable: _tracker,
                builder: (context, _) => _tracker.walk == null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(bottom: 20),
                        child: FilledButton.icon(
                          onPressed: () => context.push('/walk'),
                          icon: const Icon(Icons.directions_walk),
                          label: Text(
                            _tracker.walk!.isRun
                                ? 'Back to your run'
                                : 'Back to your walk',
                          ),
                        ),
                      ),
              ),
              Text('Today so far', style: text.headlineMedium),
              const SizedBox(height: 8),
              if (data.countsSteps) ...[
                Text(
                  '${grouped(today.steps)} of ${grouped(data.stepGoal)} steps',
                  style: text.titleLarge,
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: (today.steps / data.stepGoal).clamp(0, 1).toDouble(),
                  minHeight: 10,
                  borderRadius: BorderRadius.circular(5),
                  semanticsLabel: 'Steps today',
                ),
                const SizedBox(height: 8),
              ],
              Text('${today.activeMinutes} active minutes'),
              if (!data.countsSteps && hasPhoneSensors)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _turnOn,
                    icon: const Icon(Icons.directions_walk),
                    label: const Text('Count my steps all day'),
                  ),
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      data.waterGoal == null
                          ? 'Water: ${litres(data.today.water)}'
                          : 'Water: ${litres(data.today.water)} of '
                              '${litres(data.waterGoal!)}',
                      style: text.titleMedium,
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () =>
                        getIt<FoodService>().drink(FoodService.glass),
                    icon: const Icon(Icons.local_drink_outlined),
                    label: const Text('+ Glass'),
                  ),
                ],
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => context.push('/food'),
                  icon: const Icon(Icons.restaurant),
                  label: const Text('Food and habits'),
                ),
              ),
              if (hasPhoneSensors)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => context.push('/pulse'),
                  icon: const Icon(Icons.favorite_border),
                  label: Text(
                    data.today.pulses.isEmpty
                        ? 'Check my heart rate'
                        : 'Heart rate: ${data.today.pulses.last}',
                  ),
                ),
              ),
              if (data.today.sleep case final night?)
                Text(
                  'Slept ${ProgressSummary.hours(night.to.difference(night.from))}',
                  style: text.titleMedium,
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: Text('To do', style: text.headlineMedium)),
                  IconButton(
                    tooltip: 'Add a to-do',
                    onPressed: () => showAddTodo(context),
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              if (data.todos.isEmpty)
                const Text('Nothing left. Add something of your own with +.'),
              for (final item in data.todos)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  minVerticalPadding: 4,
                  leading: Icon(
                    item.done ? Icons.check_circle : Icons.circle_outlined,
                    semanticLabel: item.done ? 'Done' : 'To do',
                  ),
                  title: Text(
                    item.title,
                    style: item.done
                        ? const TextStyle(
                            decoration: TextDecoration.lineThrough,
                          )
                        : null,
                  ),
                  subtitle: item.daily ? const Text('Every day') : null,
                  onTap: item.done && item.kind != TodoKind.own
                      ? null
                      : () => _open(item),
                  trailing: item.id == null
                      ? null
                      : IconButton(
                          tooltip: 'Delete ${item.title}',
                          icon: const Icon(Icons.close),
                          onPressed: () => _activity.deleteTodo(item.id!),
                        ),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final (label, icon, route) in const [
                    ('Track walk', Icons.directions_walk, '/walk'),
                    ('Track run', Icons.directions_run, '/walk?run=true'),
                  ]) ...[
                    if (route.contains('run')) const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => context.push(route),
                        icon: Icon(icon),
                        label: Text(label),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

Future<void> showAddTodo(BuildContext context) async {
  final result = await showDialog<(String, bool)>(
    context: context,
    builder: (_) => const _AddTodoDialog(),
  );
  if (result == null) return;
  await getIt<ActivityService>().addTodo(result.$1, daily: result.$2);
}

class _AddTodoDialog extends StatefulWidget {
  const _AddTodoDialog();

  @override
  State<_AddTodoDialog> createState() => _AddTodoDialogState();
}

class _AddTodoDialogState extends State<_AddTodoDialog> {
  final _title = TextEditingController();
  bool _daily = true;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _add() {
    if (_title.text.trim().isEmpty) return;
    Navigator.of(context).pop((_title.text, _daily));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Add a to-do'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _title,
              autofocus: true,
              maxLength: 80,
              decoration: const InputDecoration(hintText: 'Drink water'),
              onSubmitted: (_) => _add(),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Every day'),
              value: _daily,
              onChanged: (value) => setState(() => _daily = value),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(onPressed: _add, child: const Text('Add')),
        ],
      );
}
