import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/injection.dart';
import '../domain/user_profile.dart';
import '../profile_service.dart';
import 'equipment_picker.dart';
import 'profile_form.dart';

const levelLabels = {
  FitnessLevel.beginner: 'Beginner',
  FitnessLevel.intermediate: 'Intermediate',
  FitnessLevel.advanced: 'Advanced',
};

const goalLabels = {
  FitnessGoal.generalFitness: 'General fitness',
  FitnessGoal.weightLoss: 'Lose weight',
  FitnessGoal.strength: 'Build strength',
  FitnessGoal.muscle: 'Build muscle',
  FitnessGoal.endurance: 'Improve endurance',
  FitnessGoal.flexibility: 'Be more flexible',
  FitnessGoal.balance: 'Better balance',
  FitnessGoal.pelvicFloor: 'Pelvic floor (Kegels)',
};

/// Change any answer at any time; saving rebuilds the plan.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.showHealth = false});

  /// Opens scrolled to the health questions.
  final bool showHealth;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _service = getIt<ProfileService>();
  UserProfile? _profile;
  bool _bodyValid = true;
  bool _saving = false;
  final _health = GlobalKey();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final saved = await _service.load();
    if (!mounted) return;
    setState(() {
      _profile = saved ?? const UserProfile();
      _bodyValid = saved?.bmi != null && saved?.birthYear != null;
    });
    if (widget.showHealth) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _health.currentContext;
        if (target != null && target.mounted) {
          Scrollable.ensureVisible(target);
        }
      });
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    // Equipment may have changed too, so always build again.
    final profile = _profile!;
    await _service.save(profile);
    final made = await _service.rebuildPlan();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            made
                ? 'Your plan has been updated.'
                : profile.askDoctorFirst
                    ? 'Saved. See your doctor before starting a plan.'
                    : ProfileService.tooFewMessage,
          ),
        ),
      );
    context.pop();
  }

  void _set(UserProfile value) => setState(() => _profile = value);

  @override
  Widget build(BuildContext context) {
    final p = _profile;
    final text = Theme.of(context).textTheme;
    if (p == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    Widget heading(String title) => Padding(
          padding: const EdgeInsets.only(top: 32, bottom: 12),
          child: Text(title, style: text.headlineSmall),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('My profile')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BodyFields(
              profile: p,
              year: _service.year,
              onValid: (ok) => setState(() => _bodyValid = ok),
              onChanged: (b) => _set(
                _profile!.copyWith(
                  sex: b.sex,
                  birthYear: b.birthYear,
                  heightCm: b.heightCm,
                  weightKg: b.weightKg,
                ),
              ),
            ),
            heading('What is your day like?'),
            WorkdayPicker(
              selected: p.workday,
              onChanged: (w) => _set(p.copyWith(workday: w)),
            ),
            heading('Goals'),
            const Text('Choose as many as you like.'),
            const SizedBox(height: 8),
            GoalPicker(
              selected: p.goals,
              onChanged: (goals) => _set(p.copyWith(goals: goals)),
            ),
            heading('Level'),
            SegmentedButton<FitnessLevel>(
              segments: [
                for (final MapEntry(:key, :value) in levelLabels.entries)
                  ButtonSegment(value: key, label: Text(value)),
              ],
              showSelectedIcon: false,
              selected: {p.level},
              onSelectionChanged: (v) => _set(p.copyWith(level: v.first)),
            ),
            heading('Time'),
            TimePickers(profile: p, onChanged: _set),
            heading('Equipment'),
            const EquipmentPicker(),
            KeyedSubtree(key: _health, child: heading('Health')),
            ConditionPicker(profile: p, onChanged: _set),
            if (p.conditions.isNotEmpty) ...[
              const SizedBox(height: 16),
              HealthNote(askDoctorFirst: p.askDoctorFirst),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          onPressed: _bodyValid && !_saving ? _save : null,
          child: const Text('Save and update my plan'),
        ),
      ),
    );
  }
}

class GoalPicker extends StatelessWidget {
  const GoalPicker({super.key, required this.selected, required this.onChanged});

  final Set<FitnessGoal> selected;
  final ValueChanged<Set<FitnessGoal>> onChanged;

  /// Taps one goal on or off; the last one stays on.
  static Set<FitnessGoal> toggle(Set<FitnessGoal> goals, FitnessGoal goal) {
    final next = goals.contains(goal)
        ? ({...goals}..remove(goal))
        : {...goals, goal};
    return next.isEmpty ? goals : next;
  }

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final MapEntry(:key, :value) in goalLabels.entries)
            FilterChip(
              label: Text(value),
              selected: selected.contains(key),
              onSelected: (_) => onChanged(toggle(selected, key)),
            ),
        ],
      );
}

class TimePickers extends StatelessWidget {
  const TimePickers({super.key, required this.profile, required this.onChanged});

  final UserProfile profile;
  final ValueChanged<UserProfile> onChanged;

  @override
  Widget build(BuildContext context) {
    final days = profile.daysPerWeek;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('$days days a week', style: text.titleLarge),
            ),
            IconButton.filledTonal(
              tooltip: 'Fewer days',
              icon: const Icon(Icons.remove),
              onPressed: days > 2
                  ? () => onChanged(profile.copyWith(daysPerWeek: days - 1))
                  : null,
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'More days',
              icon: const Icon(Icons.add),
              onPressed: days < 6
                  ? () => onChanged(profile.copyWith(daysPerWeek: days + 1))
                  : null,
            ),
          ],
        ),
        const SizedBox(height: 16),
        const Text('Minutes each time'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final m in UserProfile.minutesChoices)
              ChoiceChip(
                showCheckmark: false,
                label: Text('$m'),
                selected: profile.minutes == m,
                onSelected: (_) => onChanged(profile.copyWith(minutes: m)),
              ),
          ],
        ),
      ],
    );
  }
}
