import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/services/clock_service.dart';
import '../../../../core/settings/workout_preferences.dart';
import '../../../../core/settings/workout_preferences_store.dart';
import '../../../profile/domain/user_profile.dart';
import '../../../profile/presentation/doctor_widgets.dart';
import '../../../profile/profile_service.dart';
import '../../../workout_plans/domain/entities/plan.dart';
import '../../../workout_plans/domain/repositories/plan_repository.dart';

/// The one card for what to do today: the user's own plan, together with any
/// other workouts that have a time today. Without a plan it invites to make
/// one, and before a doctor's yes it says to ask first.
class TodayWorkouts extends StatefulWidget {
  const TodayWorkouts({super.key});

  @override
  State<TodayWorkouts> createState() => _TodayWorkoutsState();
}

class _TodayWorkoutsState extends State<TodayWorkouts> {
  final Stream<WorkoutPreferences> _preferences =
      getIt<WorkoutPreferencesStore>().watch();
  final Stream<List<Plan>> _plans = getIt<PlanRepository>().watchPlans();
  final Stream<UserProfile?> _profile = getIt<ProfileService>().watch();

  @override
  Widget build(BuildContext context) => StreamBuilder<UserProfile?>(
        stream: _profile,
        builder: (context, profile) => StreamBuilder<WorkoutPreferences>(
          stream: _preferences,
          builder: (context, preferences) => StreamBuilder<List<Plan>>(
            stream: _plans,
            builder: (context, plans) {
              final p = preferences.data;
              final all = plans.data;
              if (profile.connectionState == ConnectionState.waiting ||
                  p == null ||
                  all == null) {
                return const SizedBox.shrink();
              }
              return Card(
                margin: const EdgeInsets.only(bottom: 32),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _content(context, profile.data, p, all),
                  ),
                ),
              );
            },
          ),
        ),
      );

  List<Widget> _content(
    BuildContext context,
    UserProfile? profile,
    WorkoutPreferences preferences,
    List<Plan> plans,
  ) {
    final text = Theme.of(context).textTheme;
    final askDoctor = profile?.askDoctorFirst ?? false;
    final names = {
      for (final plan in plans)
        if (!askDoctor || plan.id != ProfileService.planId) plan.id: plan.name,
    };
    final ready = profile != null && names.containsKey(ProfileService.planId);
    final rows = [
      for (final t
          in preferences.timesOn(getIt<ClockService>().now().weekday))
        if (names[t.planId ?? ProfileService.planId] case final name?)
          (t.planId ?? ProfileService.planId, name, _when(context, t)),
    ];
    final ownTimes = [
      for (final (id, _, time) in rows)
        if (id == ProfileService.planId) time,
    ];

    // Only the own plan today: no list needed.
    if (ready && ownTimes.length == rows.length) {
      return [
        Text('My plan', style: text.headlineSmall),
        const SizedBox(height: 4),
        for (final time in ownTimes)
          Text('Today: $time', style: text.titleMedium),
        Text(_rhythm(profile)),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => _open(context, ProfileService.planId),
          child: const Text('See today’s workout'),
        ),
        _changeProfile(context),
      ];
    }

    return [
      if (rows.isNotEmpty) ...[
        Text('Today’s workouts', style: text.headlineSmall),
        for (final (id, name, time) in rows) _row(context, id, name, time),
        if (ready && ownTimes.isEmpty)
          _row(context, ProfileService.planId, 'My plan', _rhythm(profile)),
      ],
      if (ready)
        _changeProfile(context)
      else ...[
        if (rows.isNotEmpty) const Divider(height: 32),
        if (profile != null && askDoctor)
          DoctorFirst(profile: profile)
        else
          ..._invitation(context, profile),
      ],
    ];
  }

  List<Widget> _invitation(BuildContext context, UserProfile? profile) => [
        Text(
          profile == null ? 'Get a plan made for you' : 'No plan fits yet',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 4),
        Text(
          profile == null
              ? 'From your age, height, weight, goal and health.'
              : 'Too few exercises suit your answers and equipment. '
                  'Adding equipment may help.',
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => context.push('/settings/profile'),
          child: Text(profile == null ? 'Set it up' : 'Open my profile'),
        ),
      ];

  Widget _row(BuildContext context, String id, String name, String detail) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(name, style: Theme.of(context).textTheme.titleMedium),
        subtitle: Text(detail),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _open(context, id),
      );

  Widget _changeProfile(BuildContext context) => TextButton(
        onPressed: () => context.push('/settings/profile'),
        child: const Text('Change my profile'),
      );

  void _open(BuildContext context, String id) =>
      context.push('/plans/view?planId=$id');

  String _rhythm(UserProfile p) =>
      '${p.minutes} minutes, ${p.daysPerWeek} days a week';

  String _when(BuildContext context, WorkoutTime t) =>
      '${t.partOfDay}, ${TimeOfDay(
        hour: t.minute ~/ 60,
        minute: t.minute % 60,
      ).format(context)}';
}
