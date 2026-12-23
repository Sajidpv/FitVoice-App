import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/services/clock_service.dart';
import '../../../../core/settings/workout_preferences.dart';
import '../../../../core/settings/workout_preferences_store.dart';
import '../../../profile/profile_service.dart';
import '../../../workout_plans/domain/entities/plan.dart';
import '../../../workout_plans/domain/repositories/plan_repository.dart';

/// Today's workout times, each opening its own workout. Nothing without any.
class TodayTimes extends StatefulWidget {
  const TodayTimes({super.key});

  @override
  State<TodayTimes> createState() => _TodayTimesState();
}

class _TodayTimesState extends State<TodayTimes> {
  final Stream<WorkoutPreferences> _preferences =
      getIt<WorkoutPreferencesStore>().watch();
  final Stream<List<Plan>> _plans = getIt<PlanRepository>().watchPlans();

  @override
  Widget build(BuildContext context) => StreamBuilder<WorkoutPreferences>(
        stream: _preferences,
        builder: (context, preferences) => StreamBuilder<List<Plan>>(
          stream: _plans,
          builder: (context, plans) {
            final times = preferences.data
                    ?.timesOn(getIt<ClockService>().now().weekday) ??
                const <WorkoutTime>[];
            final names = {
              for (final p in plans.data ?? const <Plan>[]) p.id: p.name,
            };
            final rows = [
              for (final t in times)
                if (names[t.planId ?? ProfileService.planId] case final name?)
                  (t, name),
            ];
            if (rows.isEmpty) return const SizedBox.shrink();
            final text = Theme.of(context).textTheme;
            return Card(
              margin: const EdgeInsets.only(bottom: 20),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 12, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Today’s workouts', style: text.headlineSmall),
                    for (final (t, name) in rows)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(name, style: text.titleMedium),
                        subtitle: Text(
                          '${t.partOfDay}, ${TimeOfDay(
                            hour: t.minute ~/ 60,
                            minute: t.minute % 60,
                          ).format(context)}',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push(
                          '/plans/view?planId='
                          '${t.planId ?? ProfileService.planId}',
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      );
}
