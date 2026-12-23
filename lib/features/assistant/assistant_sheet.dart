import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/injection.dart';
import '../../core/settings/workout_preferences.dart';
import '../../core/settings/workout_preferences_store.dart';
import '../../core/services/clock_service.dart';
import '../active_workout/domain/services/resume_recovery.dart';
import '../activity/data/activity_service.dart';
import '../activity/domain/step_analysis.dart';
import '../active_workout/presentation/voice/tts_service.dart';
import '../food/food_service.dart';
import '../profile/presentation/doctor_widgets.dart';
import '../profile/profile_service.dart';
import '../quick_workout/quick_workout_service.dart';
import '../workout_plans/domain/repositories/plan_repository.dart';
import 'assistant_ear.dart';
import 'assistant_request.dart';

/// Asks what to do, hears the answer, and does it. No touch needed.
///
/// [uninvited] when the app asks by itself on opening. Closing it then means
/// that it stays quiet for the rest of the day.
Future<void> showAssistant(
  BuildContext context, {
  bool uninvited = false,
}) async {
  final request = await showModalBottomSheet<AssistantRequest>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _AssistantSheet(uninvited: uninvited),
  );
  // Closed in the middle of a sentence: say no more, hear no more.
  if (request == null) await getIt<TtsService>().stop();
  await getIt<AssistantEar>().cancel();
  if (request == null && uninvited) {
    final today = StepAnalysis.dayKey(getIt<ClockService>().now());
    await getIt<WorkoutPreferencesStore>()
        .update((p) => p.copyWith(closedOn: today));
  }
  if (request == null || !context.mounted) return;
  switch (request) {
    case StartPlanRequest(:final planId):
      final plan = await getIt<PlanRepository>().watchPlanDetail(planId).first;
      final profile = await getIt<ProfileService>().load();
      if (!context.mounted || plan == null) return;
      if (profile != null && profile.askDoctorFirst) {
        await showDoctorFirst(context, profile);
        return;
      }
      // A premium plan still needs its preview, where it can be unlocked;
      // with a condition that needed a doctor, the preview has the stop
      // signs and says which exercises may not suit.
      final preview = plan.isPremium ||
          (profile?.conditions.any((c) => c.needsDoctor) ?? false);
      await context.push(
        preview ? '/plans/view?planId=$planId' : '/workout?planId=$planId',
      );
    case QuickWorkoutRequest(:final minutes):
      final made = await getIt<QuickWorkoutService>().create(minutes);
      if (!context.mounted) return;
      if (made == QuickWorkoutResult.askDoctorFirst) {
        final profile = await getIt<ProfileService>().load();
        if (context.mounted && profile != null) {
          await showDoctorFirst(context, profile);
        }
        return;
      }
      if (!made.isMade) return;
      await context.push('/workout?planId=${QuickWorkoutService.planId}');
    case ResumeRequest():
      await context.push('/workout?resume=true');
    case OpenRequest(:final route):
      const tabs = {'/plans', '/history', '/settings'};
      if (tabs.contains(Uri.parse(route).path)) {
        context.go(route);
      } else {
        await context.push(route);
      }
    case TrackRequest(:final isRun):
      await context.push(isRun ? '/walk?run=true' : '/walk');
    case DrinkRequest(:final millilitres):
      await getIt<FoodService>().drink(millilitres);
    case EatRequest(:final what):
      await getIt<FoodService>().eat(what);
    case AddTodoRequest(:final title):
      await getIt<ActivityService>().addTodo(title, daily: false);
    case CloseAppRequest():
      // A web page may not close itself.
      if (!kIsWeb) await SystemNavigator.pop();
  }
}

class _AssistantSheet extends StatefulWidget {
  const _AssistantSheet({required this.uninvited});
  final bool uninvited;

  @override
  State<_AssistantSheet> createState() => _AssistantSheetState();
}

class _AssistantSheetState extends State<_AssistantSheet> {
  final _ear = getIt<AssistantEar>();
  final _tts = getIt<TtsService>();
  String _heard = '';
  String? _message;
  bool _listening = false;

  static const _examples = [
    'Start my workout',
    'Fatty liver workout',
    'Ten minutes',
    'I drank a glass of water',
    'Track my walk',
    'Remind me to drink water',
    'Continue',
    'Close the app',
  ];

