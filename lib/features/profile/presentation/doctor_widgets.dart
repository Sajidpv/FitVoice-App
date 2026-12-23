import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/catalog/catalog_texts.dart';
import '../../../core/di/injection.dart';
import '../../../core/theme/app_theme.dart';
import '../domain/user_profile.dart';
import '../profile_service.dart';

/// The ready-made plan for the first weeks after a birth.
const postnatalPlanId = 'plan-postnatal-0001';

/// Where the profile opens at its health questions.
const healthAnswersRoute = '/settings/profile?section=health';

/// Questions worth taking to the doctor or midwife during a pregnancy.
const pregnancyQuestions = [
  'Can I exercise?',
  'How hard?',
  'Anything to avoid?',
  'When should I stop?',
];

/// When to stop at once, for each ticked condition that needs a doctor.
class StopSigns extends StatelessWidget {
  const StopSigns({super.key, required this.conditions});

  final Iterable<HealthCondition> conditions;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final shown = [
      for (final c in HealthCondition.values)
        if (conditions.contains(c) && c.stopSigns.isNotEmpty) c,
    ];
    if (shown.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Stop and get help at once', style: text.titleLarge),
            const SizedBox(height: 4),
            const Text('Stop exercising and call your doctor, midwife or '
                'emergency number if you have any of these:'),
            for (final c in shown) ...[
              if (shown.length > 1) ...[
                const SizedBox(height: 10),
                Text(c.label, style: text.titleMedium),
              ],
              const SizedBox(height: 4),
              for (final sign in c.stopSigns)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.error_outline,
                          size: 20, color: Plate.red),
                      const SizedBox(width: 8),
                      Expanded(child: Text(sign)),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Shown instead of a plan or quick workout while a condition waits for a
/// doctor's yes: why, what to ask, and the two ways forward.
class DoctorFirst extends StatelessWidget {
  const DoctorFirst({super.key, required this.profile, this.onLeave});

  final UserProfile profile;

  /// Called before navigating away, for a sheet to close itself.
  final VoidCallback? onLeave;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final waiting = profile.waitingForDoctor;
    final postnatal = planInfo[postnatalPlanId];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('See your doctor first', style: text.headlineSmall),
        const SizedBox(height: 8),
        for (final c in waiting)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(c.toldUs, style: text.titleMedium),
          ),
        const SizedBox(height: 4),
        Text(
          waiting.any((c) => c != HealthCondition.heart)
              ? 'Your doctor or midwife should say first whether you can '
                  'exercise. Once they have, FitVoice makes a gentle plan '
                  'that suits.'
              : 'Your doctor should say first whether you can exercise. Once '
                  'they have, FitVoice makes a gentle plan that suits.',
        ),
        if (waiting.contains(HealthCondition.pregnancy)) ...[
          const SizedBox(height: 12),
          Text('Questions to take with you', style: text.titleMedium),
          for (final q in pregnancyQuestions)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  const Icon(Icons.help_outline, size: 20),
                  const SizedBox(width: 8),
                  Expanded(child: Text(q)),
                ],
              ),
            ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => confirmDoctorYes(context, profile, onLeave: onLeave),
          child: const Text('My doctor said yes'),
        ),
        TextButton(
          onPressed: () {
            onLeave?.call();
            context.push(healthAnswersRoute);
          },
          child: const Text('Change my health answers'),
        ),
        if (waiting.contains(HealthCondition.postpartum) &&
            postnatal != null) ...[
          const SizedBox(height: 8),
          Text('In the first weeks after a birth', style: text.titleMedium),
          const SizedBox(height: 4),
          if (postnatal.care case final care?) Text(care),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () {
                onLeave?.call();
                context.push('/plans/view?planId=$postnatalPlanId');
              },
              child: const Text('See After Birth: First Weeks'),
            ),
          ),
        ],
      ],
    );
  }
}

/// Asks the person to confirm their doctor's yes, with the stop signs, then
/// saves it, builds the plan and shows it.
Future<void> confirmDoctorYes(
  BuildContext context,
  UserProfile profile, {
  VoidCallback? onLeave,
}) async {
  final waiting = profile.waitingForDoctor;
  final yes = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Your doctor said you can exercise?',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            const Text(
              'FitVoice then makes a gentle plan: easy exercises, two sets, '
              'longer rests. Go at a pace where you can talk but not sing, '
              'and follow anything your doctor told you over this app.',
            ),
            const SizedBox(height: 16),
            StopSigns(conditions: waiting),
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                (waiting.firstWhere(
                  (c) => c != HealthCondition.heart,
                  orElse: () => waiting.first,
                )).clearanceLabel,
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Not yet'),
            ),
          ],
        ),
      ),
    ),
  );
  if (yes != true || !context.mounted) return;
  final router = GoRouter.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final made = await getIt<ProfileService>().save(
    profile.copyWith(cleared: {...profile.cleared, ...waiting}),
  );
  onLeave?.call();
  if (made) {
    await router.push('/plans/view?planId=${ProfileService.planId}');
  } else {
    messenger.showSnackBar(
      const SnackBar(content: Text(ProfileService.tooFewMessage)),
    );
  }
}

/// For a quick workout asked for while a doctor should agree first.
Future<void> showDoctorFirst(BuildContext context, UserProfile profile) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: DoctorFirst(
            profile: profile,
            onLeave: () => Navigator.of(sheet).pop(),
          ),
        ),
      ),
    );
