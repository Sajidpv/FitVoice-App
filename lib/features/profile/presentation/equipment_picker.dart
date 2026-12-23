import 'package:material_ui/material_ui.dart';

import '../../../core/catalog/equipment.dart';
import '../../../core/di/injection.dart';
import '../../../core/settings/workout_preferences.dart';
import '../../../core/settings/workout_preferences_store.dart';
import '../profile_service.dart';

/// "For the gym", "With dumbbells and a kettlebell".
String equipmentSummary(Set<String> owned) {
  if (owned.isEmpty) return 'No equipment needed';
  if (owned.containsAll(gymEquipment)) return 'Fitted to a gym';
  final names = [
    for (final id in equipmentNames.keys)
      if (owned.contains(id)) equipmentName(id),
  ];
  if (names.length > 3) return 'Fitted to your ${names.length} kinds of equipment';
  return 'Fitted to your ${names.join(' and ')}';
}

/// Lets somebody change their equipment without leaving a plan.
Future<void> showEquipmentSheet(BuildContext context) async {
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'What can you train with?',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 12),
            const EquipmentPicker(),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    ),
  );
  await getIt<ProfileService>().rebuildPlan();
}

enum _Place { none, home, gym }

/// Nothing, some things at home, or a whole gym.
class EquipmentPicker extends StatefulWidget {
  const EquipmentPicker({super.key, this.onChanged});

  final VoidCallback? onChanged;

  @override
  State<EquipmentPicker> createState() => _EquipmentPickerState();
}

class _EquipmentPickerState extends State<EquipmentPicker> {
  final _store = getIt<WorkoutPreferencesStore>();
  late final Stream<WorkoutPreferences> _preferences = _store.watch();

  /// Chosen here, so that "Some" can be open with nothing ticked yet.
  _Place? _place;

  Future<void> _set(Set<String> equipment) async {
    await _store.update((p) => p.copyWith(equipment: equipment));
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<WorkoutPreferences>(
        stream: _preferences,
        builder: (context, snapshot) {
          final owned = snapshot.data?.equipment ?? const <String>{};
          final all = owned.containsAll(gymEquipment);
          final place = _place ??
              (owned.isEmpty
                  ? _Place.none
                  : all
                      ? _Place.gym
                      : _Place.home);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<_Place>(
                segments: const [
                  ButtonSegment(value: _Place.none, label: Text('Nothing')),
                  ButtonSegment(value: _Place.home, label: Text('Some things')),
                  ButtonSegment(value: _Place.gym, label: Text('A gym')),
                ],
                showSelectedIcon: false,
                selected: {place},
                onSelectionChanged: (v) {
                  setState(() => _place = v.first);
                  switch (v.first) {
                    case _Place.none:
                      _set(const {});
                    case _Place.gym:
                      _set(gymEquipment);
                    case _Place.home:
                      if (all) _set(const {'dumbbell'});
                  }
                },
              ),
              if (place != _Place.none) ...[
                const SizedBox(height: 12),
                if (place == _Place.gym)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text('Take away what yours does not have.'),
                  ),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final MapEntry(:key, :value) in equipmentNames.entries)
                      FilterChip(
                        label: Text(value),
                        selected: owned.contains(key),
                        onSelected: (on) => _set(
                          on ? {...owned, key} : ({...owned}..remove(key)),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              const Text(
                'Workouts and ready-made plans change to fit. Kegels, '
                'stretches and the first weeks after a birth stay as they are.',
              ),
            ],
          );
        },
      );
}
