import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/database/app_database.dart';
import '../../core/di/injection.dart';
import '../../core/platform.dart';
import '../../core/services/entitlement_service.dart';
import '../../core/settings/workout_preferences.dart';
import '../../core/settings/workout_preferences_store.dart';
import '../active_workout/presentation/voice/stt_service.dart';
import '../profile/presentation/equipment_picker.dart';
import '../../core/utils/share_file.dart';
import '../active_workout/presentation/voice/tts_service.dart';
import '../exercise_motion/motion_view.dart';
import '../activity/data/activity_service.dart';
import '../active_workout/presentation/voice/voice_command.dart';
import '../history/data/workout_export.dart';
import '../profile/profile_service.dart';
import 'voice_setup_card.dart';
import 'workout_times_editor.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _store = getIt<WorkoutPreferencesStore>();
  late final Stream<WorkoutPreferences> _preferences = _store.watch();
  final Stream<List<Exercise>> _exercises =
      getIt<AppDatabase>().exercisesDao.watchAll();

  /// Follows the finger while dragging; saved on release.
  double? _dragVolume;

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _setVolume(double value) async {
    await _store.update((p) => p.copyWith(coachVolume: value));
    if (mounted) setState(() => _dragVolume = null);
    final tts = getIt<TtsService>();
    await tts.setVolume(value);
    await tts.speak('Ten seconds left');
  }

  /// Equipment and hidden exercises shape the personal plan too.
  Future<void> _updateAndRebuild(
    WorkoutPreferences Function(WorkoutPreferences) change,
  ) async {
    await _store.update(change);
    await getIt<ProfileService>().rebuildPlan();
  }

  Future<void> _countSteps(bool on) async {
    final activity = getIt<ActivityService>();
    var ok = false;
    try {
      if (on) {
        ok = await activity.turnOn();
      } else {
        await activity.turnOff();
        ok = true;
      }
    } catch (_) {
      ok = false;
    }
    if (!ok) {
      _say(
        'Allow physical activity for FitVoice in your phone settings, and '
        'update Google Play services.',
      );
    }
  }

  Future<void> _trackSleep(bool on) async {
    final activity = getIt<ActivityService>();
    var ok = false;
    try {
      if (on) {
        ok = await activity.turnOnSleep();
      } else {
        await activity.turnOffSleep();
        ok = true;
      }
    } catch (_) {
      ok = false;
    }
    if (!ok) {
      _say(
        'Allow physical activity for FitVoice in your phone settings, and '
        'update Google Play services.',
      );
    }
  }

  Future<void> _export() async {
    try {
      final csv = await getIt<WorkoutExport>().toCsv();
      await shareFile(
        utf8.encode(csv),
        'fitvoice_workouts.csv',
        'text/csv',
        download: true,
      );
    } catch (_) {
      _say('Your workouts could not be exported. Please try again.');
    }
  }

  Future<void> _manageSubscription() async {
    final url = Uri.parse(
      defaultTargetPlatform == TargetPlatform.iOS
          ? 'https://apps.apple.com/account/subscriptions'
          : 'https://play.google.com/store/account/subscriptions',
    );
    var opened = false;
    try {
      opened = await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
    if (!opened) _say('Open your app store’s subscription page to cancel.');
  }

  Future<void> _restore() async {
    try {
      final entitlement = getIt<EntitlementService>();
      await entitlement.restore();
      _say(
        await entitlement.isPremium
            ? 'Premium is active.'
            : 'No earlier purchase was found.',
      );
    } catch (_) {
      _say('Purchases are unavailable right now. Please try again later.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: StreamBuilder<WorkoutPreferences>(
        stream: _preferences,
        builder: (context, preferences) => StreamBuilder<List<Exercise>>(
          stream: _exercises,
          builder: (context, exercises) => _list(
            preferences.data ?? const WorkoutPreferences(),
            exercises.data ?? const [],
          ),
        ),
      ),
    );
  }

  Widget _list(WorkoutPreferences p, List<Exercise> exercises) {
    final hidden = [
      for (final e in exercises)
        if (p.hiddenExercises.contains(e.id)) e,
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      children: [
        VoiceSetupCard(
          taught: p.voiceTaught,
          onlyMine: p.onlyMyVoice,
          heard: getIt<SttService>().heard,
          notYou: getIt<SttService>().notYou,
          onOnlyMine: (on) => _store.update((p) => p.copyWith(onlyMyVoice: on)),
        ),
        const SizedBox(height: 12),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('My profile'),
          subtitle: const Text(
            'Level, goal, height, weight, health. Changes update your plan.',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/settings/profile'),
        ),
        const _Heading('Voice coach'),
        SegmentedButton<CoachMode>(
          segments: const [
            ButtonSegment(value: CoachMode.full, label: Text('Everything')),
            ButtonSegment(value: CoachMode.countdown, label: Text('Time only')),
            ButtonSegment(value: CoachMode.off, label: Text('Off')),
          ],
          showSelectedIcon: false,
          selected: {p.coach},
          onSelectionChanged: (value) =>
              _store.update((p) => p.copyWith(coach: value.first)),
        ),
        const SizedBox(height: 16),
        const Text('Timer sound'),
        const SizedBox(height: 8),
        SegmentedButton<TimerSounds>(
          segments: const [
            ButtonSegment(
              value: TimerSounds.always,
              label: Text('Every second'),
            ),
            ButtonSegment(value: TimerSounds.lastTen, label: Text('Last 5')),
            ButtonSegment(value: TimerSounds.off, label: Text('Off')),
          ],
          showSelectedIcon: false,
          selected: {p.timerSounds},
          onSelectionChanged: (value) =>
              _store.update((p) => p.copyWith(timerSounds: value.first)),
        ),
        const SizedBox(height: 16),
        const Text('Volume of the coach and timer, separate from your music'),
        Slider(
          value: _dragVolume ?? p.coachVolume,
          divisions: 10,
          label: '${((_dragVolume ?? p.coachVolume) * 100).round()}%',
          onChanged: p.coach == CoachMode.off &&
                  p.timerSounds == TimerSounds.off
              ? null
              : (value) => setState(() => _dragVolume = value),
          onChangeEnd: _setVolume,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Listen for voice commands'),
          subtitle: const Text('Only during a workout'),
          value: p.voiceControl,
          onChanged: (value) =>
              _store.update((p) => p.copyWith(voiceControl: value)),
        ),
        if (p.voiceControl)
          Text(
            'Say ${[for (final c in VoiceCommand.values) '“${c.say}”'].join(', ')}.',
          ),
        if (hasPhoneSensors) ...[
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Ask what to do when the app opens'),
          subtitle: const Text(
            'Say “Hey Google, open FitVoice”, then the workout you want.',
          ),
          value: p.askOnOpen,
          onChanged: (value) =>
              _store.update((p) => p.copyWith(askOnOpen: value)),
        ),
        const _Heading('Steps'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Count my steps all day'),
          subtitle: const Text(
            'Also while the app is closed. Steps, walks and weight stay on '
            'this phone.',
          ),
          value: p.countSteps,
          onChanged: _countSteps,
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                'Goal: ${p.stepGoal} steps a day',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final (label, icon, change) in const [
              ('Lower goal', Icons.remove, -500),
              ('Higher goal', Icons.add, 500),
            ])
              IconButton(
                tooltip: label,
                icon: Icon(icon),
                onPressed: p.stepGoal + change < 1000 ||
                        p.stepGoal + change > 20000
                    ? null
                    : () => _store.update(
                          (p) => p.copyWith(stepGoal: p.stepGoal + change),
                        ),
              ),
          ],
        ),
        const _Heading('More tracking'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Estimate my sleep'),
          subtitle: const Text(
            'From the phone lying still in the dark near you. The first night '
            'shows the next day.',
          ),
          value: p.trackSleep,
          onChanged: _trackSleep,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Count my reps'),
          subtitle: const Text(
            'For squats, lunges and other standing leg moves, with the phone '
            'in a trouser pocket. Voice commands are harder to hear from '
            'there.',
          ),
          value: p.countReps,
          onChanged: (on) => _store.update((p) => p.copyWith(countReps: on)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('GPS route on walks and runs'),
          subtitle: const Text('Turn it on from the walk screen.'),
          value: p.trackRoute,
          onChanged: p.trackRoute
              ? (_) => _store.update((p) => p.copyWith(trackRoute: false))
              : null,
        ),
        ],
        const _Heading('My workout times'),
        WorkoutTimesEditor(preferences: p),
        const _Heading('Exercise animations'),
        const _FigureStylePicker(),
        const SizedBox(height: 12),
        SizedBox(
          height: 180,
          child: ExerciseMotionView(
            exerciseId: 'ex-squat-0001',
            name: 'a squat',
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        const _Heading('Rest between sets'),
        SegmentedButton<RestMode>(
          segments: const [
            ButtonSegment(value: RestMode.planned, label: Text('As planned')),
            ButtonSegment(value: RestMode.short, label: Text('Half')),
            ButtonSegment(value: RestMode.off, label: Text('None')),
          ],
          showSelectedIcon: false,
          selected: {p.rest},
          onSelectionChanged: (value) =>
              _store.update((p) => p.copyWith(rest: value.first)),
        ),
        if (p.rest != RestMode.off) ...[
          const SizedBox(height: 16),
          const Text(
            'Before the next exercise, at least. Say “pause” if you need '
            'longer, or “take a rest” in the middle of a set.',
          ),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            segments: [
              for (final s in const [10, 15, 20, 30])
                ButtonSegment(value: s, label: Text('$s s')),
            ],
            showSelectedIcon: false,
            selected: {p.betweenSeconds},
            onSelectionChanged: (value) => _store
                .update((p) => p.copyWith(betweenSeconds: value.first)),
          ),
        ],
        const _Heading('My equipment'),
        EquipmentPicker(
          onChanged: () => getIt<ProfileService>().rebuildPlan(),
        ),
        const _Heading('Hidden exercises'),
        if (hidden.isEmpty)
          const Text(
            'None. To hide one, open a workout and use the menu beside it.',
          ),
        for (final exercise in hidden)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(exercise.name),
            trailing: TextButton(
              onPressed: () => _updateAndRebuild(
                (p) => p.copyWith(
                  hiddenExercises: {...p.hiddenExercises}..remove(exercise.id),
                ),
              ),
              child: const Text('Bring back'),
            ),
          ),
        const _Heading(hasPhoneSensors ? 'Subscription and data' : 'Your data'),
        if (!hasPhoneSensors)
          const Text(
            'Everything is kept in this browser, separate from the phone app. '
            'Clearing this site’s data deletes it.',
          ),
        if (hasPhoneSensors) ...[
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Manage or cancel subscription'),
          subtitle: const Text('Opens your app store. Paid time is kept.'),
          trailing: const Icon(Icons.open_in_new),
          onTap: _manageSubscription,
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Restore purchases'),
          onTap: _restore,
        ),
        ],
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Export workouts'),
          subtitle: const Text('Every set, as a CSV file'),
          onTap: _export,
        ),
      ],
    );
  }
}

/// Simple or realistic figures. Owns its stream: the settings list is lazy,
/// so this is built again after scrolling back, and a stream can be listened
/// to only once.
class _FigureStylePicker extends StatefulWidget {
  const _FigureStylePicker();

  @override
  State<_FigureStylePicker> createState() => _FigureStylePickerState();
}

class _FigureStylePickerState extends State<_FigureStylePicker> {
  final Stream<FigureLook> _looks = FigureLook.watch();

  @override
  Widget build(BuildContext context) => StreamBuilder<FigureLook>(
        stream: _looks,
        initialData: FigureLook.last,
        builder: (context, look) => SegmentedButton<FigureStyle>(
          segments: const [
            ButtonSegment(value: FigureStyle.lines, label: Text('Simple')),
            ButtonSegment(value: FigureStyle.human, label: Text('Realistic')),
          ],
          showSelectedIcon: false,
          selected: {(look.data ?? FigureLook.last).style},
          onSelectionChanged: (value) => getIt<WorkoutPreferencesStore>()
              .update((p) => p.copyWith(figure: value.first)),
        ),
      );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 32, bottom: 12),
        child: Text(text, style: Theme.of(context).textTheme.headlineSmall),
      );
}
