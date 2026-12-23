import 'package:material_ui/material_ui.dart';

import '../../core/catalog/equipment.dart';
import '../../core/catalog/exercise_trait.dart';
import '../../core/catalog/exercise_traits.dart';
import '../../core/database/app_database.dart';
import '../../core/di/injection.dart';
import '../favourites/favourite_widgets.dart';
import 'exercise_sheet.dart';
import 'motion_view.dart';

/// Every exercise, by kind, with search.
class ExerciseLibraryScreen extends StatefulWidget {
  const ExerciseLibraryScreen({super.key});

  @override
  State<ExerciseLibraryScreen> createState() => _ExerciseLibraryScreenState();
}

class _ExerciseLibraryScreenState extends State<ExerciseLibraryScreen> {
  final Stream<List<Exercise>> _all =
      getIt<AppDatabase>().exercisesDao.watchAll();
  String _query = '';
  MoveKind? _kind;

  static const _kinds = {
    MoveKind.legs: 'Legs',
    MoveKind.hinge: 'Hips and glutes',
    MoveKind.push: 'Chest, shoulders and arms',
    MoveKind.pull: 'Back',
    MoveKind.core: 'Stomach and core',
    MoveKind.pelvic: 'Pelvic floor',
    MoveKind.cardio: 'Heart and stamina',
    MoveKind.balance: 'Balance',
    MoveKind.warmUp: 'Warm-up',
    MoveKind.coolDown: 'Stretches',
  };

  bool _matches(Exercise e) {
    final q = _query.trim().toLowerCase();
    if (_kind != null && exerciseTraits[e.id]?.kind != _kind) return false;
    return q.isEmpty ||
        e.name.toLowerCase().contains(q) ||
        muscleNames(e.muscleGroupsJson).contains(q) ||
        equipmentName(e.equipment).contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Exercises')),
      body: StreamBuilder<List<Exercise>>(
        stream: _all,
        builder: (context, snapshot) {
          final found = [
            for (final e in snapshot.data ?? const <Exercise>[])
              if (_matches(e)) e,
          ];
          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                sliver: SliverList.list(
                  children: [
                    TextField(
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Kegel, back, dumbbell',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 48,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final MapEntry(:key, :value) in _kinds.entries)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                showCheckmark: false,
                                label: Text(value),
                                selected: _kind == key,
                                onSelected: (on) =>
                                    setState(() => _kind = on ? key : null),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (snapshot.hasData && found.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 32),
                        child: Text('Nothing matches. Try another word.'),
                      ),
                  ],
                ),
              ),
              for (final MapEntry(:key, :value) in _kinds.entries)
                if (found.any((e) => exerciseTraits[e.id]?.kind == key)) ...[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 4),
                    sliver: SliverToBoxAdapter(
                      child: Text(value, style: text.headlineSmall),
                    ),
                  ),
                  SliverList.list(
                    children: [
                      for (final e in found)
                        if (exerciseTraits[e.id]?.kind == key)
                          ListTile(
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 20),
                            leading: SizedBox.square(
                              dimension: 56,
                              child: ExerciseMotionView(
                                exerciseId: e.id,
                                color: Theme.of(context).colorScheme.onSurface,
                                playing: false,
                              ),
                            ),
                            title: Text(e.name, style: text.titleMedium),
                            subtitle: Text(muscleNames(e.muscleGroupsJson)),
                            trailing: FavouriteButton.exercise(
                              e.id,
                              name: e.name,
                            ),
                            onTap: () =>
                                showExerciseSheet(context, e.id, e.name),
                          ),
                    ],
                  ),
                ],
              const SliverPadding(padding: EdgeInsets.only(bottom: 32)),
            ],
          );
        },
      ),
    );
  }
}
