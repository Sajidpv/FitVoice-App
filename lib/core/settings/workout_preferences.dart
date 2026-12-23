import 'dart:convert';

import 'package:equatable/equatable.dart';

/// What the spoken coach says during a workout.
enum CoachMode { full, countdown, off }

/// When the timer can be heard.
enum TimerSounds { always, lastTen, off }

/// What a workout reminder sounds like.
enum ReminderSound { chime, phone, silent }

/// A time the user likes to work out, on some days of the week, and what to
/// do then. With notifications on it is also a reminder.
class WorkoutTime extends Equatable {
  const WorkoutTime({required this.minute, required this.days, this.planId});

  factory WorkoutTime.fromJson(Map<String, dynamic> json) => WorkoutTime(
        minute: json['minute'] as int,
        days: {...(json['days'] as List).cast<int>()},
        planId: json['planId'] as String?,
      );

  /// After midnight.
  final int minute;

  /// 1 is Monday.
  final Set<int> days;

  /// Null means the user's own plan.
  final String? planId;

  /// "Morning", for lists and notifications.
  String get partOfDay => switch (minute ~/ 60) {
        < 4 => 'Night',
        < 12 => 'Morning',
        < 17 => 'Afternoon',
        < 21 => 'Evening',
        _ => 'Night',
      };

  Map<String, Object?> toJson() =>
      {'minute': minute, 'days': [...days], 'planId': planId};

  @override
  List<Object?> get props => [minute, days, planId];
}

/// How the person in the exercise animations is drawn.
enum FigureStyle { lines, human }

/// How rest between sets is run, whatever the plan prescribes.
enum RestMode { planned, short, off }

/// Choices that apply to every workout. Stored as one JSON setting.
class WorkoutPreferences {
  const WorkoutPreferences({
    this.coach = CoachMode.full,
    this.coachVolume = 1,
    this.timerSounds = TimerSounds.always,
    this.figure,
    this.rest = RestMode.planned,
    this.betweenSeconds = 15,
    this.voiceControl = true,
    this.onlyMyVoice = false,
    this.voiceTaught = false,
    this.askOnOpen = true,
    this.closedOn,
    this.easierUntil,
    this.times = const [],
    this.reminderSound = ReminderSound.chime,
    this.countSteps = false,
    this.stepGoal = 7000,
    this.waterGoal,
    this.trackRoute = false,
    this.trackSleep = false,
    this.countReps = false,
    this.equipment = const {},
    this.hiddenExercises = const {},
  });

