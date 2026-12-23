import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/catalog/catalog_texts.dart';
import '../../core/catalog/equipment.dart';
import '../../core/catalog/exercise_trait.dart';
import '../../core/catalog/exercise_traits.dart';
import '../../core/database/app_database.dart';
import '../../core/di/injection.dart';
import '../favourites/favourite_widgets.dart';
import 'motion_view.dart';
import 'muscle_glow.dart';

const _muscleNames = {
  'pelvic_floor': 'pelvic floor',
  'quads': 'front of thighs',
  'hamstrings': 'back of thighs',
  'glutes': 'glutes',
  'core': 'stomach and core',
};

/// "front of thighs, glutes".
String muscleNames(String json) => [
      for (final m in (jsonDecode(json) as List).cast<String>())
        _muscleNames[m] ?? m,
    ].join(', ');

/// Everything about one exercise.
Future<void> showExerciseSheet(BuildContext context, String id, String name) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .9,
        maxChildSize: .95,
        builder: (_, controller) =>
            _ExerciseSheet(id: id, name: name, controller: controller),
      ),
    );

class _ExerciseSheet extends StatefulWidget {
  const _ExerciseSheet({
    required this.id,
    required this.name,
    required this.controller,
  });

  final String id;
  final String name;
  final ScrollController controller;

  @override
  State<_ExerciseSheet> createState() => _ExerciseSheetState();
}

class _ExerciseSheetState extends State<_ExerciseSheet> {
  late final Future<Exercise?> _exercise =
      getIt<AppDatabase>().exercisesDao.getById(widget.id);

  /// Who should leave it out, from the same traits that plans go by.
  static List<String> _warnings(Set<ExerciseTrait> traits) => [
        if (traits.contains(ExerciseTrait.impact))
          'There is jumping in it. Choose something else with knee, hip, back '
              'or pelvic floor trouble, or late in pregnancy.',
        if (traits.contains(ExerciseTrait.intense))
          'It is hard on the heart. Not with heart trouble or untreated high '
              'blood pressure.',
        if (traits.contains(ExerciseTrait.hold))
          'It is a long still hold, which raises blood pressure. Keep '
              'breathing, and leave it out if yours is high.',
        if (traits.contains(ExerciseTrait.kneeLoad))
          'It loads bent knees. Go less deep if yours hurt.',
        if (traits.contains(ExerciseTrait.backLoad))
          'It loads the back. Leave it out while your back hurts.',
      ];

  /// By its kind, for the effort and the way back.
  static String _breathing(ExerciseTraits? t) => switch (t?.kind) {
        MoveKind.cardio || MoveKind.warmUp => 'Breathe steadily through your '
            'nose or mouth. You should still be able to say a few words.',
        MoveKind.coolDown => 'Long, slow breaths. Let go a little more each '
            'time you breathe out.',
        MoveKind.pelvic || MoveKind.balance => 'Keep breathing normally all '
            'the way through.',
        _ when t?.traits.contains(ExerciseTrait.hold) ?? false =>
          'Keep breathing. Do not hold your breath to stay still.',
        _ => 'Breathe out on the hard part and in on the way back.',
      };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final info = exerciseInfo[widget.id];
    final traits = exerciseTraits[widget.id];
    Widget part(String title, Widget body) => Padding(
          padding: const EdgeInsets.only(top: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: text.titleLarge),
              const SizedBox(height: 4),
              body,
            ],
          ),
        );
    Widget line(String s, {IconData icon = Icons.circle, double size = 7}) =>
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 8, right: 10),
                child: Icon(icon, size: size),
              ),
              Expanded(child: Text(s, style: text.bodyLarge)),
            ],
          ),
        );

    return FutureBuilder<Exercise?>(
      future: _exercise,
      builder: (context, snapshot) {
        final e = snapshot.data;
        final steps = [
          for (final s in (e?.instructions ?? '').split(RegExp(r'(?<=\.)\s+')))
            if (s.trim().isNotEmpty) s.trim(),
        ];
        final warnings = [
          ..._warnings(traits?.traits ?? const {}),
          if (info?.care case final care?)
            care.contains('. ') || care.length > 90
                ? care
                : 'Take care with $care.',
        ];
        return ListView(
          controller: widget.controller,
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
          children: [
            Row(
              children: [
                Expanded(child: Text(widget.name, style: text.displaySmall)),
                FavouriteButton.exercise(widget.id, name: widget.name),
              ],
            ),
            if (e != null) ...[
              const SizedBox(height: 4),
              Text(
                [
                  e.difficulty,
                  if (e.equipment == 'bodyweight')
                    'no equipment'
                  else
                    equipmentName(e.equipment),
                  muscleNames(e.muscleGroupsJson),
                ].join(', ').replaceFirstMapped(
                      RegExp('^.'),
                      (m) => m[0]!.toUpperCase(),
                    ),
                style: text.titleMedium,
              ),
            ],
            const SizedBox(height: 12),
            if (ExerciseMotionView.has(widget.id))
              SizedBox(
                height: 260,
                child: ExerciseMotionView(
                  exerciseId: widget.id,
                  name: widget.name,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            if (traits != null) _MuscleLegend(muscles: traits.muscles),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                // The sheet is gone by the time the workout opens.
                final page = Navigator.of(context).context;
                Navigator.of(context).pop();
                startExercises(page, [widget.id], widget.name);
              },
              child: const Text('Do this now, 3 sets'),
            ),
            if (info != null) part('Why do it', Text(info.why, style: text.bodyLarge)),
            if (steps.isNotEmpty)
              part(
                'How to do it',
                Column(
                  children: [
                    for (final (i, s) in steps.indexed)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 26,
                              child: Text('${i + 1}', style: text.titleMedium),
                            ),
                            Expanded(child: Text(s, style: text.bodyLarge)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            part('Breathing', Text(_breathing(traits), style: text.bodyLarge)),
            if (info != null) ...[
              part(
                'Common mistakes',
                Column(children: [for (final m in info.mistakes) line('$m.')]),
              ),
              part(
                'Make it easier or harder',
                Column(
                  children: [
                    line('Easier: ${info.easier}.'),
                    line('Harder: ${info.harder}.'),
                  ],
                ),
              ),
            ],
            if (warnings.isNotEmpty)
              part(
                'Who should take care',
                Column(children: [for (final w in warnings) line(w)]),
              ),
            const SizedBox(height: 20),
            const Text(
              'Stop if you feel sharp pain, chest pain, or faint. This is '
              'general guidance, not medical advice.',
            ),
          ],
        );
      },
    );
  }
}

/// What the colours on the figure mean, in words as well.
class _MuscleLegend extends StatelessWidget {
  const _MuscleLegend({required this.muscles});
  final List<String> muscles;

  @override
  Widget build(BuildContext context) {
    // The pelvic floor has its own glow, and it is not a muscle on the map.
    if (muscles.isEmpty) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    Widget row(Color color, String label, Iterable<String> names) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '$label: ${names.map((m) => _muscleNames[m] ?? m).join(', ')}',
                  style: text.titleMedium,
                ),
              ),
            ],
          ),
        );
    return Column(
      children: [
        row(MuscleGlow.most, 'Works hardest', muscles.take(1)),
        if (muscles.length > 1)
          row(MuscleGlow.some, 'Helps', muscles.skip(1)),
      ],
    );
  }
}
