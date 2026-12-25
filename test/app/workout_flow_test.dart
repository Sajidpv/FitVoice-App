// Drives the real app (router, blocs, timer, database) through whole
// workouts. Only the speaker, microphone and clock are replaced.
//
// Screenshots: flutter test --update-goldens test/app/workout_flow_test.dart

import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:fitvoice/features/active_workout/domain/entities/script_segment.dart';
import 'package:fitvoice/features/active_workout/domain/entities/exercise_prescription.dart';
import 'package:fitvoice/features/active_workout/domain/services/session_script_compiler.dart';
import 'package:fitvoice/features/period/period_calendar.dart';
import 'package:fitvoice/features/period/period_store.dart';
import 'package:fitvoice/features/active_workout/domain/services/resume_recovery.dart';
import 'package:fitvoice/features/active_workout/domain/entities/active_exercise.dart';
import 'package:fitvoice/core/catalog/exercise_traits.dart';
import 'package:fitvoice/core/catalog/exercise_trait.dart';
import 'package:fitvoice/app.dart';
import 'package:fitvoice/core/database/app_database.dart';
import 'package:fitvoice/core/database/seed/catalog_seed_loader.dart';
import 'package:fitvoice/core/database/tables.dart';
import 'package:fitvoice/core/di/injection.dart';
import 'package:fitvoice/core/services/clock_service.dart';
import 'package:fitvoice/core/settings/workout_preferences_store.dart';
import 'package:fitvoice/features/active_workout/presentation/bloc/timer_state.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/keyword_detector.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/stt_service.dart';
import 'package:fitvoice/core/settings/workout_preferences.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/tick_planner.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/timer_sound_player.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/tts_service.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/voice_command.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/voice_profile.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/voice_profile_store.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/workout_cue_planner.dart';
import 'package:fitvoice/features/activity/data/activity_service.dart';
import 'package:fitvoice/features/activity/data/location_source.dart';
import 'package:fitvoice/features/activity/data/pulse_camera.dart';
import 'package:fitvoice/features/activity/data/step_source.dart';
import 'package:fitvoice/features/activity/domain/step_analysis.dart';
import 'package:fitvoice/features/assistant/assistant_ear.dart';
import 'package:fitvoice/features/profile/domain/user_profile.dart';
import 'package:fitvoice/features/quick_workout/quick_workout_service.dart';
import 'package:fitvoice/features/profile/profile_service.dart';
import 'package:fitvoice/router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestClock extends ClockService {
  _TestClock(this._now);
  final DateTime Function() _now;
  @override
  DateTime now() => _now();
}

/// Plans cues exactly like the real coach, but records instead of speaking.
class _RecordingCoach implements TtsService {
  final said = <String>[];
  final _planner = WorkoutCuePlanner();

  @override
  void announce(TimerState state) {
    if (state is! TimerRunInProgress) return;
    for (final cue in _planner.onTick(
      index: state.segmentIndex,
      label: state.segment.label,
      isOpenEnded: state.segment.isOpenEnded,
      remaining: state.remaining,
      progress: state.progress,
    )) {
      said.add(cue.text);
    }
  }

  @override
  Future<void> speak(String text) async => said.add(text);
  @override
  Future<void> stop() async {}
  @override
  Future<void> setVolume(double value) async {}
  @override
  Stream<bool> get speaking => const Stream.empty();
  @override
  bool get isSpeaking => false;
  @override
  TtsVerbosity get verbosity => _planner.verbosity;
  @override
  set verbosity(TtsVerbosity value) => _planner.verbosity = value;
  @override
  set countsDown(bool value) => _planner.countsDown = value;
  @override
  void reset() => _planner.reset();
  @override
  Future<void> dispose() async {}
}

class _ScriptedMic implements SttService {
  @override
  int heard = 0;
  @override
  int notYou = 0;

  final _commands = StreamController<VoiceCommand>.broadcast();
  final _status = StreamController<SttStatus>.broadcast();
  SttStatus _current = SttStatus.unavailable;
  bool get isOn => _current == SttStatus.listening;

  void hear(VoiceCommand command) => _commands.add(command);

  void _set(SttStatus status) => _status.add(_current = status);

  @override
  Future<bool> initialize() async => true;
  @override
  Future<void> startListening() async => _set(SttStatus.listening);
  @override
  Future<void> stopListening() async => _set(SttStatus.ready);
  @override
  Stream<VoiceCommand> get commands => _commands.stream;
  @override
  Stream<SttStatus> get status => _status.stream;
  @override
  SttStatus get currentStatus => _current;
  final _takes = StreamController<HeardTake>.broadcast();
  int? teaching;
  void attempt(int takes) => _takes.add(
        HeardTake(phrase: teaching!, takes: takes, accepted: true),
      );
  @override
  Stream<HeardTake> get takes => _takes.stream;
  @override
  void teach(int? phrase) => teaching = phrase;
  @override
  Future<VoiceProfile?> finishTeaching() async => VoiceProfile(
        shapes: const {},
        voice: Float32List(4),
      );
  @override
  Future<void> dispose() async {}
}

class _SilentTimer implements TimerSoundPlayer {
  final _planner = TickPlanner();
  final played = <TimerSound>[];
  @override
  Future<void> prepare() async {}
  @override
  void follow(TimerState state) {
    final sound = _planner.next(state, TimerSounds.always);
    if (sound != null) played.add(sound);
  }

  @override
  Future<void> stop() async {}
}

class _FakeSteps implements StepSource {
  bool allowed = false;
  bool recording = false;
  List<StepMinute> minutes = [];
  final live = StreamController<int>.broadcast();

