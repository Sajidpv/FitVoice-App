import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../widgets/easier_days.dart';
import '../widgets/today_times.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/services/clock_service.dart';
import '../../../../core/settings/workout_preferences.dart';
import '../../../../core/settings/workout_preferences_store.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../active_workout/domain/repositories/session_repository.dart';
import '../../../active_workout/domain/services/resume_recovery.dart';
import '../../../activity/domain/step_analysis.dart';
import '../../../activity/presentation/today_panel.dart';
import '../../../assistant/assistant_sheet.dart';
import '../../../favourites/favourite_widgets.dart';
import '../../../profile/domain/user_profile.dart';
import '../../../profile/presentation/equipment_picker.dart';
import '../../../profile/presentation/doctor_widgets.dart';
import '../../../workout_plans/domain/repositories/plan_repository.dart';
import '../../../profile/profile_service.dart';
import '../../../quick_workout/quick_workout_service.dart';
import '../../../settings/voice_setup_card.dart';

/// Today (flows §2): say how long you have, and get a workout that fits.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'tell-me',
        onPressed: () => showAssistant(context),
        icon: const Icon(Icons.mic),
        label: const Text('Tell me'),
      ),
      body: _AskOnOpen(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 96),
            children: [
              const _ResumeCard(),
              const _VoiceSetup(),
              const EasierDays(),
              const TodayTimes(),
              const _MyPlanCard(),
              const FavouriteList(few: true),
              const TodayPanel(),
              Text('How long have you got?', style: text.displaySmall),
              const SizedBox(height: 20),
              const _MinuteGrid(),
              const SizedBox(height: 12),
              const _EquipmentNote(),
              const SizedBox(height: 32),
              OutlinedButton.icon(
                onPressed: () => context.go('/plans'),
                icon: const Icon(Icons.calendar_today_outlined),
                label: const Text('Follow a plan'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => context.push('/quick-timer'),
                icon: const Icon(Icons.timer_outlined),
                label: const Text('Just a timer'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opened by voice, the app should not need a tap: ask straight away on
/// launch, and again when it comes back after a while.
class _AskOnOpen extends StatefulWidget {
  const _AskOnOpen({required this.child});
  final Widget child;

  @override
  State<_AskOnOpen> createState() => _AskOnOpenState();
}

class _AskOnOpenState extends State<_AskOnOpen> {
  static const _awhile = Duration(seconds: 30);

  /// Once per launch, not each time Today is rebuilt.
  static bool _askedThisLaunch = false;

  late final AppLifecycleListener _lifecycle;
  DateTime? _leftAt;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () => _leftAt = getIt<ClockService>().now(),
      onShow: () {
        final left = _leftAt;
        if (left != null &&
            getIt<ClockService>().now().difference(left) >= _awhile) {
          unawaited(_ask());
        }
      },
    );
    if (!_askedThisLaunch) {
      _askedThisLaunch = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _ask());
    }
  }

  Future<void> _ask() async {
    // Browsers only allow speech and the microphone after a tap.
    if (_asking || kIsWeb) return;
    final preferences = await getIt<WorkoutPreferencesStore>().load();
    if (!mounted || !preferences.askOnOpen) return;
    // Closed today means: not again today. “Tell me” still works.
    if (preferences.closedOn ==
        StepAnalysis.dayKey(getIt<ClockService>().now())) {
      return;
    }
    // Only from Today itself: not over a workout or another tab.
    final here = GoRouter.of(context).state.uri.path == '/';
    if (!here || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
    _asking = true;
    await showAssistant(context, uninvited: true);
    _asking = false;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Gone once the voice is taught, or if voice control is off.
class _VoiceSetup extends StatefulWidget {
  const _VoiceSetup();

  @override
  State<_VoiceSetup> createState() => _VoiceSetupState();
}

class _VoiceSetupState extends State<_VoiceSetup> {
  final Stream<WorkoutPreferences> _preferences =
      getIt<WorkoutPreferencesStore>().watch();

  @override
  Widget build(BuildContext context) => StreamBuilder<WorkoutPreferences>(
        stream: _preferences,
        builder: (context, snapshot) {
          final p = snapshot.data;
          if (p == null || p.voiceTaught || !p.voiceControl) {
            return const SizedBox.shrink();
          }
          return const Padding(
            padding: EdgeInsets.only(bottom: 20),
            child: VoiceSetupCard(taught: false),
          );
        },
      );
}

/// The plan made from the user's profile, or an invitation to make one.
class _MyPlanCard extends StatefulWidget {
  const _MyPlanCard();

  @override
  State<_MyPlanCard> createState() => _MyPlanCardState();
}

class _MyPlanCardState extends State<_MyPlanCard> {
  final Stream<UserProfile?> _profile = getIt<ProfileService>().watch();
  final Stream<bool> _hasPlan = getIt<PlanRepository>()
      .watchPlanDetail(ProfileService.planId)
      .map((plan) => plan != null);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<UserProfile?>(
      stream: _profile,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox.shrink();
        }
        final p = snapshot.data;
        if (p != null && p.askDoctorFirst) {
          return Card(
            margin: const EdgeInsets.only(bottom: 32),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: DoctorFirst(profile: p),
            ),
          );
        }
        if (p != null) {
          return StreamBuilder<bool>(
            stream: _hasPlan,
            builder: (context, plan) => switch (plan.data) {
              null => const SizedBox.shrink(),
              final hasPlan => _card(context, p, hasPlan: hasPlan),
            },
          );
        }
        return _card(context, null, hasPlan: false);
      },
    );
  }

  Widget _card(BuildContext context, UserProfile? p, {required bool hasPlan}) {
    final text = Theme.of(context).textTheme;
    final ready = p != null && hasPlan;
    return Card(
      margin: const EdgeInsets.only(bottom: 32),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              p == null
                  ? 'Get a plan made for you'
                  : ready
                      ? 'My plan'
                      : 'No plan fits yet',
              style: text.headlineSmall,
            ),
            const SizedBox(height: 4),
            Text(
              p == null
                  ? 'From your age, height, weight, goal and health.'
                  : ready
                      ? '${p.minutes} minutes, ${p.daysPerWeek} days a week'
                      : 'Too few exercises suit your answers and '
                          'equipment. Adding equipment may help.',
            ),
            const SizedBox(height: 16),
            if (ready)
              FilledButton(
                onPressed: () =>
                    context.push('/plans/view?planId=${ProfileService.planId}'),
                child: const Text('See today’s workout'),
              ),
            if (ready)
              TextButton(
                onPressed: () => context.push('/settings/profile'),
                child: const Text('Change my profile'),
              )
            else
              FilledButton(
                onPressed: () => context.push('/settings/profile'),
                child: Text(p == null ? 'Set it up' : 'Open my profile'),
              ),
          ],
        ),
      ),
    );
  }
}

