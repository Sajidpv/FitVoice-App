import 'dart:ui' as ui;
// Drives the real app (router, blocs, timer, database) through whole
// workouts. Only the speaker, microphone and clock are replaced.
//
// Screenshots: flutter test --update-goldens test/app/workout_flow_test.dart

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show DatabaseConnection, Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:fitvoice/features/quick_workout/quick_workout_service.dart';
import 'package:fitvoice/features/favourites/favourites.dart';
import 'package:fitvoice/features/profile/presentation/equipment_picker.dart';
import 'package:fitvoice/features/exercise_motion/exercise_sheet.dart';
import 'package:fitvoice/features/exercise_motion/motion_view.dart';
import 'package:fitvoice/features/exercise_motion/motions.dart';
import 'package:fitvoice/core/catalog/exercise_traits.dart';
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
import 'package:fitvoice/features/active_workout/presentation/voice/workout_cue_planner.dart';
import 'package:fitvoice/features/activity/data/location_source.dart';
import 'package:fitvoice/features/activity/data/pulse_camera.dart';
import 'package:fitvoice/features/activity/data/step_source.dart';
import 'package:fitvoice/features/activity/domain/step_analysis.dart';
import 'package:fitvoice/features/assistant/assistant_ear.dart';
import 'package:fitvoice/features/profile/domain/user_profile.dart';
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

  Future<void> launch(WidgetTester tester, {bool onboarded = true}) async {
    tester.view.physicalSize = _size;
    tester.view.devicePixelRatio = _ratio;
    addTearDown(tester.view.reset);
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

    _t0 = tester.binding.clock.now();
    tester.view.padding = const FakeViewPadding(top: 108, bottom: 48);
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
      ..registerSingleton<ClockService>(_TestClock(() => DateTime(2026, 12, 23, 7, 5).add(tester.binding.clock.now().difference(_t0))))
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


  // Tests draw shadows as black boxes unless told otherwise.
  void shadows(bool on) => debugDisableShadows = !on;
  final out = Platform.environment['BANNER_OUT']!;
  Future<void> grab(WidgetTester tester, String name) async {
    shadows(true);
    for (final o in tester.allRenderObjects) {
      o.markNeedsPaint();
    }
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(FitVoiceApp), matchesGoldenFile('$out/$name.png'));
    shadows(false);
  }

  /// Streams run on the fake clock, so waiting inside runAsync would hang.
  Future<void> quietly(WidgetTester tester, Future<void> Function() work) async {
    var done = false;
    unawaited(work().then((_) => done = true));
    for (var i = 0; i < 60 && !done; i++) {
      await settle(tester);
    }
    expect(done, isTrue);
  }

  Future<void> person(WidgetTester tester, Sex sex, {int weeks = 0}) async {
    await quietly(tester, () async {
      await db.settingsDao.setValue('user.profile', UserProfile(sex: sex, birthYear: 1994, heightCm: 168, weightKg: 64, level: FitnessLevel.intermediate, minutes: 30, workday: Workday.sitting, goals: const {FitnessGoal.strength}).encode());
      await getIt<WorkoutPreferencesStore>().update((p) => p.copyWith(voiceTaught: true, equipment: {'dumbbell', 'kettlebell'}, askOnOpen: false));
      final now = getIt<ClockService>().now();
      var n = 0;
      await db.batch((b) {
      for (var w = 0; w < weeks; w++) {
        for (final d in [0, 2, 4]) {
        if ((w * 7 + d) % 17 == 5) continue;
        final at = DateTime(now.year, now.month, now.day - 7 * w - d - 1, 7, 10);
        final id = 's${n++}';
        b.insert(db.workoutSessions, WorkoutSessionsCompanion.insert(id: id, planId: const Value('plan-strength-0001'), startedAt: at, endedAt: Value(at.add(Duration(minutes: 27 + (w * 5 + d) % 9))), status: SessionStatus.completed, updatedAt: at));
        var k = 0;
        for (final (ex, sets, kg) in [('ex-goblet-0001', 4, 16.0), ('ex-row-0001', 3, 12.0), ('ex-floorpress-0001', 3, 14.0), ('ex-press-0001', 2, 9.0), ('ex-plank-0001', 3, 0.0), ('ex-rdl-0001', 2, 18.0)]) {
          for (var i = 0; i < sets; i++) {
            b.insert(db.setLogs, SetLogsCompanion.insert(id: '$id-${k++}', sessionId: id, exerciseId: ex, setIndex: i, reps: Value(kg == 0 ? null : 10), weight: Value(kg == 0 ? null : kg - (w ~/ 3)), durationSeconds: Value(kg == 0 ? 40 : null), completedAt: at.add(Duration(minutes: k)), updatedAt: at));
          }
        }
        }
      }
      });
    });
    await settle(tester);
  }

  testWidgets('screens', (tester) async {
    await launch(tester);
    await person(tester, Sex.male, weeks: 15);
    await quietly(tester, () async {
      await getIt<FavouriteStore>().toggleExercise('ex-kbgoblet-0001');
      await getIt<FavouriteStore>().toggleExercise('ex-pushup-0001');
      await getIt<FavouriteStore>().togglePlan('plan-deskbreak-0001');
      await getIt<WorkoutPreferencesStore>().update((p) => p.copyWith(times: const [WorkoutTime(minute: 420, days: {1, 2, 3, 4, 5, 6, 7}, planId: 'plan-strength-0001'), WorkoutTime(minute: 960, days: {1, 2, 3, 4, 5, 6, 7}, planId: 'plan-deskbreak-0001')]));
    });
    await settle(tester);
    await grab(tester, 'today');
    appRouter.go('/history');
    await settle(tester);
    await tester.scrollUntilVisible(find.text('Your rank'), 150, scrollable: find.byType(Scrollable).first);
    await tester.drag(find.byType(ListView).last, const Offset(0, -270));
    await settle(tester);
    await grab(tester, 'rank');
    for (var i = 0; i < 40 && find.text('Muscles you trained').hitTestable().evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView).last, const Offset(0, -250));
      await settle(tester);
    }
    await grab(tester, 'progress');
    appRouter.go('/plans');
    await settle(tester);
    await grab(tester, 'plans');
    appRouter.go('/plans/view?planId=plan-strength-0001');
    await settle(tester);
    await tester.drag(find.byType(ListView).last, const Offset(0, -455));
    await settle(tester);
    await grab(tester, 'plan');
    unawaited(showExerciseSheet(tester.element(find.byType(ListView).last), 'ex-kbgoblet-0001', 'Kettlebell Goblet Squat'));
    await settle(tester);
    await grab(tester, 'exercise');
    Navigator.of(tester.element(find.text('Why do it'))).pop();
    await settle(tester);
    unawaited(showEquipmentSheet(tester.element(find.byType(ListView).last)));
    await settle(tester);
    await grab(tester, 'equipment');
    await close(tester);
  });

  for (final (sex, _, tag) in [(Sex.female, 'plan-kettlebell-0001', 'w'), (Sex.male, 'plan-fullbody-0001', 'm')]) {
    testWidgets('work $tag', (tester) async {
      await launch(tester);
      await person(tester, sex);
      await quietly(tester, () => getIt<QuickWorkoutService>().createFrom(sex == Sex.female ? ['ex-kbgoblet-0001', 'ex-kbswing-0001', 'ex-bandrow-0001'] : ['ex-pushup-0001', 'ex-row-0001', 'ex-squat-0001'], 'x'));
      appRouter.go('/workout?planId=quick-workout');
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 4200));
      await grab(tester, '${tag}_ready');
      await tester.pump(const Duration(milliseconds: 13400));
      for (var i = 0; i < 200 && find.textContaining('Set 1 of').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(milliseconds: 15600));
      await grab(tester, '${tag}_work');
      mic.hear(VoiceCommand.pause);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 1));
      await grab(tester, '${tag}_paused');
      mic.hear(VoiceCommand.resume);
      for (var i = 0; i < 400; i++) { await tester.pump(const Duration(milliseconds: 100)); if (find.textContaining('Rest').evaluate().isNotEmpty) break; }
      await tester.pump(const Duration(milliseconds: 4200));
      await grab(tester, '${tag}_rest');
      await close(tester);
    });
  }

  testWidgets('film', (tester) async {
    await launch(tester);
    await person(tester, Sex.female, weeks: 15);
    var n = 0;
    Future<void> film(String scene, double seconds) async {
      shadows(true);
      for (var i = 0; i < seconds * 30; i++) {
        await tester.pump(Duration(microseconds: 33333 + (i % 3 == 0 ? 1 : 0)));
        await expectLater(find.byType(FitVoiceApp), matchesGoldenFile('$out/film/${scene}_${(n++).toString().padLeft(4, '0')}.png'));
      }
      n = 0;
      shadows(false);
    }

    await quietly(tester, () => getIt<QuickWorkoutService>().createFrom(['ex-kbgoblet-0001', 'ex-kbswing-0001'], 'x'));
    appRouter.go('/workout?planId=quick-workout');
    await settle(tester);
    for (var i = 0; i < 200 && find.text('2').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await film('a', 5.5);
    await tester.pump(const Duration(seconds: 9));
    await film('b', 1.5);
    mic.hear(VoiceCommand.pause);
    await film('c', 2.2);
    mic.hear(VoiceCommand.resume);
    await film('d', 2.5);
    for (var i = 0; i < 400 && find.text('4').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await film('e', 6.5);
    unawaited(getIt<SttService>().stopListening());
    appRouter.go('/history');
    await settle(tester);
    await tester.scrollUntilVisible(find.text('Your rank'), 150, scrollable: find.byType(Scrollable).first);
    await tester.drag(find.byType(ListView).last, const Offset(0, -270));
    await settle(tester);
    await tester.tap(find.byTooltip('Play from the start'));
    await film('f', 4.5);
    await close(tester);
  });

  for (final (dir, size, ratio) in const [('tablet', Size(1920, 1080), 1.5), ('ipad', Size(2064, 2752), 2.0)]) {
    testWidgets(dir, (tester) async {
      _size = size;
      _ratio = ratio;
      await launch(tester);
      tester.view.padding = FakeViewPadding.zero;
      await person(tester, Sex.female, weeks: 15);
      await quietly(tester, () async {
        await getIt<FavouriteStore>().toggleExercise('ex-kbgoblet-0001');
        await getIt<FavouriteStore>().togglePlan('plan-deskbreak-0001');
      });
      await grab(tester, '$dir/1-today');
      appRouter.go('/plans/view?planId=plan-strength-0001');
      await settle(tester);
      await tester.drag(find.byType(ListView).last, Offset(0, dir == 'tablet' ? -520 : -200));
      await settle(tester);
      await grab(tester, '$dir/3-plan');
      appRouter.go('/history');
      await settle(tester);
      await tester.scrollUntilVisible(find.text('Your rank'), 150, scrollable: find.byType(Scrollable).first);
      await tester.drag(find.byType(ListView).last, Offset(0, dir == 'tablet' ? -330 : -200));
      await settle(tester);
      await grab(tester, '$dir/4-rank');
      await quietly(tester, () => getIt<QuickWorkoutService>().createFrom(['ex-kbgoblet-0001', 'ex-kbswing-0001'], 'x'));
      appRouter.go('/workout?planId=quick-workout');
      await settle(tester);
      for (var i = 0; i < 200 && find.textContaining('Set 1 of').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(milliseconds: 15600));
      await grab(tester, '$dir/2-workout');
      await close(tester);
      _size = const Size(1080, 2340);
      _ratio = 3;
    });
  }

  testWidgets('figures', (tester) async {
    for (final (id, woman, box) in const [
      ('ex-kbgoblet-0001', true, Size(900, 1200)), ('ex-kbswing-0001', true, Size(1200, 1200)), ('ex-pushup-0001', false, Size(1500, 900)),
      ('ex-barbellrow-0001', false, Size(1100, 1200)), ('ex-boxing-0001', true, Size(900, 1200)), ('ex-latpulldown-0001', false, Size(1100, 1400)),
      ('ex-sitstand-0001', true, Size(1100, 1200)), ('ex-benchpress-0001', false, Size(1500, 1100)), ('ex-lunge-0001', false, Size(1200, 1200)), ('ex-necktilt-0001', true, Size(900, 1200)), ('ex-bike-0001', true, Size(1100, 1200)), ('ex-deadlift-0001', false, Size(1100, 1200)),
    ]) {
      final m = exerciseMotions[id]!;
      const n = 48;
      await tester.runAsync(() async {
        for (var i = 0; i < n; i++) {
          final r = ui.PictureRecorder();
          MotionPainter(m, const Color(0xFF14191F), AlwaysStoppedAnimation(i / n), style: FigureStyle.human, woman: woman, muscles: exerciseTraits[id]!.muscles).paint(Canvas(r), box);
          final im = await r.endRecording().toImage(box.width.toInt(), box.height.toInt());
          final d = await im.toByteData(format: ui.ImageByteFormat.png);
          File('$out/fig/${id.split('-')[1]}_${i.toString().padLeft(2, '0')}.png')..createSync(recursive: true)..writeAsBytesSync(d!.buffer.asUint8List());
          im.dispose();
        }
      });
    }
  });
}

late DateTime _t0;
Size _size = const Size(1080, 2340);
double _ratio = 3;

