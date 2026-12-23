// Runs the real speech models on recorded (synthetic) voices.
@TestOn('linux')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fitvoice/features/active_workout/presentation/voice/keyword_detector.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/voice_command.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/voice_profile.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/voice_worker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

String? _libraryFolder() {
  final config = jsonDecode(
    File('.dart_tool/package_config.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  for (final p in (config['packages'] as List).cast<Map<String, dynamic>>()) {
    if (p['name'] == 'sherpa_onnx_linux') {
      return Uri.parse('${p['rootUri']}/linux/x64').toFilePath();
    }
  }
  return null;
}

void main() {
  late KeywordDetector detector;

  setUpAll(() => sherpa.initBindings(_libraryFolder()));
  setUp(() => detector = KeywordDetector(const VoiceModelPaths('assets/voice')));
  tearDown(() => detector.close());

  Float32List load(String name) => VoiceWorker.pcmToFloat(
        Uint8List.sublistView(
          File('test/fixtures/voice/$name.wav').readAsBytesSync(),
          44,
        ),
      );

  List<VoiceEvent> play(Float32List audio) => [
        for (var i = 0; i < audio.length; i += 1600)
          ...detector.feed(
            Float32List.sublistView(
              audio,
              i,
              i + 1600 > audio.length ? audio.length : i + 1600,
            ),
          ),
      ];

  List<HeardCommand> hear(String name) =>
      play(load(name)).whereType<HeardCommand>().toList();

  group('before teaching', () {
    test('hears commands one after another in a single stream', () {
      expect(hear('owner_words').map((h) => h.command), const [
        VoiceCommand.pause,
        VoiceCommand.resume,
        VoiceCommand.skip,
        VoiceCommand.done,
        VoiceCommand.startOver,
        VoiceCommand.finish,
      ]);
    });

    test('hears commands through background noise', () {
      const said = [
        VoiceCommand.resume,
        VoiceCommand.skip,
        VoiceCommand.startOver,
      ];
      final heard = [for (final h in hear('owner_noise')) h.command];
      expect(heard.length, greaterThanOrEqualTo(2));
      expect(said.where(heard.contains), heard, reason: 'none mistaken');
    });

    test('knows every phrase the app tells people to say', () {
      final lines = File('assets/voice/keywords.txt').readAsLinesSync();
      final known = {
        for (final line in lines.where((l) => l.trim().isNotEmpty))
          (
            line.split(' :').first.replaceAll(' ', '').replaceAll('▁', ' ')
                .trim().toLowerCase(),
            line.split('@').last.trim(),
          ),
      };
      for (final c in VoiceCommand.values) {
        expect(known, contains((c.say, c.name)));
      }
    });

    test('hears the suggested phrases from an untaught Indian voice', () {
      expect(
        [for (final h in hear('suggested')) h.command],
        [VoiceCommand.pause, VoiceCommand.stop, VoiceCommand.skip],
      );
    });

    test('ignores ordinary conversation', () {
      expect(hear('chatter'), isEmpty);
    });
  });

  // An Indian speaker the general listener understands poorly.
  group('after teaching', () {
    final everything = [for (final p in taughtPhrases.take(13)) p.command];
    late VoiceProfile profile;

    /// Goes through the phrases the way the screen does. The file has four
    /// attempts at each, 3.2 seconds apart, in case one is refused.
    VoiceProfile teach() {
      const slot = 51200, attempts = 4;
      final audio = load('teach');
      // Phrases added since the recording was made are not in it.
      final recorded = audio.length ~/ (attempts * slot);
      for (var phrase = 0; phrase < recorded; phrase++) {
        detector.teach(phrase);
        var takes = 0;
        for (var a = 0;
            a < attempts && takes < KeywordDetector.takesNeeded;
            a++) {
          final at = (phrase * attempts + a) * slot;
          for (final e in play(Float32List.sublistView(audio, at, at + slot))) {
            takes = (e as HeardTake).takes;
          }
        }
        expect(
          takes,
          KeywordDetector.takesNeeded,
          reason: taughtPhrases[phrase].say,
        );
      }
      final learnt = detector.finishTeaching()!;
      detector.teach(null);
      return learnt;
    }

    setUp(() {
      final before = hear('taught_words').length;
      expect(before, lessThan(everything.length), reason: 'worth teaching');
      detector.reset();
      // Through storage and back, as the app does it.
      profile = VoiceProfile.decode(teach().encode())!;
      detector.profile = profile;
    });

    /// Commands heard, checked to be in the order they were said. Some may
    /// be missed, but none may be mistaken for something else.
    int understood(String name, {int mistakes = 0}) {
      final heard = [
        for (final h in hear(name))
          if (h.isOwner) h.command,
      ];
      var from = 0;
      for (final h in heard) {
        final at = everything.indexOf(h, from);
        if (at < 0) {
          mistakes--;
          expect(mistakes, greaterThanOrEqualTo(0), reason: '$heard');
          continue;
        }
        from = at + 1;
      }
      return heard.length;
    }

    test('understands almost every phrase from that speaker', () {
      expect(understood('taught_words'), greaterThanOrEqualTo(11));
    });

    test('in steady noise it still hears most', () {
      expect(understood('taught_noise', mistakes: 1), greaterThanOrEqualTo(8));
    });

    test('ignores somebody else saying the same words', () {
      final heard = hear('taught_stranger');
      // Pausing and carrying on do no harm, so there it is less strict.
      const harmless = {
        VoiceCommand.pause,
        VoiceCommand.stop,
        VoiceCommand.resume,
      };
      expect(
        heard.where((h) => h.isOwner && !harmless.contains(h.command)),
        hasLength(lessThanOrEqualTo(1)),
      );
    });

    test('ignores that speaker talking about other things', () {
      expect(hear('taught_talk'), isEmpty);
    });

    test('hears pause and stop while the coach talks, and nothing else', () {
      detector.coachSpeaks(true);
      final heard = [for (final h in hear('taught_words')) h.command];
      expect(heard.toSet(), {VoiceCommand.pause, VoiceCommand.stop});
      // The coach is somebody else, whatever is said.
      detector.reset();
      expect(hear('taught_stranger'), isEmpty);
    });

    test('a damaged file is treated as no profile', () {
      final bytes = profile.encode();
      expect(VoiceProfile.decode(Uint8List.sublistView(bytes, 0, 200)), isNull);
      expect(VoiceProfile.decode(Uint8List(0)), isNull);
    });
  });
}