  @override
  Future<StepSupport> support() async =>
      StepSupport(allDay: true, live: true, permission: allowed);
  @override
  Future<bool> askPermission() async => allowed = true;
  @override
  Future<void> startRecording() async => recording = true;
  @override
  Future<void> stopRecording() async => recording = false;
  @override
  Future<List<StepMinute>> read(DateTime from, DateTime to) async => [
        for (final m in minutes)
          if (!m.at.isBefore(from) && m.at.isBefore(to)) m,
      ];
  @override
  Stream<int> liveCount() => live.stream;

  List<Span> nights = [];
  @override
  Future<void> startSleep() async {}
  @override
  Future<void> stopSleep() async {}
  @override
  Future<List<Span>> takeSleep() async {
    final out = nights;
    nights = [];
    return out;
  }
}

class _FakeGps implements LocationSource {
  bool on = false;
  final fixes = StreamController<Fix>.broadcast();
  @override
  Future<bool> allowed() async => on;
  @override
  Future<bool> askPermission() async => on = true;
  @override
  Stream<Fix> watch() => fixes.stream;
}

class _FakePulse implements PulseCamera {
  final out = StreamController<PulseSample>.broadcast();
  @override
  Stream<PulseSample> watch() => out.stream;
}

class _ScriptedEar implements AssistantEar {
  String? answer;
  @override
  Future<String?> listenOnce({required void Function(String) onWords}) async {
    onWords(answer ?? '');
    return answer;
  }

