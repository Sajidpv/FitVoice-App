import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection.dart';
import '../../../favourites/favourite_widgets.dart';
import '../../../profile/profile_service.dart';
import '../../../quick_workout/quick_workout_service.dart';
import '../../domain/entities/plan.dart';
import '../../domain/repositories/plan_repository.dart';
import '../bloc/plan_filter.dart';
import '../bloc/workout_plans_bloc.dart';
import '../bloc/workout_plans_event.dart';
import '../bloc/workout_plans_state.dart';

/// Browse catalog and custom plans, and start one (flows §3).
class PlansScreen extends StatelessWidget {
  const PlansScreen({super.key, this.favourites = false});

  /// Open with the favourites showing.
  final bool favourites;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => WorkoutPlansBloc(getIt<PlanRepository>())
        ..add(const WorkoutPlansEvent.started()),
      child: Scaffold(
        appBar: AppBar(title: const Text('Plans')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => context.push('/plans/edit'),
          icon: const Icon(Icons.add),
          label: const Text('New plan'),
        ),
        body: BlocBuilder<WorkoutPlansBloc, WorkoutPlansState>(
          builder: (context, state) => switch (state) {
            WorkoutPlansInitial() ||
            WorkoutPlansLoading() =>
              const Center(child: CircularProgressIndicator()),
            WorkoutPlansFailure(:final failure) =>
              Center(child: Text(failure.message)),
            WorkoutPlansLoaded(:final plans, :final filter) =>
              _PlanList(
                // These two live on Today, not in this list.
                plans: [
                  for (final p in plans)
                    if (p.id != QuickWorkoutService.planId &&
                        p.id != ProfileService.planId)
                      p,
                ],
                filter: filter,
                favourites: favourites,
              ),
          },
        ),
      ),
    );
  }
}

class _PlanList extends StatefulWidget {
  const _PlanList({
    required this.plans,
    required this.filter,
    required this.favourites,
  });

  final List<Plan> plans;
  final PlanFilter filter;
  final bool favourites;

  @override
  State<_PlanList> createState() => _PlanListState();
}

class _PlanListState extends State<_PlanList> {
  late bool _favourites = widget.favourites;

  @override
  void didUpdateWidget(_PlanList old) {
    super.didUpdateWidget(old);
    if (widget.favourites && !old.favourites) _favourites = true;
  }

  static const _labels = {
    PlanFilter.all: 'All plans',
    PlanFilter.custom: 'My plans',
  };

  /// Heading and the plan goals under it. The empty set takes the rest.
  static const _sections = [
    (
      'For your kind of day',
      {'desk', 'desk_break', 'driver', 'standing', 'labour'},
    ),
    (
      'For a health condition',
      {
        'fatty_liver',
        'diabetes',
        'blood_pressure',
        'cholesterol',
        'pcos',
        'knee',
        'back',
      },
    ),
    ('After having a baby', {'postnatal'}),
    ('Pelvic floor', {'pelvic_floor'}),
    ('Weight loss', {'weight_loss'}),
    ('Women', {'women'}),
    ('Men', {'men'}),
    ('Over 60', {'seniors'}),
    ('Stretching and posture', {'flexibility', 'posture'}),
    ('Gym', {'gym'}),
    ('Bands and kettlebells', {'equipment'}),
    ('Strength and fitness', <String>{}),
  ];

  List<Widget> _section(BuildContext context, String title, List<Plan> plans) =>
      plans.isEmpty
          ? const []
          : [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              for (final plan in plans) _PlanCard(plan: plan),
            ];

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<WorkoutPlansBloc>();
    final plans = widget.plans, filter = widget.filter;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final MapEntry(:key, :value) in _labels.entries)
              ChoiceChip(
                showCheckmark: false,
                label: Text(value),
                selected: !_favourites && filter == key,
                onSelected: (_) {
                  setState(() => _favourites = false);
                  bloc.add(WorkoutPlansEvent.filterChanged(key));
                },
              ),
            ChoiceChip(
              showCheckmark: false,
              label: const Text('Favourites'),
              selected: _favourites,
              onSelected: (_) => setState(() => _favourites = true),
            ),
          ],
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => context.push('/plans/exercises'),
          icon: const Icon(Icons.menu_book_outlined),
          label: const Text('See every exercise'),
        ),
        if (_favourites)
          const FavouriteList()
        else if (plans.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Text('No plans here yet.', textAlign: TextAlign.center),
          )
        else if (filter == PlanFilter.custom)
          for (final plan in plans) _PlanCard(plan: plan)
        else
          for (final (title, goals) in _sections)
            ..._section(context, title, [
              for (final p in plans)
                if (goals.isEmpty
                    ? !_sections.any((s) => s.$2.contains(p.goal))
                    : goals.contains(p.goal))
                  p,
            ]),
      ],
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan});

  final Plan plan;

  Future<void> _delete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${plan.name}"?'),
        content: const Text('Your workout history is kept.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep plan'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete plan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final result = await getIt<PlanRepository>().deleteCustomPlan(plan.id);
    if (!result.isOk && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not delete the plan.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        title: Text(
          plan.name,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        subtitle: Text('${plan.daysPerWeek} days a week, ${plan.level}'),
        leading: Icon(
          plan.isPremium ? Icons.lock_outline : Icons.fitness_center,
        ),
        onTap: () => context.push('/plans/view?planId=${plan.id}'),
        trailing: plan.isCustom
            ? PopupMenuButton<String>(
                onSelected: (action) => action == 'edit'
                    ? context.push('/plans/edit?planId=${plan.id}')
                    : _delete(context),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              )
            : FavouriteButton.plan(plan.id, name: plan.name),
      ),
    );
  }
}
