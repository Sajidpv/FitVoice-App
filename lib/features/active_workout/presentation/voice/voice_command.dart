/// Everything the user can say during a workout.
///
/// The phrases themselves live in assets/voice/keywords.txt, tagged with
/// these names. [say] is the phrase that was recognised most reliably when
/// they were measured, so it is the one the app suggests.
enum VoiceCommand {
  pause('hold on'),
  stop('stop workout'),

  /// Also "restart": carry on from where it stopped.
  resume('continue'),

  /// Back to the first set.
  startOver('from the beginning'),
  next('next exercise'),
  skip('skip this'),
  done('set done'),
  finish('finish workout'),
  closeApp('close the app'),

  /// More rest while resting; a short one in the middle of a set.
  rest('take a rest');

  const VoiceCommand(this.say);

  /// The phrase heard most reliably before a voice is taught. With Indian
  /// speakers "pause" was heard 25% of the time and "hold on" 93%.

  final String say;

  /// What it does, for telling the user it was heard.
  String get label => switch (this) {
        pause => 'pause',
        stop => 'stop',
        resume => 'continue',
        startOver => 'from the beginning',
        next => 'next exercise',
        skip => 'skip',
        done => 'set done',
        finish => 'finish workout',
        closeApp => 'close the app',
        rest => 'rest',
      };

  static VoiceCommand? fromTag(String tag) => values.asNameMap()[tag];
}

/// The phrases a user teaches, in order. Several can mean the same.
const taughtPhrases = <({String say, VoiceCommand command})>[
  (say: 'pause', command: VoiceCommand.pause),
  (say: 'stop', command: VoiceCommand.stop),
  // Longer, so they are understood in noise where the short ones are not.
  (say: 'hold on', command: VoiceCommand.pause),
  (say: 'stop workout', command: VoiceCommand.stop),
  (say: 'continue', command: VoiceCommand.resume),
  (say: 'restart', command: VoiceCommand.resume),
  (say: 'from the beginning', command: VoiceCommand.startOver),
  (say: 'next exercise', command: VoiceCommand.next),
  (say: 'skip', command: VoiceCommand.skip),
  (say: 'skip this', command: VoiceCommand.skip),
  (say: 'set done', command: VoiceCommand.done),
  (say: 'finish workout', command: VoiceCommand.finish),
  (say: 'close app', command: VoiceCommand.closeApp),
  // New phrases go at the end: a voice taught before keeps its numbers.
  (say: 'take a rest', command: VoiceCommand.rest),
];