  @override
  Future<void> cancel() async {}
}

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> paths) {
    final loader = FontLoader(family);
    for (final path in paths) {
      loader.addFont(
        File(path).readAsBytes().then((b) => ByteData.sublistView(b)),
      );
    }
    return loader.load();
  }

  await load('Barlow', [
    for (final w in [400, 500, 600]) 'assets/fonts/Barlow-$w.ttf',
  ]);
  await load('BarlowCondensed', [
    for (final w in [600, 700]) 'assets/fonts/BarlowCondensed-$w.ttf',
  ]);
  final flutter = Platform.environment['FLUTTER_ROOT'];
  if (flutter != null) {
    await load('MaterialIcons', [
      '$flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ]);
  }
}

void main() {
  late AppDatabase db;
  late _RecordingCoach coach;
  late _SilentTimer sounds;
  late _ScriptedMic mic;
  late _ScriptedEar ear;
  late _FakeSteps steps;
  late _FakeGps gps;
  late _FakePulse pulse;

  /// Lets queries and page transitions finish, whatever is animating.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      // Stream.first completes on the real event loop, not the fake one.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 15));
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        300,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .last,
      );
    }
    // Mid-screen, clear of the floating button.
    await Scrollable.ensureVisible(tester.element(finder), alignment: .5);
    await tester.pump();
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> shot(WidgetTester tester, String name) async {
    if (!autoUpdateGoldenFiles) return;
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(
      find.byType(FitVoiceApp),
      matchesGoldenFile('shots/$name.png'),
    );
  }

  Future<void> launch(WidgetTester tester, {bool onboarded = true}) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

    await getIt.reset();
    await configureDependencies();
    getIt.allowReassignment = true;
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    coach = _RecordingCoach();
    sounds = _SilentTimer();
    mic = _ScriptedMic();
    ear = _ScriptedEar();
    steps = _FakeSteps();
    gps = _FakeGps();
    pulse = _FakePulse();
    getIt
      ..registerSingleton<AppDatabase>(db)
      ..registerSingleton<ClockService>(_TestClock(tester.binding.clock.now))
      ..registerSingleton<TtsService>(coach)
      ..registerSingleton<TimerSoundPlayer>(sounds)
      ..registerSingleton<SttService>(mic)
      ..registerSingleton<AssistantEar>(ear)
      ..registerSingleton<StepSource>(steps)
      ..registerSingleton<LocationSource>(gps)
      ..registerSingleton<PulseCamera>(pulse);

    await tester.runAsync(() async {
      await _loadFonts();
      await getIt<CatalogSeedLoader>().seedIfNeeded();
      await getIt<WorkoutPreferencesStore>()
          .update((p) => p.copyWith(askOnOpen: false));
      if (onboarded) {
        await db.settingsDao.setValue('onboarding.completed', 'true');
      }
    });
    // The router outlives each test; leave whatever the last one had open.
    appRouter.go('/');
    await tester.pumpWidget(const FitVoiceApp());
    await settle(tester);
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    // The router is shared, so leave nothing open for the next test.
    appRouter.go('/');
    await settle(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await db.close();
  }

  testWidgets('new user: quiz, timed workout, summary, history',
      (tester) async {
    await launch(tester, onboarded: false);
    await tester.enterText(find.widgetWithText(TextField, 'Age'), '42');
    await tester.enterText(find.widgetWithText(TextField, 'Height'), '168');
    await tester.enterText(find.widgetWithText(TextField, 'Weight'), '88');
    await tap(tester, find.text('Man'));
    await shot(tester, '01_about_you');
    await tap(tester, find.text('Next'));
    await tap(tester, find.text('Fatty liver'));
    await shot(tester, '02_health');
    await tap(tester, find.text('Next'));
    await tap(tester, find.text('Beginner'));
    await tap(
      tester,
      find.text('Mostly sitting, like office or IT work'),
    );
    await shot(tester, '35_workday');
    await tap(tester, find.text('Next'));
    await tap(tester, find.text('Lose weight'));
    await tap(tester, find.text('Next'));
    await tap(tester, find.text('Make my plan'));
    expect(find.text('Your plan is ready'), findsOneWidget);
    expect(find.textContaining('You sit most of the day'), findsOneWidget);
    await shot(tester, '02_recommendation');
    await tap(tester, find.text("I'll start later"));

    expect(find.text('My plan'), findsOneWidget);
    await shot(tester, '03_today');
    await tap(tester, find.text('10'));
    expect(find.text('10-minute workout'), findsOneWidget);
    await shot(tester, '04_preview');

    await tap(tester, find.text('Start workout'));
    expect(mic.isOn, isTrue);
    await tester.pump(const Duration(seconds: 25));
    await shot(tester, '05_work');
    await tester.pump(const Duration(seconds: 32));
    await shot(tester, '06_rest');

    var seconds = 0;
    while (find.text('View history').evaluate().isEmpty && seconds < 620) {
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      seconds++;
    }
    await settle(tester);
    expect(find.text('Workout complete'), findsOneWidget);
    expect(mic.isOn, isFalse, reason: 'the microphone must stop');
    expect(find.text('+10 points, 40 to Mover'), findsOneWidget);
    await shot(tester, '07_summary');

    final sessions = await db.select(db.workoutSessions).get();
    expect(sessions.single.status, SessionStatus.completed);
    final logs = await db.select(db.setLogs).get();
    expect(logs, hasLength(10));
    expect(logs.every((l) => l.durationSeconds == 40), isTrue);
    expect(
      sounds.played,
      containsAllInOrder([TimerSound.tick, TimerSound.beep, TimerSound.end]),
    );
    expect(coach.said, contains('Rest'));
    // The beeps count the last seconds, so the coach does not.
    expect(coach.said, isNot(contains('Three')));

    await tap(tester, find.text('View history'));
    expect(find.text('This week'), findsOneWidget);
    await shot(tester, '08_history');
    await tester.scrollUntilVisible(
      find.text('Your muscles'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('10 points'), findsOneWidget);
    await shot(tester, '30_rank');

    // Asking more of oneself does not undo a week that is already done.
    final now = tester.binding.clock.now();
    final monday = DateTime(now.year, now.month, now.day + 1 - now.weekday);
    final next = DateTime(monday.year, monday.month, monday.day + 7);
    var usual = 0;
    final seen = <int>[];
    Future<void> change() async {
      final profiles = getIt<ProfileService>();
      final profile = (await profiles.load())!;
      usual = profile.daysPerWeek;
      for (final by in [1, -1]) {
        await profiles.save(profile.copyWith(daysPerWeek: usual + by));
        final planned = await profiles.plannedDays();
        seen.addAll([planned(DateTime(2010)), planned(monday), planned(next)]);
      }
    }

    unawaited(change());
    for (var i = 0; i < 5 && seen.length < 6; i++) {
      await settle(tester);
    }
    expect(seen, [usual, usual, usual + 1, usual, usual - 1, usual - 1]);
    await close(tester);
  });

  testWidgets('reps by voice, then an interrupted workout resumes in place',
      (tester) async {
    await launch(tester);
    await tap(tester, find.text('Follow a plan'));
    await shot(tester, '09_plans');
    await tap(tester, find.text('Full Body Starter'));
    await tap(tester, find.text('Start workout'));
    await tester.pump(const Duration(seconds: 11));
    await tester.pump(const Duration(milliseconds: 300));
    await shot(tester, '10_reps');

    mic.hear(VoiceCommand.done);
    await settle(tester);
    final logged = (await db.select(db.setLogs).get()).single;
    expect(logged.exerciseId, 'ex-pushup-0001');
    expect(logged.setIndex, 0);
    expect(logged.reps, isNotNull);

    // Interrupted: the workout screen goes away without stopping, and the
    // app opens again on Today.
    appRouter.go('/');
    await settle(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const FitVoiceApp());
    appRouter.go('/');
    await settle(tester);
    expect(find.text('Next: Push-up, set 2'), findsOneWidget);
    await shot(tester, '11_resume');

    await tap(tester, find.text('Continue workout'));
    await tester.pump(const Duration(seconds: 11));
    await tester.pump(const Duration(milliseconds: 300));
    mic.hear(VoiceCommand.done);
    await settle(tester);
    final logs = await db.select(db.setLogs).get();
    expect(logs.map((l) => l.setIndex), [0, 1]);
    expect({for (final l in logs) l.sessionId}, hasLength(1));
    await close(tester);
  });

  testWidgets('starting a new workout ends the unfinished one',
      (tester) async {
    await launch(tester);
    for (var i = 0; i < 2; i++) {
      await tap(tester, find.text('Plans'));
      await tap(tester, find.text('Full Body Starter'));
      await tap(tester, find.text('Start workout'));
      appRouter.go('/');
      await settle(tester);
    }
    final sessions = await db.select(db.workoutSessions).get();
    expect(
      sessions.map((s) => s.status),
      [SessionStatus.incomplete, SessionStatus.inProgress],
    );
    await close(tester);
  });

  testWidgets('settings change the next workout', (tester) async {
    await launch(tester);
    await tap(tester, find.text('Settings'));
    await shot(tester, '12_settings');
    await tap(tester, find.text('None'));
    await tap(tester, find.text('Today'));
    await tap(tester, find.text('15'));
    // 15 sets of 40 seconds with rest switched off.
    expect(find.text('About 10 minutes'), findsOneWidget);
    await close(tester);
  });

  testWidgets('stop holds, continue carries on, from the beginning restarts',
      (tester) async {
    await launch(tester);
    await tap(tester, find.text('Plans'));
    await tap(tester, find.text('Full Body Starter'));
    await tap(tester, find.text('Start workout'));
    await tester.pump(const Duration(seconds: 11));
    await tester.pump(const Duration(milliseconds: 300));
    mic.hear(VoiceCommand.done);
    await settle(tester);
    // Resting after set 1; stop part-way through.
    await tester.pump(const Duration(seconds: 20));
    mic.hear(VoiceCommand.stop);
    await settle(tester);
    expect(find.text('Paused'), findsWidgets);
    await shot(tester, '13_stopped');
    final open = (await db.select(db.workoutSessions).get()).single;
    expect(open.status, SessionStatus.inProgress, reason: 'stop is not the end');

    // However long it is left, the clock does not move.
    final frozen = _bigNumber(tester);
    await tester.pump(const Duration(minutes: 5));
    expect(_bigNumber(tester), frozen);

    mic.hear(VoiceCommand.resume);
    await settle(tester);
    expect(find.text('Start from the beginning'), findsNothing);
    expect(await db.select(db.setLogs).get(), hasLength(1));

    mic.hear(VoiceCommand.startOver);
    await settle(tester);
    await tester.pump(const Duration(seconds: 11));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Set 1 of 3'), findsOneWidget);
    final sessions = await db.select(db.workoutSessions).get();
    expect(
      sessions.map((s) => s.status),
      [SessionStatus.incomplete, SessionStatus.inProgress],
    );
    expect(await db.select(db.setLogs).get(), hasLength(1));

    mic.hear(VoiceCommand.finish);
    await settle(tester);
    expect(mic.isOn, isFalse);
    final ended = await db.select(db.workoutSessions).get();
    expect(ended.every((s) => s.status == SessionStatus.incomplete), isTrue);
    await close(tester);
  });

  testWidgets('starting over during a timed set does not log that set',
      (tester) async {
    await launch(tester);
    await tap(tester, find.text('10'));
    await tap(tester, find.text('Start workout'));
    await tester.pump(const Duration(seconds: 20));
    mic.hear(VoiceCommand.startOver);
    await settle(tester);
    expect(await db.select(db.setLogs).get(), isEmpty);
    expect(await db.select(db.workoutSessions).get(), hasLength(1));
    await close(tester);
  });

  testWidgets('finish later keeps the workout to resume', (tester) async {
    await launch(tester);
    await tap(tester, find.text('10'));
    await tap(tester, find.text('Start workout'));
    await tester.pump(const Duration(seconds: 55));
    await tester.pump(const Duration(milliseconds: 300));
    await tap(tester, find.text('Stop'));
    await tap(tester, find.text('Finish later'));
    // The card is at the top of Today, above where the list was left.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
    await settle(tester);
    expect(find.text('Continue workout'), findsOneWidget);
    expect(mic.isOn, isFalse);
    await close(tester);
  });

  testWidgets('a workout can be started by saying its name', (tester) async {
    await launch(tester);
    ear.answer = 'start the fatty liver workout';
    await tap(tester, find.text('Tell me'));
    await settle(tester);
    expect(coach.said, contains('Starting Fatty Liver: Gentle Start.'));
    final session = (await db.select(db.workoutSessions).get()).single;
    expect(session.planId, 'plan-liver-0001');
    await close(tester);
  });

  testWidgets('changing the profile changes the plan', (tester) async {
    await launch(tester);
    unawaited(
      getIt<ProfileService>().save(
        const UserProfile(
          birthYear: 1990,
          heightCm: 165,
          weightKg: 60,
          sex: Sex.female,
        ),
      ),
    );
    await settle(tester);
    await settle(tester);
    Future<Set<String>> exercises() async => {
          for (final i in await db.select(db.planItems).get())
            if (i.planId == ProfileService.planId && !i.deleted) i.exerciseId,
        };
    final before = await exercises();
    expect(before, contains('ex-squat-0001'));

    await tap(tester, find.text('Settings'));
    await tap(tester, find.text('My profile'));
    await shot(tester, '14_profile');
    await tap(tester, find.text('Knee pain or arthritis'));
    await tap(tester, find.text('Save and update my plan'));
    final after = await exercises();
    expect(after, isNot(contains('ex-squat-0001')));
    await tap(tester, find.text('Today'));
    await tap(tester, find.text('See today’s workout'));
    await shot(tester, '15_my_plan');
    await close(tester);
  });

  testWidgets('counts steps all day, notices a walk, and fills the to-do list',
      (tester) async {
    await launch(tester);
    final now = tester.binding.clock.now();
    final morning = DateTime(now.year, now.month, now.day);
    // Only minutes that have already happened can be read.
    final lead = now.difference(morning).inMinutes;
    final length = lead < 20 ? lead : 20;
    steps.minutes = [
      for (var i = 0; i < 25; i++)
        (at: morning.subtract(Duration(minutes: 60 - i)), steps: 110),
      for (var i = 0; i < length; i++)
        (at: morning.add(Duration(minutes: i)), steps: 110),
    ];
    await tap(tester, find.text('Count my steps all day'));
    await settle(tester);
    expect(steps.recording, isTrue);
    expect(find.textContaining('of 7,000 steps'), findsOneWidget);
    await shot(tester, '16_today_panel');

    await tap(tester, find.byTooltip('Add a to-do'));
    await tester.enterText(find.byType(TextField), 'Drink water');
    await tap(tester, find.text('Add'));
    await tap(tester, find.text('Drink water'));
    final todo = (await db.select(db.todos).get()).single;
    expect(todo.doneOn, StepAnalysis.dayKey(tester.binding.clock.now()));

    await tap(tester, find.text('Progress'));
    await settle(tester);
    expect(find.textContaining('noticed automatically'), findsWidgets);
    expect(find.text('25 minutes, about 1.9 km'), findsOneWidget);
    await shot(tester, '17_progress');
    await close(tester);
  });

  testWidgets('a walk started by voice is tracked, paused and saved',
      (tester) async {
    await launch(tester);
    ear.answer = 'track my walk';
    await tap(tester, find.text('Tell me'));
    await settle(tester);
    expect(find.text('Walking'), findsOneWidget);
    steps.live.add(1000);
    await settle(tester);
    await tester.pump(const Duration(minutes: 12));
    steps.live.add(2200);
    await settle(tester);
    await shot(tester, '18_walk');
    expect(find.textContaining('1200 steps'), findsOneWidget);

    mic.hear(VoiceCommand.stop);
    await settle(tester);
    expect(find.text('Paused'), findsOneWidget);
    await tester.pump(const Duration(minutes: 30));
    mic.hear(VoiceCommand.finish);
    await settle(tester);
    final walk = (await db.select(db.walks).get()).single;
    expect(walk.steps, 1200);
    expect(walk.seconds, closeTo(12 * 60, 10));
    expect(walk.isAutomatic, isFalse);
    // Saving runs before the page closes, so give the close its own settle.
    await settle(tester);
    expect(find.text('Paused'), findsNothing);
    expect(mic.isOn, isFalse);
    await close(tester);
  });

  testWidgets('a workout ended early is in history, and in its day',
      (tester) async {
    await launch(tester);
    await tap(tester, find.byTooltip('Add a to-do'));
    await tester.enterText(find.byType(TextField), 'Stretch');
    await tap(tester, find.text('Add'));
    await tap(tester, find.text('Stretch'));
    await tap(tester, find.text('+ Glass'));
    await tap(tester, find.text('Plans'));
    await tap(tester, find.text('Full Body Starter'));
    await tap(tester, find.text('Start workout'));
    await tester.pump(const Duration(seconds: 11));
    await tester.pump(const Duration(milliseconds: 300));
    mic.hear(VoiceCommand.done);
    await settle(tester);
    mic.hear(VoiceCommand.finish);
    await settle(tester);
    await tap(tester, find.text('View history'));
    await tap(tester, find.text('Full Body Starter'));
    expect(find.text('Push-up'), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    expect(find.textContaining('1 set, ended early'), findsOneWidget);

    final now = tester.binding.clock.now();
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    await tester.fling(
      find.byType(ListView).last,
      const Offset(0, 4000),
      5000,
    );
    await settle(tester);
    await tap(tester, find.text(names[now.weekday - 1]));
    expect(find.text('Full Body Starter'), findsOneWidget);
    expect(find.text('0.25 litres of water'), findsOneWidget);
    expect(find.text('Stretch'), findsOneWidget);
    await shot(tester, '19_day');
    await close(tester);
  });

  testWidgets('back goes to Today, then needs a second press to close',
      (tester) async {
    final closed = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemNavigator.pop') closed.add(call.method);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await launch(tester);
    await tap(tester, find.text('Settings'));
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Today so far'), findsOneWidget);
    expect(closed, isEmpty);

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('Press back again to close FitVoice'), findsOneWidget);
    expect(closed, isEmpty);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(closed, hasLength(1));

    // In a workout, back asks instead of leaving.
    await tap(tester, find.text('10'));
    await tap(tester, find.text('Start workout'));
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Stop workout?'), findsOneWidget);
    await tap(tester, find.text('Keep going'));
    expect(closed, hasLength(1));
    await close(tester);
  });

  testWidgets('food, water and habits are kept for the day', (tester) async {
    await launch(tester);
    ear.answer = 'I drank two glasses of water';
    await tap(tester, find.text('Tell me'));
    await settle(tester);
    expect(find.textContaining('0.5 litres of'), findsOneWidget);
    await tap(tester, find.text('Food and habits'));
    await tap(tester, find.text('No sugary drinks'));
    await tap(tester, find.text('Bottle, 500 ml'));
    await tester.enterText(find.byType(TextField), 'Rice and fish curry');
    await tap(tester, find.byTooltip('Add'));
    await shot(tester, '20_food');
    final diary = await db.select(db.diaryEntries).get();
    expect(
      {for (final e in diary) (e.kind, e.amount, e.note)},
      {
        ('water', 500, ''),
        ('habit', 0, 'no_sugary_drinks'),
        ('meal', 0, 'Rice and fish curry'),
      },
    );
    expect(diary.where((e) => e.kind == 'water'), hasLength(2));
    await close(tester);
  });

  testWidgets('teaching a voice goes through every phrase', (tester) async {
    await launch(tester);
    final folder = Directory.systemTemp.createTempSync();
    addTearDown(() => folder.deleteSync(recursive: true));
    getIt<VoiceProfileStore>().folder = folder;
    await tap(tester, find.text('Settings'));
    await tap(tester, find.text('Teach my voice'));
    expect(find.text('“${taughtPhrases.first.say}”'), findsOneWidget);
    mic.attempt(1);
    await settle(tester);
    await shot(tester, '21_teach');
    for (final phrase in taughtPhrases) {
      expect(find.text('“${phrase.say}”'), findsOneWidget);
      mic.attempt(3);
      await settle(tester);
    }
    // The profile is written to a real file, which takes its own time.
    for (var i = 0; i < 10 && find.text('Now try it').evaluate().isEmpty; i++) {
      await settle(tester);
    }
    expect(find.text('Now try it'), findsOneWidget);
    mic.hear(VoiceCommand.pause);
    await settle(tester);
    expect(find.text('Heard: pause'), findsOneWidget);
    await tap(tester, find.text('Done'));
    expect(find.text('FitVoice knows your voice'), findsOneWidget);
    expect(File('${folder.path}/voice_profile.bin').existsSync(), isTrue);
    expect(mic.isOn, isFalse);
    await close(tester);
  });

  testWidgets('GPS draws and measures a walk', (tester) async {
    await launch(tester);
    await tap(tester, find.text('Track walk'));
    await tap(tester, find.text('Track my route with GPS'));
    await tap(tester, find.text('Turn on'));
    expect(find.text('Route on. Tap to stop'), findsOneWidget);
    final start = tester.binding.clock.now();
    for (var i = 0; i <= 60; i++) {
      // The signal comes and goes; the line must not break.
      if (i % 7 == 3) gps.fixes.addError(StateError('no signal'));
      // North for 450 m, then east.
      gps.fixes.add(
        (
          lat: 10 + (i < 30 ? i : 30) * 15 / 111195,
          lng: 76 + (i < 30 ? 0 : i - 30) * 15 / 109500,
          accuracy: 6,
          at: start.add(Duration(seconds: i * 10)),
        ),
      );
    }
    await settle(tester);
    await tester.pump(const Duration(minutes: 10));
    expect(find.textContaining('0.90 km'), findsOneWidget);
    await shot(tester, '22_route');
    await tap(tester, find.text('Finish'));
    final walk = (await db.select(db.walks).get()).single;
    expect(walk.metres, closeTo(900, 5));
    await tap(tester, find.text('Progress'));
    await tap(tester, find.textContaining('0.90 km'));
    expect(find.textContaining('for each kilometre'), findsOneWidget);
    await shot(tester, '23_walk_detail');
    await close(tester);
  });

  testWidgets('heart rate and sleep are kept with the day', (tester) async {
    final now = tester.binding.clock.now();
    final woke = DateTime(now.year, now.month, now.day);
    await launch(tester);
    unawaited(
      getIt<WorkoutPreferencesStore>()
          .update((p) => p.copyWith(trackSleep: true)),
    );
    await settle(tester);
    steps.nights = [
      (from: woke.subtract(const Duration(hours: 7, minutes: 30)), to: woke),
    ];
    unawaited(getIt<ActivityService>().refresh());
    await settle(tester);
    expect(find.text('Slept 7 h 30 min'), findsOneWidget);

    await tap(tester, find.text('Check my heart rate'));
    await tap(tester, find.text('Start'));
    for (var i = 0; i < 23 * 30; i++) {
      final t = i / 30;
      pulse.out.add(
        (
          at: Duration(microseconds: (t * 1e6).round()),
          brightness: 120 + sin(2 * pi * 72 / 60 * t),
          finger: true,
        ),
      );
    }
    await settle(tester);
    expect(find.text('72 beats a minute'), findsOneWidget);
    await shot(tester, '24_pulse');
    await close(tester);
  });

  testWidgets('Kegels: found by search, with details, in a plan of their own',
      (tester) async {
    await launch(tester);
    appRouter.go('/plans/exercises');
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'kegel');
    await settle(tester);
    expect(find.text('Quick Kegels'), findsOneWidget);
    await shot(tester, '25_library');
    await tap(tester, find.text('Kegel Hold'));
    expect(find.text('Why do it'), findsOneWidget);
    expect(find.textContaining('3 seconds'), findsWidgets);
    await shot(tester, '26_exercise');
    await tester.tapAt(const Offset(20, 20));
    await settle(tester);
    appRouter.go('/plans/view?planId=plan-mompouch-0001');
    await settle(tester);
    await tester.scrollUntilVisible(find.text('Good to know'), 200);
    expect(find.textContaining('cannot promise'), findsOneWidget);
    await shot(tester, '27_plan_details');
    await close(tester);
  });

  testWidgets('a morning and an evening workout show on Today',
      (tester) async {
    await launch(tester);
    await tester.runAsync(
      () => getIt<WorkoutPreferencesStore>().update(
        (p) => p.copyWith(
          times: const [
            WorkoutTime(
              minute: 420,
              days: {1, 2, 3, 4, 5, 6, 7},
              planId: 'plan-stretch-0001',
            ),
            WorkoutTime(
              minute: 1080,
              days: {1, 2, 3, 4, 5, 6, 7},
              planId: 'plan-core-0001',
            ),
          ],
        ),
      ),
    );
    await settle(tester);
    expect(find.text('Today’s workouts'), findsOneWidget);
    expect(find.text('Morning, 7:00 AM'), findsOneWidget);
    await shot(tester, '28_times_today');
    await tap(tester, find.text('Core Builder'));
    expect(find.text('Start workout'), findsOneWidget);
    appRouter.go('/settings');
    await settle(tester);
    await tester.scrollUntilVisible(find.text('Another time'), 300);
    await shot(tester, '29_times_settings');
    await close(tester);
  });

  testWidgets('my plan and other workouts share one card on Today',
      (tester) async {
    await launch(tester);
    unawaited(
      getIt<ProfileService>().save(
        const UserProfile(birthYear: 1990, heightCm: 170, weightKg: 70),
      ),
    );
    await settle(tester);
    await settle(tester);
    const everyDay = {1, 2, 3, 4, 5, 6, 7};
    Future<void> plan(List<WorkoutTime> times) async {
      await tester.runAsync(
        () => getIt<WorkoutPreferencesStore>()
            .update((p) => p.copyWith(times: times)),
      );
      await settle(tester);
    }

    // Only the own plan: its card says when.
    await plan(const [WorkoutTime(minute: 420, days: everyDay)]);
    expect(find.text('My plan'), findsOneWidget);
    expect(find.text('Today: Morning, 7:00 AM'), findsOneWidget);
    expect(find.text('Today’s workouts'), findsNothing);
    await shot(tester, '43_my_plan_today');

    // With another one: a single list, the own plan in it once.
    const core =
        WorkoutTime(minute: 1080, days: everyDay, planId: 'plan-core-0001');
    await plan(const [WorkoutTime(minute: 420, days: everyDay), core]);
    expect(find.text('Today’s workouts'), findsOneWidget);
    expect(find.text('My plan'), findsOneWidget);
    expect(find.text('Core Builder'), findsOneWidget);
    expect(find.text('See today’s workout'), findsNothing);
    await shot(tester, '44_shared_today');

    // No time for the own plan today: still there to open.
    await plan(const [core]);
    await tap(tester, find.text('My plan'));
    expect(find.text('Start workout'), findsOneWidget);
    await close(tester);
  });

  testWidgets('the question at opening stays away once closed', (tester) async {
    await launch(tester);
    await tester.runAsync(
      () => getIt<WorkoutPreferencesStore>()
          .update((p) => p.copyWith(askOnOpen: true)),
    );
    Future<void> comeBack() async {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump(const Duration(minutes: 2));
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await settle(tester);
    }

    await comeBack();
    expect(find.text('What would you like to do?'), findsOneWidget);
    await shot(tester, '31_ask');
    await tap(tester, find.text('Not today'));
    expect(find.text('What would you like to do?'), findsNothing);
    final said = coach.said.length;

    await comeBack();
    expect(find.text('What would you like to do?'), findsNothing);
    expect(coach.said, hasLength(said));

    // Asked for, it still comes.
    await tap(tester, find.text('Tell me'));
    expect(find.text('What would you like to do?'), findsOneWidget);
    await close(tester);
  });

  testWidgets('favourites: a heart, then one tap from Today', (tester) async {
    await launch(tester);
    appRouter.go('/plans');
    await settle(tester);
    await tap(
      tester,
      find.byTooltip('Add Back-Friendly Core to favourites'),
    );
    appRouter.go('/plans/exercises');
    await settle(tester);
    await tap(tester, find.byTooltip('Add Bodyweight Squat to favourites'));
    await tap(tester, find.byTooltip('Add Calf Raise to favourites'));
    appRouter.go('/');
    await settle(tester);
    await tester.scrollUntilVisible(
      find.text('Start my 2 exercises'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Back-Friendly Core'), findsOneWidget);
    await shot(tester, '32_favourites');
    await tap(tester, find.text('Start my 2 exercises'));
    expect(mic.isOn, isTrue);
    await close(tester);
  });

  testWidgets('a gym changes a ready-made plan', (tester) async {
    await launch(tester);
    appRouter.go('/plans/view?planId=plan-liver-0001');
    await settle(tester);
    await tap(tester, find.text('Change'));
    await tap(tester, find.text('A gym'));
    await shot(tester, '33_equipment');
    await tap(tester, find.text('Done'));
    await tester.scrollUntilVisible(find.text('Machine Chest Press'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('Instead of Wall Push-up'), findsOneWidget);
    await shot(tester, '34_fitted');
    await close(tester);
  });

  testWidgets('easier days: lighter, no jumping, and over by themselves',
      (tester) async {
    await launch(tester);
    const jumping = 'plan-fatloss-hard-0001';
    final loader = getIt<WorkoutSessionLoader>();
    Future<List<ActiveExercise>> workout() async {
      List<ActiveExercise>? out;
      unawaited(loader.loadPlanExercises(jumping).then((v) => out = v));
      for (var i = 0; i < 5 && out == null; i++) {
        await settle(tester);
      }
      return out!;
    }

    bool hard(ActiveExercise e) => exerciseTraits[e.exerciseId]!
        .traits
        .contains(ExerciseTrait.impact);

    final usual = await workout();
    expect(usual.any(hard), isTrue);
    unawaited(getIt<ProfileService>().easierFor(3));
    await settle(tester);
    final easier = await workout();
    expect(easier.any(hard), isFalse);
    expect(easier, hasLength(usual.length));
    int sets(List<ActiveExercise> l) => l.fold(0, (s, e) => s + e.sets);
    expect(sets(easier), lessThan(sets(usual)));

    expect(find.textContaining('Easier workouts until'), findsOneWidget);
    await tap(tester, find.text('Change'));
    await shot(tester, '36_easier');
    await tester.tapAt(const Offset(20, 20));
    await tester.pump(const Duration(days: 3));
    expect(sets(await workout()), sets(usual));
    await close(tester);
  });

  testWidgets('a period app hands over its dates, after a yes', (tester) async {
    await launch(tester);
    final start = tester.binding.clock.now().subtract(const Duration(days: 28));
    final link = 'fitvoice://open/period?start='
        '${start.toIso8601String().substring(0, 10)}&cycle=28&length=5';
    appRouter.go(link);
    await settle(tester);
    await shot(tester, '37_period_link');
    await tap(tester, find.text('Use them'));
    PeriodCalendar? kept;
    unawaited(
      getIt<PeriodStore>().watch().first.then((v) => kept = v),
    );
    await settle(tester);
    expect(kept!.days, 28);
    expect(kept!.likelyOn(tester.binding.clock.now()), isTrue);
    await close(tester);
  });

  testWidgets('there is always time to change exercise', (tester) async {
    await launch(tester);
    final loader = getIt<WorkoutSessionLoader>();
    List<ActiveExercise>? found;
    unawaited(
      loader.loadPlanExercises('plan-liver-0001').then((v) => found = v),
    );
    for (var i = 0; i < 5 && found == null; i++) {
      await settle(tester);
    }
    expect(found!.first.restSeconds, 0, reason: 'a warm-up');
    expect(found!.every((e) => e.restAfter! >= 15), isTrue);
    final script = getIt<SessionScriptCompiler>().compile([
      for (final e in found!)
        ExercisePrescription(
          exerciseName: e.name,
          scheme: e.scheme,
          sets: e.sets,
          workSeconds: e.workSeconds,
          reps: e.targetReps,
          restSeconds: e.restSeconds,
          restAfter: e.restAfter,
        ),
    ]).segments;
    for (var i = 0; i + 1 < script.length; i++) {
      if (script[i].type == SegmentType.work) {
        expect(script[i + 1].type, SegmentType.rest);
      }
    }
    await close(tester);
  });

  testWidgets('settings can scroll away and back to the animation style',
      (tester) async {
    await launch(tester);
    await tap(tester, find.text('Settings'));
    await tap(tester, find.text('Realistic'));
    final list = find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .last;
    // The list is lazy: what scrolls out is built again when it comes back.
    for (final dy in const <double>[-1500, -1500, -1500, 1500, 1500, 1500, 1500, -1200]) {
      await tester.drag(list, Offset(0, dy));
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.scrollUntilVisible(find.text('Realistic'), 300, scrollable: list);
    await tap(tester, find.text('Simple'));
    expect(
      (await getIt<WorkoutPreferencesStore>().load()).figure,
      FigureStyle.lines,
    );
    await close(tester);
  });

  testWidgets('pregnant: no workout until the doctor said yes, then a plan '
      'that keeps to the list', (tester) async {
    await launch(tester);
    unawaited(
      getIt<ProfileService>().save(
        const UserProfile(
          birthYear: 1994,
          heightCm: 165,
          weightKg: 70,
          sex: Sex.female,
          level: FitnessLevel.advanced,
          goals: {FitnessGoal.weightLoss, FitnessGoal.strength},
          conditions: {HealthCondition.pregnancy},
        ),
      ),
    );
    await settle(tester);
    await settle(tester);
    expect(find.text('You told us you are pregnant.'), findsOneWidget);
    expect(find.text('Anything to avoid?'), findsOneWidget);
    await shot(tester, '40_doctor_first');

    Future<List<String>> itemsOf(String plan) async => [
          for (final i in await db.select(db.planItems).get())
            if (i.planId == plan && !i.deleted) i.exerciseId,
        ];
    expect(await itemsOf(ProfileService.planId), isEmpty);

    // A quick workout shows the doctor card instead of starting.
    await tap(tester, find.text('10'));
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('You told us you are pregnant.'),
      ),
      findsOneWidget,
    );
    expect(await itemsOf(QuickWorkoutService.planId), isEmpty);
    await tester.tapAt(const Offset(20, 20));
    await settle(tester);

    await tester.scrollUntilVisible(
      find.text('My doctor said yes'),
      -300,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .last,
    );
    await tap(tester, find.text('My doctor said yes'));
    expect(find.text('Regular painful contractions'), findsOneWidget);
    await shot(tester, '41_doctor_yes');
    await tap(tester, find.text('My doctor or midwife said I can exercise'));
    await settle(tester);
    expect(find.text('My plan'), findsOneWidget);
    Future<void> see(Finder finder) => tester.scrollUntilVisible(
          finder,
          200,
          scrollable: find
              .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              )
              .last,
        );
    await see(find.textContaining('not a time to lose weight'));
    await see(find.textContaining('Nothing lying on your back'));
    await see(find.text('Stop and get help at once'));
    expect(find.text('Calf pain or swelling'), findsOneWidget);
    await shot(tester, '42_pregnancy_plan');

    final profile = UserProfile.decode(
      await db.settingsDao.getValue(ProfileKeys.profile),
    )!;
    expect(profile.cleared, {HealthCondition.pregnancy});
    final plan = await itemsOf(ProfileService.planId);
    expect(plan, isNotEmpty);
    expect(ExerciseSafety.pregnancyMoves, containsAll(plan.toSet()));

    // Now quick workouts start, from the list only.
    appRouter.go('/');
    await settle(tester);
    await tap(tester, find.text('15'));
    expect(find.text('15-minute workout'), findsOneWidget);
    final quick = await itemsOf(QuickWorkoutService.planId);
    expect(quick, isNotEmpty);
    expect(ExerciseSafety.pregnancyMoves, containsAll(quick.toSet()));
    await close(tester);
  });

  testWidgets('unticking a condition takes its clearance with it',
      (tester) async {
    await launch(tester);
    unawaited(
      getIt<ProfileService>().save(
        const UserProfile(
          birthYear: 1990,
          heightCm: 170,
          weightKg: 70,
          conditions: {HealthCondition.postpartum},
          cleared: {HealthCondition.postpartum},
        ),
      ),
    );
    await settle(tester);
    await settle(tester);
    expect(find.text('My plan'), findsOneWidget);

    await tap(tester, find.text('Settings'));
    await tap(tester, find.text('My profile'));
    final box = find.widgetWithText(
      CheckboxListTile,
      'My doctor or midwife said I can exercise',
    );
    expect(tester.widget<CheckboxListTile>(box).value, isTrue);
    await tap(tester, find.text('Gave birth recently'));
    expect(box, findsNothing);
    await tap(tester, find.text('Gave birth recently'));
    // Ticked again, it waits for the doctor again.
    expect(tester.widget<CheckboxListTile>(box).value, isFalse);
    await tap(tester, find.text('Save and update my plan'));
    await settle(tester);
    final saved = UserProfile.decode(
      await db.settingsDao.getValue(ProfileKeys.profile),
    )!;
    expect(saved.conditions, {HealthCondition.postpartum});
    expect(saved.cleared, isEmpty);
    expect(find.text('Saved. See your doctor before starting a plan.'),
        findsOneWidget);

    await tap(tester, find.text('Today'));
    expect(find.text('You told us you gave birth recently.'), findsOneWidget);
    expect(find.text('See After Birth: First Weeks'), findsOneWidget);
    expect(find.textContaining('After a caesarean or a difficult birth'),
        findsOneWidget);
    await tap(tester, find.text('Change my health answers'));
    expect(find.text('Gave birth recently'), findsOneWidget);
    await close(tester);
  });
}

String _bigNumber(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .firstWhere((t) => t.style?.fontSize == 200)
    .data!;
