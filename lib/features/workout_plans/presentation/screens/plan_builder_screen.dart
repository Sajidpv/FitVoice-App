import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/di/injection.dart';
import '../../domain/entities/plan.dart';
import '../../domain/entities/plan_item.dart';
import '../builder/plan_builder_cubit.dart';

/// Custom plan builder (flows §3): CRUD, drag-reorder, supersets, and custom
/// work/rest. Premium-gated by the /plan-builder route redirect.
class PlanBuilderScreen extends StatelessWidget {
  const PlanBuilderScreen({super.key, this.planId});

  /// Null = create a new plan; non-null = edit an existing custom plan.
  final String? planId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => getIt<PlanBuilderCubit>()..load(planId),
      child: const _BuilderView(),
    );
  }
}

class _BuilderView extends StatelessWidget {
  const _BuilderView();

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<PlanBuilderCubit, PlanBuilderState>(
      listenWhen: (_, s) =>
          s is PlanBuilderEditing && (s.justSaved || s.errors.isNotEmpty),
      listener: (context, state) {
        if (state is! PlanBuilderEditing) return;
        if (state.justSaved) {
          Navigator.of(context).pop(true);
        } else if (state.errors.isNotEmpty) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(state.errors.first)));
        }
      },
      builder: (context, state) => switch (state) {
        PlanBuilderLoading() => const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          ),
        PlanBuilderFailure(:final message) => Scaffold(
            appBar: AppBar(),
            body: Center(child: Text(message)),
          ),
        PlanBuilderEditing() => _Editor(state: state),
      },
    );
  }
}

class _Editor extends StatelessWidget {
  const _Editor({required this.state});

  final PlanBuilderEditing state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<PlanBuilderCubit>();
    final draft = state.draft;

    return Scaffold(
      appBar: AppBar(
        title: Text(draft.name.isEmpty ? 'New plan' : draft.name),
        actions: [
          if (state.saving)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            TextButton(onPressed: cubit.save, child: const Text('Save')),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: _MetaForm(draft: draft),
          ),
          const Divider(height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Text('Exercises', style: Theme.of(context).textTheme.titleMedium),
                const Spacer(),
                Text('${draft.items.length}',
                    style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: draft.items.isEmpty
                ? const _EmptyExercises()
                : ReorderableListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: draft.items.length,
                    onReorderItem: cubit.reorder,
                    itemBuilder: (context, i) {
                      final item = draft.items[i];
                      return _ItemTile(
                        key: ValueKey(item.id),
                        index: i,
                        item: item,
                        name: state.exerciseNames[item.exerciseId] ?? 'Exercise',
                        onEdit: () => _editItem(context, cubit, i, item),
                        onDelete: () => cubit.removeItem(i),
                      );
                    },
                  ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: OutlinedButton.icon(
            onPressed: () => _addExercise(context, cubit, state.exerciseNames),
            icon: const Icon(Icons.add),
            label: const Text('Add exercise'),
          ),
        ),
      ),
    );
  }

  Future<void> _addExercise(
    BuildContext context,
    PlanBuilderCubit cubit,
    Map<String, String> names,
  ) async {
    final entries = names.entries.toList()
      ..sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));
    final id = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _ExercisePicker(entries: entries),
    );
    if (id != null) cubit.addExercise(id);
  }

  Future<void> _editItem(
    BuildContext context,
    PlanBuilderCubit cubit,
    int index,
    PlanItem item,
  ) async {
    final updated = await showModalBottomSheet<PlanItem>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _ItemEditorSheet(item: item),
    );
    if (updated != null) cubit.updateItem(index, updated);
  }
}

class _MetaForm extends StatelessWidget {
  const _MetaForm({required this.draft});

  final Plan draft;

  static const _levels = ['beginner', 'intermediate', 'advanced'];
  static const _goals = ['general', 'strength', 'hypertrophy', 'endurance'];

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<PlanBuilderCubit>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _NameField(initial: draft.name, onChanged: cubit.setName),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: draft.level,
                decoration: const InputDecoration(labelText: 'Level'),
                items: [
                  for (final l in _levels)
                    DropdownMenuItem(value: l, child: Text(_capitalize(l))),
                ],
                onChanged: (v) => v == null ? null : cubit.setLevel(v),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: draft.goal,
                decoration: const InputDecoration(labelText: 'Goal'),
                items: [
                  for (final g in _goals)
                    DropdownMenuItem(value: g, child: Text(_capitalize(g))),
                ],
                onChanged: (v) => v == null ? null : cubit.setGoal(v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const Text('Days per week'),
            const Spacer(),
            _Stepper(
              value: draft.daysPerWeek,
              min: 1,
              max: 7,
              onChanged: cubit.setDaysPerWeek,
            ),
          ],
        ),
      ],
    );
  }
}

class _NameField extends StatefulWidget {
  const _NameField({required this.initial, required this.onChanged});

  final String initial;
  final ValueChanged<String> onChanged;

  @override
  State<_NameField> createState() => _NameFieldState();
}

class _NameFieldState extends State<_NameField> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      textCapitalization: TextCapitalization.words,
      decoration: const InputDecoration(
        labelText: 'Plan name',
        hintText: 'e.g. Upper / Lower Split',
      ),
      onChanged: widget.onChanged,
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({
    super.key,
    required this.index,
    required this.item,
    required this.name,
    required this.onEdit,
    required this.onDelete,
  });

  final int index;
  final PlanItem item;
  final String name;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: onEdit,
        leading: ReorderableDragStartListener(
          index: index,
          child: const Icon(Icons.drag_handle),
        ),
        title: Row(
          children: [
            Flexible(child: Text(name, overflow: TextOverflow.ellipsis)),
            if (item.isPartOfSuperset) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: scheme.tertiaryContainer,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text('SS ${item.supersetGroup}',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onTertiaryContainer)),
              ),
            ],
          ],
        ),
        subtitle: Text(_summary(item)),
        trailing: IconButton(
          icon: const Icon(Icons.delete_outline),
          onPressed: onDelete,
        ),
      ),
    );
  }
}