  factory WorkoutPreferences.decode(String? raw) {
    if (raw == null) return const WorkoutPreferences();
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      Set<String> strings(String key) =>
          {...?(json[key] as List?)?.cast<String>()};
      return WorkoutPreferences(
        coach: CoachMode.values.byName(json['coach'] as String),
        coachVolume: (json['coachVolume'] as num).toDouble(),
        rest: RestMode.values.byName(json['rest'] as String),
        voiceControl: json['voiceControl'] as bool,
        // Added after the first release, so older settings lack them.
        betweenSeconds: json['betweenSeconds'] as int? ?? 15,
        timerSounds: TimerSounds.values.asNameMap()[json['timerSounds']] ??
            TimerSounds.always,
        figure: FigureStyle.values.asNameMap()[json['figure']],
        onlyMyVoice: json['onlyMyVoice'] as bool? ?? false,
        voiceTaught: json['voiceTaught'] as bool? ?? false,
        askOnOpen: json['askOnOpen'] as bool? ?? true,
        closedOn: json['closedOn'] as String?,
        easierUntil: DateTime.tryParse(json['easierUntil'] as String? ?? ''),
        times: _times(json),
        reminderSound:
            ReminderSound.values.asNameMap()[json['reminderSound']] ??
                ReminderSound.chime,
        countSteps: json['countSteps'] as bool? ?? false,
        stepGoal: json['stepGoal'] as int? ?? 7000,
        waterGoal: json['waterGoal'] as int?,
        trackRoute: json['trackRoute'] as bool? ?? false,
        trackSleep: json['trackSleep'] as bool? ?? false,
        countReps: json['countReps'] as bool? ?? false,
        equipment: strings('equipment'),
        hiddenExercises: strings('hiddenExercises'),
      );
    } catch (_) {
      return const WorkoutPreferences(); // unreadable: start from defaults
    }
  }

  /// Before 0.4.2 there was one time for all days.
  static List<WorkoutTime> _times(Map<String, dynamic> json) {
    final times = json['times'] as List?;
    if (times != null) {
      return [
        for (final t in times) WorkoutTime.fromJson(t as Map<String, dynamic>),
      ];
    }
    final days = {...?(json['reminderDays'] as List?)?.cast<int>()};
    return [
      if (days.isNotEmpty)
        WorkoutTime(
          minute: json['reminderMinute'] as int? ?? 18 * 60,
          days: days,
        ),
    ];
  }

  final CoachMode coach;

  /// 0 to 1, separate from the phone's media volume so music stays audible.
  /// Also for the timer's ticks.
  final double coachVolume;
  final TimerSounds timerSounds;

  /// Null until somebody chooses. See [figureFor].
  final FigureStyle? figure;

  /// What was chosen; otherwise a realistic person when the profile says
  /// woman or man, and the simple figure when it does not.
  FigureStyle figureFor({required bool sexKnown}) =>
      figure ?? (sexKnown ? FigureStyle.human : FigureStyle.lines);

  final RestMode rest;

  /// The least there is between two exercises, unless rests are off.
  final int betweenSeconds;
  final bool voiceControl;

  /// Ignore commands from voices other than the learnt one.
  final bool onlyMyVoice;

  /// The user has taught the app how they say the commands.
  final bool voiceTaught;

  /// Ask what to start, and listen for the answer, when the app opens.
  final bool askOnOpen;

  /// The day on which the question at opening was last closed.
  final String? closedOn;

  /// The last day of lighter workouts, or null.
  final DateTime? easierUntil;

  bool easierOn(DateTime now) {
    final last = easierUntil;
    return last != null &&
        now.isBefore(DateTime(last.year, last.month, last.day + 1));
  }

  /// When the user likes to work out, earliest first.
  final List<WorkoutTime> times;
  final ReminderSound reminderSound;

  static const maxTimes = 6;

  /// Today's, for the Today screen.
  List<WorkoutTime> timesOn(int weekday) =>
      [for (final t in times) if (t.days.contains(weekday)) t];

  /// Count steps all day, also while the app is closed.
  final bool countSteps;
  final int stepGoal;

  /// Millilitres a day, or null to go by the profile.
  final int? waterGoal;

  /// Use GPS during tracked walks and runs.
  final bool trackRoute;
  final bool trackSleep;

  /// Count reps from the phone's movement.
  final bool countReps;

  /// Equipment the user owns. Bodyweight is always available.
  final Set<String> equipment;

  /// Exercise ids left out of every workout.
  final Set<String> hiddenExercises;

  int restSeconds(int planned) => switch (rest) {
        RestMode.planned => planned,
        RestMode.short => (planned / 2).ceil(),
        RestMode.off => 0,
      };

  WorkoutPreferences copyWith({
    CoachMode? coach,
    double? coachVolume,
    TimerSounds? timerSounds,
    FigureStyle? figure,
    RestMode? rest,
    int? betweenSeconds,
    bool? voiceControl,
    bool? onlyMyVoice,
    bool? voiceTaught,
    bool? askOnOpen,
    String? closedOn,
    DateTime? Function()? easierUntil,
    List<WorkoutTime>? times,
    ReminderSound? reminderSound,
    bool? countSteps,
    int? stepGoal,
    int? waterGoal,
    bool? trackRoute,
    bool? trackSleep,
    bool? countReps,
    Set<String>? equipment,
    Set<String>? hiddenExercises,
  }) =>
      WorkoutPreferences(
        coach: coach ?? this.coach,
        coachVolume: coachVolume ?? this.coachVolume,
        timerSounds: timerSounds ?? this.timerSounds,
        figure: figure ?? this.figure,
        rest: rest ?? this.rest,
        betweenSeconds: betweenSeconds ?? this.betweenSeconds,
        voiceControl: voiceControl ?? this.voiceControl,
        onlyMyVoice: onlyMyVoice ?? this.onlyMyVoice,
        voiceTaught: voiceTaught ?? this.voiceTaught,
        askOnOpen: askOnOpen ?? this.askOnOpen,
        closedOn: closedOn ?? this.closedOn,
        easierUntil: easierUntil == null ? this.easierUntil : easierUntil(),
        times: times == null
            ? this.times
            : ([...times]..sort((a, b) => a.minute.compareTo(b.minute))),
        reminderSound: reminderSound ?? this.reminderSound,
        countSteps: countSteps ?? this.countSteps,
        stepGoal: stepGoal ?? this.stepGoal,
        waterGoal: waterGoal ?? this.waterGoal,
        trackRoute: trackRoute ?? this.trackRoute,
        trackSleep: trackSleep ?? this.trackSleep,
        countReps: countReps ?? this.countReps,
        equipment: equipment ?? this.equipment,
        hiddenExercises: hiddenExercises ?? this.hiddenExercises,
      );

  String encode() => jsonEncode({
        'coach': coach.name,
        'coachVolume': coachVolume,
        'timerSounds': timerSounds.name,
        'figure': figure?.name,
        'rest': rest.name,
        'betweenSeconds': betweenSeconds,
        'voiceControl': voiceControl,
        'onlyMyVoice': onlyMyVoice,
        'voiceTaught': voiceTaught,
        'askOnOpen': askOnOpen,
        'closedOn': closedOn,
        'easierUntil': easierUntil?.toIso8601String(),
        'times': [for (final t in times) t.toJson()],
        'reminderSound': reminderSound.name,
        'countSteps': countSteps,
        'stepGoal': stepGoal,
        'waterGoal': waterGoal,
        'trackRoute': trackRoute,
        'trackSleep': trackSleep,
        'countReps': countReps,
        'equipment': [...equipment],
        'hiddenExercises': [...hiddenExercises],
      });
}