class _MinuteGrid extends StatefulWidget {
  const _MinuteGrid();

  @override
  State<_MinuteGrid> createState() => _MinuteGridState();
}

class _MinuteGridState extends State<_MinuteGrid> {
  int? _creating;

  Future<void> _create(int minutes) async {
    setState(() => _creating = minutes);
    var created = QuickWorkoutResult.nothingFits;
    try {
      created = await getIt<QuickWorkoutService>().create(minutes);
    } catch (_) {
      created = QuickWorkoutResult.nothingFits;
    }
    if (!mounted) return;
    setState(() => _creating = null);
    if (created == QuickWorkoutResult.askDoctorFirst) {
      final profile = await getIt<ProfileService>().load();
      if (mounted && profile != null) await showDoctorFirst(context, profile);
    } else if (created.isMade) {
      await context.push('/plans/view?planId=${QuickWorkoutService.planId}');
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No exercises fit. Check your equipment and hidden exercises '
            'in Settings.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return GridView.count(
      crossAxisCount: 2,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.35,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (final minutes in const [10, 15, 20, 30])
          Material(
            color: Plate.yellow,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _creating == null ? () => _create(minutes) : null,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: _creating == minutes
                    ? const Center(
                        child: CircularProgressIndicator(color: Plate.ink),
                      )
                    : FittedBox(
                        alignment: Alignment.bottomLeft,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              '$minutes',
                              style:
                                  text.displayLarge?.copyWith(color: Plate.ink),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'min',
                              style: text.headlineMedium
                                  ?.copyWith(color: Plate.ink),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ),
      ],
    );
  }
}

class _EquipmentNote extends StatefulWidget {
  const _EquipmentNote();

  @override
  State<_EquipmentNote> createState() => _EquipmentNoteState();
}

class _EquipmentNoteState extends State<_EquipmentNote> {
  final Stream<WorkoutPreferences> _preferences =
      getIt<WorkoutPreferencesStore>().watch();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<WorkoutPreferences>(
      stream: _preferences,
      builder: (context, snapshot) {
        final owned = snapshot.data?.equipment ?? const <String>{};
        return Row(
          children: [
            Expanded(
              child: Text(
                equipmentSummary(owned),
              ),
            ),
            TextButton(
              onPressed: () => showEquipmentSheet(context),
              child: const Text('Change'),
            ),
          ],
        );
      },
    );
  }
}

class _ResumeCard extends StatefulWidget {
  const _ResumeCard();

  @override
  State<_ResumeCard> createState() => _ResumeCardState();
}

class _ResumeCardState extends State<_ResumeCard> {
  final Stream<ResumableSession?> _resumable =
      getIt<SessionResumer>().watchResumable();

  Future<void> _end(ResumableSession session) =>
      getIt<SessionRepository>().finishSession(
        sessionId: session.sessionId,
        outcome: SessionOutcome.abandoned,
        endedAt: getIt<ClockService>().now(),
        totalVolume: session.volume > 0 ? session.volume : null,
      );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return StreamBuilder<ResumableSession?>(
      stream: _resumable,
      builder: (context, snapshot) {
        final session = snapshot.data;
        if (session == null) return const SizedBox.shrink();
        final next = session.exercises[session.position.exerciseIndex].name;
        return Card(
          margin: const EdgeInsets.only(bottom: 32),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Unfinished workout', style: text.headlineSmall),
                const SizedBox(height: 4),
                Text('Next: $next, set ${session.position.setIndex + 1}'),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => context.push('/workout?resume=true'),
                  child: const Text('Continue workout'),
                ),
                TextButton(
                  onPressed: () => _end(session),
                  child: const Text('End it here'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