class _EmptyExercises extends StatelessWidget {
  const _EmptyExercises();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'No exercises yet.\nTap “Add exercise” to start building.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

class _ExercisePicker extends StatelessWidget {
  const _ExercisePicker({required this.entries});

  final List<MapEntry<String, String>> entries;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return const SizedBox(
        height: 160,
        child: Center(child: Text('No exercises available.')),
      );
    }
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.7,
      ),
      child: ListView.builder(
        shrinkWrap: true,
        itemCount: entries.length,
        itemBuilder: (context, i) => ListTile(
          title: Text(entries[i].value),
          onTap: () => Navigator.of(context).pop(entries[i].key),
        ),
      ),
    );
  }
}

class _ItemEditorSheet extends StatefulWidget {
  const _ItemEditorSheet({required this.item});

  final PlanItem item;

  @override
  State<_ItemEditorSheet> createState() => _ItemEditorSheetState();
}

class _ItemEditorSheetState extends State<_ItemEditorSheet> {
  late SetSchemeType _scheme = widget.item.scheme;
  late int _sets = widget.item.sets ?? 3;
  late int _reps = widget.item.reps ?? 10;
  late int _work = widget.item.workSeconds ?? 40;
  late int _rest = widget.item.restSeconds ?? 60;
  late int? _superset = widget.item.supersetGroup;

  @override
  Widget build(BuildContext context) {
    final usesSets = _scheme != SetSchemeType.amrap;
    final usesReps = _scheme == SetSchemeType.reps;
    final usesWork = _scheme != SetSchemeType.reps;

    return Padding(
      padding: EdgeInsets.fromLTRB(
          16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Set scheme', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<SetSchemeType>(
            segments: const [
              ButtonSegment(value: SetSchemeType.reps, label: Text('Reps')),
              ButtonSegment(value: SetSchemeType.time, label: Text('Time')),
              ButtonSegment(value: SetSchemeType.amrap, label: Text('AMRAP')),
            ],
            selected: {_scheme},
            onSelectionChanged: (s) => setState(() => _scheme = s.first),
          ),
          const SizedBox(height: 16),
          if (usesSets)
            _LabeledStepper(
                label: 'Sets',
                value: _sets,
                min: 1,
                onChanged: (v) => setState(() => _sets = v)),
          if (usesReps)
            _LabeledStepper(
                label: 'Reps',
                value: _reps,
                min: 1,
                onChanged: (v) => setState(() => _reps = v)),
          if (usesWork)
            _LabeledStepper(
                label: 'Work (sec)',
                value: _work,
                min: 1,
                step: 5,
                onChanged: (v) => setState(() => _work = v)),
          _LabeledStepper(
              label: 'Rest (sec)',
              value: _rest,
              min: 0,
              step: 5,
              onChanged: (v) => setState(() => _rest = v)),
          const SizedBox(height: 8),
          Row(
            children: [
              const Text('Superset group'),
              const Spacer(),
              DropdownButton<int?>(
                value: _superset,
                hint: const Text('None'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('None')),
                  for (var g = 1; g <= 4; g++)
                    DropdownMenuItem(value: g, child: Text('$g')),
                ],
                onChanged: (v) => setState(() => _superset = v),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(_build()),
              child: const Text('Done'),
            ),
          ),
        ],
      ),
    );
  }

  PlanItem _build() => widget.item.copyWith(
        scheme: _scheme,
        sets: _scheme == SetSchemeType.amrap ? null : _sets,
        reps: _scheme == SetSchemeType.reps ? _reps : null,
        workSeconds: _scheme == SetSchemeType.reps ? null : _work,
        restSeconds: _rest,
        supersetGroup: _superset,
      );
}

class _LabeledStepper extends StatelessWidget {
  const _LabeledStepper({
    required this.label,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.step = 1,
  });

  static const max = 999;

  final String label;
  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int step;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          _Stepper(
              value: value,
              min: min,
              max: max,
              step: step,
              onChanged: onChanged),
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 999,
    this.step = 1,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;
  final int step;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: const Icon(Icons.remove_circle_outline),
          onPressed:
              value > min ? () => onChanged((value - step).clamp(min, max)) : null,
        ),
        SizedBox(
          width: 36,
          child: Text('$value', textAlign: TextAlign.center),
        ),
        IconButton(
          icon: const Icon(Icons.add_circle_outline),
          onPressed:
              value < max ? () => onChanged((value + step).clamp(min, max)) : null,
        ),
      ],
    );
  }
}

String _summary(PlanItem it) => switch (it.scheme) {
      SetSchemeType.reps =>
        '${it.sets ?? 0}×${it.reps ?? 0} · rest ${it.restSeconds ?? 0}s',
      SetSchemeType.time =>
        '${it.sets ?? 0}×${it.workSeconds ?? 0}s · rest ${it.restSeconds ?? 0}s',
      SetSchemeType.amrap =>
        'AMRAP ${it.workSeconds ?? 0}s · rest ${it.restSeconds ?? 0}s',
    };

String _capitalize(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
