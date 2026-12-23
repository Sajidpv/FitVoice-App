import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/settings/workout_preferences.dart';
import '../../../profile/presentation/equipment_picker.dart';
import '../../../favourites/favourite_widgets.dart';
import '../../../quick_workout/quick_workout_service.dart';
import '../../../../core/catalog/catalog_info.dart';
import '../../../../core/catalog/catalog_texts.dart';
import '../../../../core/catalog/exercise_traits.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/services/entitlement_service.dart';
import '../../../../core/settings/workout_preferences_store.dart';
import '../../../../core/widgets/message_page.dart';
import '../../../active_workout/domain/entities/active_exercise.dart';
import '../../../active_workout/domain/services/resume_recovery.dart';
import '../../../paywall/domain/paywall_service.dart';
import '../../../paywall/presentation/widgets/premium_gate.dart';
import '../../../exercise_motion/exercise_sheet.dart';
import '../../../exercise_motion/motion_view.dart';
import '../../../profile/domain/user_profile.dart';
import '../../../profile/presentation/doctor_widgets.dart';
import '../../../profile/presentation/profile_form.dart';
import '../../../profile/profile_service.dart';
import '../../domain/entities/plan.dart';
import '../../domain/repositories/plan_repository.dart';

/// Shows exactly what the next workout contains, and whether it is premium,
/// before anything starts.
class PlanPreviewScreen extends StatefulWidget {
  const PlanPreviewScreen({super.key, required this.planId});

  final String planId;

  @override
  State<PlanPreviewScreen> createState() => _PlanPreviewScreenState();
}

class _PlanPreviewScreenState extends State<PlanPreviewScreen> {
  late Future<(Plan?, List<ActiveExercise>)> _content = _load();
  UserProfile? _profile;
  List<String> _reasons = const [];

  static const _healthGoals = {
    'fatty_liver',
    'diabetes',
    'blood_pressure',
    'cholesterol',
    'pcos',
    'postnatal',
    'pelvic_floor',
    'knee',
    'back',
    'seniors',
  };

  Future<(Plan?, List<ActiveExercise>)> _load() async {
    final profiles = getIt<ProfileService>();
    _profile = await profiles.load();
    if (widget.planId == ProfileService.planId) {
      _reasons = await profiles.planReasons();
    }
    return (
      await getIt<PlanRepository>().watchPlanDetail(widget.planId).first,
      await getIt<WorkoutSessionLoader>().loadPlanExercises(widget.planId),
    );
  }

  /// Why this exercise may not suit the user, if it may not.
  String? _concern(ActiveExercise e) {
    final profile = _profile;
    if (profile == null) return null;
    return ExerciseSafety.concern(
      e.exerciseId,
      exerciseTraits[e.exerciseId],
      profile,
      getIt<ProfileService>().year,
    );
  }

