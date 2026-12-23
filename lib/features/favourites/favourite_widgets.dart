import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/app_database.dart' hide Plan;
import '../../core/di/injection.dart';
import '../../core/theme/app_theme.dart';
import '../exercise_motion/exercise_sheet.dart';
import '../exercise_motion/motion_view.dart';
import '../profile/presentation/doctor_widgets.dart';
import '../profile/profile_service.dart';
import '../quick_workout/quick_workout_service.dart';
import '../workout_plans/domain/entities/plan.dart';
import '../workout_plans/domain/repositories/plan_repository.dart';
import 'favourites.dart';

/// A heart that adds or removes one plan or exercise.
class FavouriteButton extends StatefulWidget {
  const FavouriteButton.plan(this.id, {super.key, required this.name})
      : isPlan = true;
  const FavouriteButton.exercise(this.id, {super.key, required this.name})
      : isPlan = false;

  final String id;
  final String name;
  final bool isPlan;

  @override
  State<FavouriteButton> createState() => _FavouriteButtonState();
}

class _FavouriteButtonState extends State<FavouriteButton> {
  final _store = getIt<FavouriteStore>();
  late final Stream<Favourites> _favourites = _store.watch();

  @override
  Widget build(BuildContext context) => StreamBuilder<Favourites>(
        stream: _favourites,
        builder: (context, snapshot) {
          final f = snapshot.data ?? const Favourites();
          final on =
              (widget.isPlan ? f.plans : f.exercises).contains(widget.id);
          return IconButton(
            isSelected: on,
            tooltip: on
                ? 'Remove ${widget.name} from favourites'
                : 'Add ${widget.name} to favourites',
            icon: const Icon(Icons.favorite_border),
            selectedIcon: const Icon(Icons.favorite, color: Plate.red),
            onPressed: () => widget.isPlan
                ? _store.togglePlan(widget.id)
                : _store.toggleExercise(widget.id),
          );
        },
      );
}

/// Starts [exercises] as one workout, right away.
Future<void> startExercises(
  BuildContext context,
  List<String> exercises,
  String name,
) async {
  final router = GoRouter.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final made = await getIt<QuickWorkoutService>().createFrom(exercises, name);
  if (made == QuickWorkoutResult.askDoctorFirst) {
    final profile = await getIt<ProfileService>().load();
    if (context.mounted && profile != null) {
      await showDoctorFirst(context, profile);
    }
  } else if (made.isMade) {
    await router.push('/workout?planId=${QuickWorkoutService.planId}');
  } else {
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Could not start that. These exercises may not suit your health '
          'answers.',
        ),
      ),
    );
  }
}

/// Everything marked with a heart. [few] is the short form for Today, which
/// shows nothing at all while there are none.
class FavouriteList extends StatefulWidget {
  const FavouriteList({super.key, this.few = false});
  final bool few;

  @override
  State<FavouriteList> createState() => _FavouriteListState();
}

class _FavouriteListState extends State<FavouriteList> {
  static const _shown = 3;

  final Stream<Favourites> _favourites = getIt<FavouriteStore>().watch();
  final Stream<List<Plan>> _plans = getIt<PlanRepository>().watchPlans();
  final Stream<List<Exercise>> _exercises =
      getIt<AppDatabase>().exercisesDao.watchAll();

  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: _favourites,
        builder: (context, favourites) => StreamBuilder(
          stream: _plans,
          builder: (context, plans) => StreamBuilder(
            stream: _exercises,
            builder: (context, exercises) {
              final f = favourites.data;
              if (f == null || !plans.hasData || !exercises.hasData) {
                return const SizedBox.shrink();
              }
              final planById = {for (final p in plans.data!) p.id: p};
              final exerciseById = {for (final e in exercises.data!) e.id: e};
              return _list(
                context,
                [for (final id in f.plans)
                  if (planById[id] case final p?) p],
                [for (final id in f.exercises)
                  if (exerciseById[id] case final e?) e],
              );
            },
          ),
        ),
      );

  Widget _list(BuildContext context, List<Plan> plans, List<Exercise> single) {
    final text = Theme.of(context).textTheme;
    final all = plans.length + single.length;
    if (all == 0) {
      return widget.few
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Text(
                'Tap the heart on a plan or an exercise, and it waits for you '
                'here and on Today.',
                style: text.bodyLarge,
              ),
            );
    }
    final shownPlans = widget.few ? plans.take(_shown).toList() : plans;
    final shownSingle = widget.few
        ? single.take(_shown - shownPlans.length).toList()
        : single;

    Widget heading(String s) => Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 4),
          child: Text(s, style: text.titleLarge),
        );

    final rows = <Widget>[
      if (!widget.few && plans.isNotEmpty) heading('Plans'),
      for (final p in shownPlans)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(p.name, style: text.titleMedium),
          subtitle: Text('${p.daysPerWeek} days a week, ${p.level}'),
          trailing: widget.few
              ? const Icon(Icons.chevron_right)
              : FavouriteButton.plan(p.id, name: p.name),
          onTap: () => context.push('/plans/view?planId=${p.id}'),
        ),
      if (!widget.few && single.isNotEmpty) heading('Exercises'),
      for (final e in shownSingle)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: SizedBox.square(
            dimension: 52,
            child: ExerciseMotionView(
              exerciseId: e.id,
              color: Theme.of(context).colorScheme.onSurface,
              playing: false,
            ),
          ),
          title: Text(e.name, style: text.titleMedium),
          subtitle: Text(muscleNames(e.muscleGroupsJson)),
          trailing: widget.few
              ? const Icon(Icons.chevron_right)
              : FavouriteButton.exercise(e.id, name: e.name),
          onTap: () => showExerciseSheet(context, e.id, e.name),
        ),
      if (single.length > 1) ...[
        const SizedBox(height: 8),
        FilledButton.tonal(
          onPressed: () => startExercises(
            context,
            [for (final e in single) e.id],
            'My favourites',
          ),
          child: Text('Start my ${single.length} exercises'),
        ),
        const SizedBox(height: 8),
      ],
      if (widget.few && all > shownPlans.length + shownSingle.length)
        TextButton(
          onPressed: () => context.go('/plans?show=favourites'),
          child: Text('See all $all'),
        ),
    ];
    if (!widget.few) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: rows,
      );
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 20),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Favourites', style: text.headlineSmall),
            ...rows,
          ],
        ),
      ),
    );
  }
}
