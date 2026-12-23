import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/injection.dart';
import '../../../core/platform.dart';
import '../../profile/presentation/doctor_widgets.dart';
import '../../profile/presentation/equipment_picker.dart';
import '../../profile/presentation/profile_form.dart';
import '../../profile/presentation/profile_screen.dart';
import '../../profile/profile_service.dart';
import 'onboarding_cubit.dart';

/// First launch (flows §1): a few questions, then a plan built from them.
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => getIt<OnboardingCubit>(),
      child: BlocBuilder<OnboardingCubit, OnboardingState>(
        builder: (context, state) =>
            state.completed ? _Result(state: state) : _Quiz(state: state),
      ),
    );
  }
}

class _Quiz extends StatelessWidget {
  const _Quiz({required this.state});

  final OnboardingState state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<OnboardingCubit>();
    final p = state.profile;

    return Scaffold(
      appBar: AppBar(
        leading: state.step.index > 0
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: cubit.back,
              )
            : null,
        title: LinearProgressIndicator(
          value: (state.step.index + 1) / OnboardingStep.values.length,
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await cubit.skip();
              if (context.mounted) context.go('/');
            },
            child: const Text('Later'),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: switch (state.step) {
            OnboardingStep.body => _StepScaffold(
                title: 'About you',
                children: [
                  BodyFields(
                    profile: p,
                    year: cubit.year,
                    onValid: cubit.setBodyValid,
                    onChanged: cubit.setBody,
                  ),
                ],
              ),
            OnboardingStep.health => _StepScaffold(
                title: 'Do any of these apply to you?',
                children: [
                  ConditionPicker(profile: p, onChanged: cubit.setProfile),
                  if (p.conditions.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    HealthNote(askDoctorFirst: p.askDoctorFirst),
                  ],
                ],
              ),
            OnboardingStep.level => _StepScaffold(
                title: "What's your experience?",
                children: [
                  for (final MapEntry(:key, :value) in levelLabels.entries)
                    _ChoiceCard(
                      label: value,
                      selected: state.levelChosen && p.level == key,
                      onTap: () => cubit.setLevel(key),
                    ),
                  const SizedBox(height: 24),
                  Text(
                    'What is your day like?',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  WorkdayPicker(
                    selected: p.workday,
                    onChanged: (w) => cubit.setProfile(p.copyWith(workday: w)),
                  ),
                ],
              ),
            OnboardingStep.goal => _StepScaffold(
                title: 'What are your goals?',
                children: [
                  const Text('Choose as many as you like.'),
                  const SizedBox(height: 16),
                  for (final MapEntry(:key, :value) in goalLabels.entries)
                    _ChoiceCard(
                      label: value,
                      selected: state.goalChosen && p.goals.contains(key),
                      onTap: () => cubit.toggleGoal(key),
                    ),
                ],
              ),
            OnboardingStep.time => _StepScaffold(
                title: 'How much time do you have?',
                children: [
                  TimePickers(profile: p, onChanged: cubit.setProfile),
                  const SizedBox(height: 28),
                  Text(
                    'What can you train with?',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  const EquipmentPicker(),
                ],
              ),
          },
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(16),
        child: FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
          ),
          onPressed: state.finishing || !state.canAdvance
              ? null
              : (state.isLast ? cubit.finish : cubit.next),
          child: state.finishing
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(state.isLast ? 'Make my plan' : 'Next'),
        ),
      ),
    );
  }
}

class _StepScaffold extends StatelessWidget {
  const _StepScaffold({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 24),
        ...children,
      ],
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: selected ? scheme.primaryContainer : null,
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(label,
                    style: Theme.of(context).textTheme.titleMedium),
              ),
              if (selected) Icon(Icons.check_circle, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _Result extends StatelessWidget {
  const _Result({required this.state});

  final OnboardingState state;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final buttons = FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(56),
    );
    final p = state.profile;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: state.hasPlan
              ? [
                  const SizedBox(height: 24),
                  Text('Your plan is ready', style: text.displaySmall),
                  const SizedBox(height: 8),
                  Text(
                    '${p.minutes} minutes, ${p.daysPerWeek} days a week',
                    style: text.titleLarge,
                  ),
                  const SizedBox(height: 20),
                  PlanReasons(reasons: state.reasons),
                  if (p.conditions.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const HealthNote(),
                  ],
                  // Before the first workout.
                  if (p.conditions.any((c) => c.needsDoctor)) ...[
                    const SizedBox(height: 16),
                    StopSigns(conditions: p.conditions),
                  ],
                  const SizedBox(height: 32),
                  OutlinedButton.icon(
                    onPressed: () => context.push('/learn-voice'),
                    icon: const Icon(Icons.mic),
                    label: const Text('Teach it my voice, 2 minutes'),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    hasPhoneSensors
                        ? 'Say each command three times, so it understands you '
                            'and not the people around you.'
                        : 'Say each command three times, so it understands how '
                            'you say it.',
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    style: buttons,
                    onPressed: () => context.go(
                      '/workout?planId=${ProfileService.planId}',
                    ),
                    child: const Text('Start my first workout'),
                  ),
                  TextButton(
                    onPressed: () => context.go('/'),
                    child: const Text("I'll start later"),
                  ),
                ]
              : [
                  const SizedBox(height: 24),
                  if (p.askDoctorFirst)
                    DoctorFirst(profile: p)
                  else ...[
                    Text('No plan fits yet', style: text.headlineSmall),
                    const SizedBox(height: 8),
                    const Text(ProfileService.tooFewMessage),
                  ],
                  const SizedBox(height: 32),
                  FilledButton(
                    style: buttons,
                    onPressed: () => context.go('/'),
                    child: const Text('Look around'),
                  ),
                ],
        ),
      ),
    );
  }
}