  Future<void> _setHidden(ActiveExercise exercise, {required bool hidden}) async {
    await getIt<WorkoutPreferencesStore>().update(
      (p) => p.copyWith(
        hiddenExercises: hidden
            ? {...p.hiddenExercises, exercise.exerciseId}
            : ({...p.hiddenExercises}..remove(exercise.exerciseId)),
      ),
    );
    if (!mounted) return;
    setState(() {
      _content = _load();
    });
    if (!hidden) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${exercise.name} is hidden from every workout.'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => _setHidden(exercise, hidden: false),
          ),
        ),
      );
  }

  Future<void> _start(Plan plan) async {
    if (plan.isPremium && !await getIt<EntitlementService>().isPremium) {
      if (!mounted) return;
      final unlocked = await openPaywall(context, PremiumFeature.premiumPlans);
      if (unlocked != true) return;
    }
    if (mounted) await context.push('/workout?planId=${plan.id}');
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return FutureBuilder<(Plan?, List<ActiveExercise>)>(
      future: _content,
      builder: (context, snapshot) {
        final data = snapshot.data;
        final plan = data?.$1;
        if (data == null || plan == null) {
          if (snapshot.connectionState == ConnectionState.done) {
            return const MessagePage.notFound();
          }
          return Scaffold(
            appBar: AppBar(),
            body: Center(
              child: const CircularProgressIndicator(),
            ),
          );
        }
        final exercises = data.$2;
        return Scaffold(
          appBar: AppBar(
            actions: [
              // Quick workouts are replaced each time, so not those.
              if (plan.id != QuickWorkoutService.planId)
                FavouriteButton.plan(plan.id, name: plan.name),
              const SizedBox(width: 8),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              Text(plan.name, style: text.displaySmall),
              const SizedBox(height: 8),
              Text(
                'About ${estimatedMinutes(exercises)} minutes',
                style: text.titleLarge,
              ),
              if (plan.description.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(plan.description, style: text.bodyLarge),
              ],
              if (_reasons.isNotEmpty) ...[
                const SizedBox(height: 16),
                PlanReasons(reasons: _reasons),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () async {
                      await context.push('/settings/profile');
                      if (mounted) setState(() => _content = _load());
                    },
                    child: const Text('Change my profile'),
                  ),
                ),
              ],
              if (_healthGoals.contains(plan.goal) ||
                  (_profile?.askDoctorFirst ?? false) ||
                  (widget.planId == ProfileService.planId &&
                      (_profile?.conditions.isNotEmpty ?? false))) ...[
                const SizedBox(height: 16),
                HealthNote(askDoctorFirst: _profile?.askDoctorFirst ?? false),
              ],
              if (_profile case final p?
                  when p.conditions.any((c) => c.needsDoctor) &&
                      (widget.planId == ProfileService.planId ||
                          _healthGoals.contains(plan.goal))) ...[
                const SizedBox(height: 16),
                StopSigns(conditions: p.conditions),
              ],
              if (planInfo[plan.id] case final info?) _PlanDetails(info: info),
              const SizedBox(height: 24),
              if (!plan.isCustom)
                _ForEquipment(
                  onChanged: () {
                    if (mounted) {
                      setState(() {
                        _content = _load();
                      });
                    }
                  },
                ),
              if (exercises.isEmpty)
                const Text(
                  'You have hidden every exercise in this plan. '
                  'Bring some back in Settings.',
                )
              else
                for (final exercise in exercises)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    onTap: () => showExerciseSheet(
                      context,
                      exercise.exerciseId,
                      exercise.name,
                    ),
                    leading: SizedBox.square(
                      dimension: 52,
                      child: ExerciseMotionView(
                        exerciseId: exercise.exerciseId,
                        color: Theme.of(context).colorScheme.onSurface,
                        playing: false,
                      ),
                    ),
                    title: Text(exercise.name, style: text.titleMedium),
                    subtitle: Text(
                      switch (_concern(exercise)) {
                        _ when exercise.insteadOf != null =>
                          '${_prescription(exercise)}\n'
                              'Instead of ${exercise.insteadOf}',
                        final why? => '${_prescription(exercise)}\n'
                            'May not suit you, because $why',
                        null => _prescription(exercise),
                      },
                    ),
                    trailing: PopupMenuButton<void>(
                      tooltip: 'Options for ${exercise.name}',
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          onTap: () => _setHidden(exercise, hidden: true),
                          child: const Text('Hide from my workouts'),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(64),
              ),
              onPressed: exercises.isEmpty ? null : () => _start(plan),
              child: Text(
                plan.isPremium ? 'Start (premium plan)' : 'Start workout',
              ),
            ),
          ),
        );
      },
    );
  }

  String _prescription(ActiveExercise e) =>
      e.isReps ? '${e.sets} × ${e.targetReps ?? '?'} reps' : '${e.sets} × ${e.workSeconds} seconds';
}

/// Rough length: three seconds a rep, plus rest between sets.
int estimatedMinutes(List<ActiveExercise> exercises) {
  var seconds = 0;
  for (final e in exercises) {
    final set = e.isReps ? (e.targetReps ?? 10) * 3 : e.workSeconds ?? 0;
    seconds += e.sets * (set + e.restSeconds) +
        (e.restAfter ?? e.restSeconds) -
        e.restSeconds;
  }
  return (seconds / 60).ceil();
}

/// Who a plan is for and how to use it.
class _PlanDetails extends StatelessWidget {
  const _PlanDetails({required this.info});
  final PlanInfo info;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('About this plan', style: text.headlineSmall),
          for (final (title, body) in [
            ('Who it is for', info.who),
            ('Your week', info.week),
            ('When it gets easy', info.onward),
            if (info.care case final care?) ('Good to know', care),
          ]) ...[
            const SizedBox(height: 12),
            Text(title, style: text.titleMedium),
            const SizedBox(height: 2),
            Text(body),
          ],
        ],
      ),
    );
  }
}

/// What the plan was fitted to, and the way to change it.
class _ForEquipment extends StatelessWidget {
  const _ForEquipment({required this.onChanged});
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => StreamBuilder<WorkoutPreferences>(
        stream: getIt<WorkoutPreferencesStore>().watch(),
        builder: (context, snapshot) {
          final owned = snapshot.data?.equipment ?? const <String>{};
          return Row(
            children: [
              Expanded(child: Text(equipmentSummary(owned))),
              TextButton(
                onPressed: () async {
                  await showEquipmentSheet(context);
                  onChanged();
                },
                child: const Text('Change'),
              ),
            ],
          );
        },
      );
}