  @override
  void initState() {
    super.initState();
    unawaited(_ask());
  }

  Future<void> _say(String text) async {
    final preferences = await getIt<WorkoutPreferencesStore>().load();
    if (!mounted || preferences.coach == CoachMode.off) return;
    // Never let a silent or missing voice hold up listening.
    await _tts.speak(text).timeout(
          const Duration(seconds: 4),
          onTimeout: () {},
        );
  }

  Future<void> _ask() async {
    setState(() {
      _message = null;
      _heard = '';
    });
    await _say('What would you like to do?');
    for (var attempt = 0; attempt < 2; attempt++) {
      if (!mounted) return;
      setState(() => _listening = true);
      final phrase = await _ear.listenOnce(
        onWords: (words) {
          if (mounted) setState(() => _heard = words);
        },
      );
      if (!mounted) return;
      setState(() => _listening = false);
      if (phrase == null) {
        setState(() => _message = 'I did not hear anything.');
        return;
      }
      final request = await _understand(phrase);
      if (!mounted) return;
      if (request != null) {
        await _say(_confirmation(request));
        if (mounted) Navigator.of(context).pop(request);
        return;
      }
      setState(() => _message = 'I heard “$phrase”, but not what to start.');
      if (attempt == 0) await _say('Sorry, which workout?');
    }
  }

  Future<AssistantRequest?> _understand(String phrase) async {
    final plans = await getIt<PlanRepository>().watchPlans().first;
    final profile = await getIt<ProfileService>().load();
    final request = AssistantParser.parse(
      phrase,
      level: profile?.level.name ?? 'beginner',
      plans: [
        for (final p in plans)
          if (p.id != QuickWorkoutService.planId)
            SpokenPlan(id: p.id, name: p.name, goal: p.goal, level: p.level),
      ],
    );
    if (request is ResumeRequest &&
        await getIt<SessionResumer>().findResumable() == null) {
      return AssistantParser.parse(
        'start my workout',
        plans: [
          for (final p in plans)
            if (p.id == ProfileService.planId)
              SpokenPlan(id: p.id, name: p.name, goal: p.goal, level: p.level),
        ],
      );
    }
    return request;
  }

  String _confirmation(AssistantRequest request) => switch (request) {
        StartPlanRequest(:final planName) => 'Starting $planName.',
        QuickWorkoutRequest(:final minutes) =>
          'Starting a $minutes minute workout.',
        ResumeRequest() => 'Carrying on where you left off.',
        OpenRequest(:final name) => 'Opening $name.',
        TrackRequest(:final isRun) =>
          isRun ? 'Tracking your run.' : 'Tracking your walk.',
        DrinkRequest(:final millilitres) =>
          'Added $millilitres millilitres of water.',
        EatRequest(:final what) => 'Noted: $what.',
        AddTodoRequest(:final title) => 'Added: $title.',
        CloseAppRequest() => 'See you next time.',
      };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('What would you like to do?', style: text.headlineMedium),
            const SizedBox(height: 12),
            Text(
              _heard.isNotEmpty
                  ? '“$_heard”'
                  : _message ?? (_listening ? 'Listening' : 'One moment'),
              style: text.titleLarge,
            ),
            if (kIsWeb)
              const Text(
                'Your browser’s speech service turns this into text.',
              ),
            const SizedBox(height: 20),
            Text('Try saying', style: text.bodyMedium),
            const SizedBox(height: 4),
            for (final example in _examples) Text('“$example”'),
            const SizedBox(height: 20),
            if (!_listening && _message != null)
              FilledButton.icon(
                onPressed: _ask,
                icon: const Icon(Icons.mic),
                label: const Text('Ask me again'),
              ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(widget.uninvited ? 'Not today' : 'Not now'),
            ),
            if (widget.uninvited)
              TextButton(
                onPressed: () async {
                  final navigator = Navigator.of(context);
                  await getIt<WorkoutPreferencesStore>()
                      .update((p) => p.copyWith(askOnOpen: false));
                  navigator.pop();
                },
                child: const Text('Never ask when I open the app'),
              ),
          ],
        ),
      ),
    );
  }
}
