import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/di/injection.dart';
import '../../core/notifications/reminder_service.dart';
import '../../core/platform.dart';
import '../../core/settings/workout_preferences.dart';
import '../../core/settings/workout_preferences_store.dart';
import '../profile/profile_service.dart';
import '../quick_workout/quick_workout_service.dart';
import '../workout_plans/domain/entities/plan.dart';
import '../workout_plans/domain/repositories/plan_repository.dart';

/// Several times a day, each with its days and its own workout.
class WorkoutTimesEditor extends StatefulWidget {
  const WorkoutTimesEditor({super.key, required this.preferences});

  final WorkoutPreferences preferences;

  @override
  State<WorkoutTimesEditor> createState() => _WorkoutTimesEditorState();
}

class _WorkoutTimesEditorState extends State<WorkoutTimesEditor> {
  final _store = getIt<WorkoutPreferencesStore>();
  late final Stream<List<Plan>> _plans = getIt<PlanRepository>().watchPlans();

  static const _dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _everyDay = {1, 2, 3, 4, 5, 6, 7};
  static const _suggested = [
    ('Morning', 7 * 60),
    ('Afternoon', 13 * 60),
    ('Evening', 18 * 60),
  ];

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// The times are kept even when notifications are refused: Today still
  /// shows them.
  Future<void> _save(
    WorkoutPreferences Function(WorkoutPreferences p) change, {
    bool ask = false,
  }) async {
    await _store.update(change);
    if (!hasPhoneSensors) return;
    final reminders = getIt<ReminderService>();
    try {
      if (ask && !await reminders.askPermission()) {
        _say('Saved, but allow notifications for FitVoice in $deviceSettings '
            'to be reminded.');
      }
      await reminders.apply(await _store.load());
    } catch (_) {
      _say('The reminder could not be set. Please try again.');
    }
  }

  Future<void> _add(int minute) => _save(
        (p) => p.copyWith(
          times: [...p.times, WorkoutTime(minute: minute, days: _everyDay)],
        ),
        ask: true,
      );

  Future<void> _replace(WorkoutTime old, WorkoutTime? next) => _save(
        (p) => p.copyWith(
          times: [
            for (final t in p.times)
              if (!identical(t, old) && t != old) t,
            if (next != null) next,
          ],
        ),
      );

  Future<int?> _pick(int minute) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
    );
    return picked == null ? null : picked.hour * 60 + picked.minute;
  }

  Future<void> _test() async {
    final reminders = getIt<ReminderService>();
    try {
      if (!await reminders.askPermission()) {
        _say('Allow notifications for FitVoice in $deviceSettings first.');
        return;
      }
      await reminders.apply(await _store.load());
      await reminders.showNow(
        title: 'Notifications are working',
        body: 'Your workout reminders will look and sound like this.',
      );
    } catch (_) {
      _say('The notification could not be shown.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.preferences;
    final text = Theme.of(context).textTheme;
    final free = p.times.length < WorkoutPreferences.maxTimes;
    return StreamBuilder<List<Plan>>(
      stream: _plans,
      builder: (context, snapshot) {
        final plans = [
          for (final plan in snapshot.data ?? const <Plan>[])
            if (plan.id != QuickWorkoutService.planId &&
                plan.id != ProfileService.planId)
              plan,
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              hasPhoneSensors
                  ? 'Once or several times a day, each with its own workout. '
                      'You get a reminder at that time.'
                  : 'Once or several times a day, each with its own workout. '
                      'They show on Today; reminders need the phone app.',
            ),
            for (final t in p.times)
              Card(
                key: ValueKey((t.minute, t.planId, t.days.length)),
                margin: const EdgeInsets.only(top: 12),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          TextButton(
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              textStyle: text.headlineSmall,
                            ),
                            onPressed: () async {
                              final minute = await _pick(t.minute);
                              if (minute == null) return;
                              await _replace(
                                t,
                                WorkoutTime(
                                  minute: minute,
                                  days: t.days,
                                  planId: t.planId,
                                ),
                              );
                            },
                            child: Text(
                              TimeOfDay(
                                hour: t.minute ~/ 60,
                                minute: t.minute % 60,
                              ).format(context),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: Text(t.partOfDay)),
                          IconButton(
                            tooltip: 'Delete this time',
                            icon: const Icon(Icons.close),
                            onPressed: () => _replace(t, null),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final (i, name) in _dayNames.indexed)
                            FilterChip(
                              showCheckmark: false,
                              label: Text(name),
                              selected: t.days.contains(i + 1),
                              onSelected: (on) {
                                final days = on
                                    ? {...t.days, i + 1}
                                    : ({...t.days}..remove(i + 1));
                                if (days.isEmpty) return;
                                unawaited(
                                  _replace(
                                    t,
                                    WorkoutTime(
                                      minute: t.minute,
                                      days: days,
                                      planId: t.planId,
                                    ),
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 8, top: 4),
                        child: DropdownButtonFormField<String?>(
                          isExpanded: true,
                          initialValue:
                              plans.any((x) => x.id == t.planId)
                                  ? t.planId
                                  : null,
                          decoration:
                              const InputDecoration(labelText: 'Workout'),
                          items: [
                            const DropdownMenuItem(child: Text('My plan')),
                            for (final plan in plans)
                              DropdownMenuItem(
                                value: plan.id,
                                child: Text(
                                  plan.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (id) => _replace(
                            t,
                            WorkoutTime(
                              minute: t.minute,
                              days: t.days,
                              planId: id,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 12),
            if (free)
              Wrap(
                spacing: 8,
                children: [
                  for (final (name, minute) in _suggested)
                    if (!p.times.any((t) => t.minute == minute))
                      ActionChip(
                        avatar: const Icon(Icons.add, size: 18),
                        label: Text(name),
                        onPressed: () => _add(minute),
                      ),
                  ActionChip(
                    avatar: const Icon(Icons.schedule, size: 18),
                    label: const Text('Another time'),
                    onPressed: () async {
                      final minute = await _pick(20 * 60);
                      if (minute != null) await _add(minute);
                    },
                  ),
                ],
              ),
            if (hasPhoneSensors && p.times.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text('Reminder sound'),
              const SizedBox(height: 8),
              SegmentedButton<ReminderSound>(
                segments: const [
                  ButtonSegment(
                    value: ReminderSound.chime,
                    label: Text('FitVoice'),
                  ),
                  ButtonSegment(
                    value: ReminderSound.phone,
                    label: Text('Phone’s own'),
                  ),
                  ButtonSegment(
                    value: ReminderSound.silent,
                    label: Text('Silent'),
                  ),
                ],
                showSelectedIcon: false,
                selected: {p.reminderSound},
                onSelectionChanged: (v) =>
                    _save((p) => p.copyWith(reminderSound: v.first)),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: _test,
                  child: const Text('Send a test notification'),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
