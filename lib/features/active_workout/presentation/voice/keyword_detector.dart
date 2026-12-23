import 'dart:math';
import 'dart:typed_data';

import 'voice_command.dart';
import 'voice_engine.dart' as sherpa;
import 'voice_features.dart';
import 'voice_profile.dart';

/// Where the model files are on disk.
class VoiceModelPaths {
  const VoiceModelPaths(this.folder);

  static const files = [
    'encoder.onnx',
    'decoder.onnx',
    'joiner.onnx',
    'tokens.txt',
    'keywords.txt',
    'speaker.onnx',
    'vad.onnx',
  ];

  final String folder;
  String of(String file) => '$folder/$file';
}

sealed class VoiceEvent {
  const VoiceEvent();
}

final class HeardCommand extends VoiceEvent {
  const HeardCommand(this.command, {this.isOwner = true});

  final VoiceCommand command;

  /// False when a voice has been taught and this was somebody else.
  final bool isOwner;
}

/// One attempt at a phrase while teaching.
final class HeardTake extends VoiceEvent {
  const HeardTake({
    required this.phrase,
    required this.takes,
    required this.accepted,
  });

  final int phrase;

  /// Good attempts at this phrase so far.
  final int takes;

  /// False when it did not sound like the attempts before it.
  final bool accepted;
}

/// Listens for the fixed commands in a continuous stream of 16 kHz audio,
/// entirely on the phone. There are no sessions to restart, so nothing
/// flickers, and speech that is not a command is ignored.
///
/// Two listeners work together. A general one knows the English words. Once
/// the user has taught their voice, a second one compares what it hears with
/// how *they* say each phrase; that is what makes other accents work. In
/// tests with Indian speakers it raised recognition from 57% to 97%.
///
/// Call [sherpa.initBindings] first, in the same isolate.
class KeywordDetector {
  /// [tellsVoicesApart] is false on the web, where the engine cannot: every
  /// voice then counts as the owner's.
  KeywordDetector(VoiceModelPaths paths, {this.tellsVoicesApart = true})
      : _speakerModel = paths.of('speaker.onnx'),
        _spotter = sherpa.KeywordSpotter(
          sherpa.KeywordSpotterConfig(
            model: sherpa.OnlineModelConfig(
              transducer: sherpa.OnlineTransducerModelConfig(
                encoder: paths.of('encoder.onnx'),
                decoder: paths.of('decoder.onnx'),
                joiner: paths.of('joiner.onnx'),
              ),
              tokens: paths.of('tokens.txt'),
              numThreads: 1,
              debug: false,
            ),
            keywordsFile: paths.of('keywords.txt'),
          ),
        ),
        _voices = sherpa.VoiceActivityDetector(
          config: sherpa.VadModelConfig(
            sileroVad: sherpa.SileroVadModelConfig(
              model: paths.of('vad.onnx'),
              threshold: .4,
              minSilenceDuration: .3,
              minSpeechDuration: .1,
            ),
            sampleRate: sampleRate,
            numThreads: 1,
            debug: false,
          ),
          bufferSizeInSeconds: 30,
        ) {
    _listenAfresh();
  }

  final bool tellsVoicesApart;

  static const sampleRate = 16000;
  static const takesNeeded = 3;

  /// Same words, same person. Beyond this, wrong commands climb quickly.
  static const _sameWords = .70;

  /// The model hears in steps of this length, and misses a word that falls
  /// badly across two of them. Three listeners, each a third of a step apart,
  /// raised untaught recognition from 61% to 77% in quiet and from 47% to 60%
  /// in noise, with no more false alarms.
  static const _chunk = sampleRate * 32 ~/ 100;
  static const _listeners = 3;

  static const _tooClose = .01;

  /// Attempts at one phrase that differ more than this are asked for again.
  static const _sameAttempt = .90;

  /// How alike two voices must be. .30 stops 9 in 10 strangers, but from
  /// across a room it also stopped 1 in 10 of the owner's own commands.
  static const _sameVoice = .25;

  /// Pausing and carrying on do no harm, so those are let through sooner.
  static const _sameVoiceHarmless = .15;
  static const _harmless = {
    VoiceCommand.pause,
    VoiceCommand.stop,
    VoiceCommand.resume,
    VoiceCommand.rest,
  };

  /// While the coach talks, only the clear voice of the owner counts. At .30
  /// the coach's own words paused the workout now and then for owners who
  /// sound a little like it; at .42 one in 800 phrases did.
  static const _sameVoiceOverCoach = .42;

  static const _shortest = sampleRate ~/ 5;
  static const _longest = sampleRate * 5 ~/ 2;
  static const _pause = sampleRate ~/ 2;
  static const _voiceWindow = sampleRate * 16 ~/ 10;

  /// How long the general listener waits for the personal one to agree.
  static const _patience = sampleRate * 8 ~/ 10;

  final String _speakerModel;
  final sherpa.KeywordSpotter _spotter;
  final sherpa.VoiceActivityDetector _voices;
  List<sherpa.OnlineStream> _streams = const [];
  sherpa.SpeakerEmbeddingExtractor? _speaker;
  Float32List _recent = Float32List(0);

  /// The taught voice, if there is one.
  VoiceProfile? profile;

  /// The phrase being taught, or null when listening for commands.
  int? _teaching;
  final Map<int, List<Float32List>> _takes = {};

  /// The last attempt that was not like the others.
  Float32List? _odd;

  int _lastEnd = -_pause;
  VoiceCommand? _waiting;
  int _waited = 0;
  int _sincePersonal = _patience;

  /// The coach is talking, out of the same phone.
  bool _coach = false;

  /// Tells the detector when the coach starts and stops talking. It goes on
  /// listening, but only for the owner, and only for pause and stop.
  void coachSpeaks(bool speaking) {
    if (speaking == _coach) return;
    _coach = speaking;
    // What the coach just said is not talk before a command.
    if (!speaking) _lastEnd = -_pause;
  }

  static const _overCoach = {VoiceCommand.pause, VoiceCommand.stop};

  bool _counts(VoiceCommand command, Float32List piece) => _coach
      ? _overCoach.contains(command) &&
          tellsVoicesApart &&
          profile != null &&
          _isOwner(piece, profile!, _sameVoiceOverCoach)
      : true;

  void teach(int? phrase) {
    _teaching = phrase;
    _odd = null;
    reset();
  }

  List<VoiceEvent> feed(Float32List samples) {
    _remember(samples);
    final events = <VoiceEvent>[];
    _sincePersonal += samples.length;
    _voices.acceptWaveform(samples);

    if (_teaching == null) {
      final general = _general(samples);
      if (general != null) {
        if (_coach) {
          // Said over the coach, so there will be no pause around it.
          if (_counts(general, _recent)) events.add(HeardCommand(general));
        } else if (profile == null) {
          events.add(HeardCommand(general));
        } else if (_sincePersonal >= _patience) {
          _waiting ??= general;
        }
      }
    }

    while (!_voices.isEmpty()) {
      final segment = _voices.front();
      final piece = segment.samples;
      _voices.pop();
      // Words that follow each other closely are talk, not a command.
      final alone = segment.start - _lastEnd >= _pause;
      _lastEnd = segment.start + piece.length;
      if (_teaching != null) {
        if (_take(piece) case final event?) events.add(event);
      } else if (profile case final profile?) {
        final command =
            alone && piece.length <= _longest
                ? _personal(piece, profile, _waiting) ?? _waiting
                : null;
        if (command != null && _counts(command, piece)) {
          events.add(
            HeardCommand(
              command,
              isOwner: _isOwner(piece, profile, _needed(command)),
            ),
          );
          _sincePersonal = 0;
        }
        _waiting = null;
        _waited = 0;
      }
    }

    // No speech was picked out around it, as can happen in noise. If someone
    // is still talking, it was part of a sentence: wait for the end of it.
    if (_waiting case final command?) {
      _waited += samples.length;
      if (_waited >= _patience && !_voices.isDetected()) {
        events.add(HeardCommand(command, isOwner: _isOwner(_recent, profile!, _needed(command)),),);
        _waiting = null;
        _waited = 0;
      }
    }
    return events;
  }

  VoiceCommand? _general(Float32List samples) {
    VoiceCommand? heard;
    for (final stream in _streams) {
      stream.acceptWaveform(samples: samples, sampleRate: sampleRate);
      while (_spotter.isReady(stream)) {
        _spotter.decode(stream);
        final tag = _spotter.getResult(stream).keyword;
        if (tag.isEmpty) continue;
        heard ??= VoiceCommand.fromTag(tag.replaceAll('@', '').trim());
        break;
      }
    }
    // New streams, not reset(): what reset() leaves behind made the next
    // command in noise noticeably harder to hear. And all of them, or the
    // others would report the same words again.
    if (heard != null) _listenAfresh();
    return heard;
  }

  void _listenAfresh() {
    for (final stream in _streams) {
      stream.free();
    }
    _streams = [
      for (var i = 0; i < _listeners; i++)
        _spotter.createStream()
          ..acceptWaveform(
            samples: Float32List(_chunk * i ~/ _listeners + 1),
            sampleRate: sampleRate,
          ),
    ];
  }

  /// The phrase this sounds like. When two are nearly as close, only the
  /// [general] listener can settle it.
  VoiceCommand? _personal(
    Float32List piece,
    VoiceProfile profile,
    VoiceCommand? general,
  ) {
    if (piece.length < _shortest) return null;
    final shape = SpeechShape.of(piece);
    final scores = <VoiceCommand, double>{};
    for (final MapEntry(:key, :value) in profile.shapes.entries) {
      final command = taughtPhrases[key].command;
      scores[command] = min(scores[command] ?? 9, _closeness(shape, value));
    }
    final ranked = scores.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    final best = ranked.first;
    if (best.value >= _sameWords) return null;
    if (ranked.length > 1 && ranked[1].value - best.value < _tooClose) {
      return ranked.take(2).any((r) => r.key == general) ? general : null;
    }
    return best.key;
  }

  /// The two nearest examples, so one odd attempt cannot decide alone.
  static double _closeness(SpeechShape shape, List<SpeechShape> examples) {
    var first = 9.0, second = 9.0;
    for (final e in examples) {
      final d = shape.distance(e);
      if (d < first) {
        second = first;
        first = d;
      } else if (d < second) {
        second = d;
      }
    }
    return (first + second) / 2;
  }

  static double _needed(VoiceCommand command) =>
      _harmless.contains(command) ? _sameVoiceHarmless : _sameVoice;

  bool _isOwner(Float32List piece, VoiceProfile profile, double needed) {
    final voice = _voiceOf(piece);
    return voice == null || similarity(voice, profile.voice) >= needed;
  }

  HeardTake? _take(Float32List piece) {
    final phrase = _teaching!;
    final takes = _takes[phrase] ??= [];
    if (takes.length >= takesNeeded) return null;
    // A cough or a conversation is not an attempt.
    if (piece.length < _shortest || piece.length > _longest) return null;
    final shape = SpeechShape.of(piece);
    bool alike(Float32List t) =>
        SpeechShape.of(t).distance(shape) < _sameAttempt;
    final accepted = takes.isEmpty || takes.any(alike);
    if (accepted) {
      takes.add(piece);
    } else {
      // Either this attempt or the first was the odd one. If the next is
      // like this one, the first was.
      final odd = _odd;
      if (odd != null && alike(odd)) {
        takes
          ..clear()
          ..addAll([odd, piece]);
        _odd = null;
        return HeardTake(phrase: phrase, takes: takes.length, accepted: true);
      }
      _odd = piece;
    }
    return HeardTake(phrase: phrase, takes: takes.length, accepted: accepted);
  }

  /// Learns from the attempts and forgets the recordings.
  VoiceProfile? finishTeaching() {
    final random = Random(7);
    final shapes = <int, List<SpeechShape>>{};
    final voices = <Float32List>[];
    for (final MapEntry(:key, :value) in _takes.entries) {
      if (value.length < takesNeeded) continue;
      shapes[key] = [
        for (final take in value)
          for (final noise in const [null, 15.0, 8.0])
            SpeechShape.of(
              noise == null ? take : withNoise(take, noise, random),
            ),
        // The phone lies across the room when it matters.
        for (final take in value) ...[
          SpeechShape.of(inRoom(take, random)),
          SpeechShape.of(withNoise(inRoom(take, random), 15, random)),
        ],
      ];
      final joined = Float32List.fromList([for (final t in value) ...t]);
      if (_voiceOf(joined) case final voice?) voices.add(voice);
    }
    _takes.clear();
    if (shapes.isEmpty || (voices.isEmpty && tellsVoicesApart)) return null;
    return VoiceProfile(
      shapes: shapes,
      voice: voices.isEmpty ? Float32List(0) : average(voices),
    );
  }

  /// Forgets half-heard words, e.g. after the coach has spoken.
  void reset() {
    _listenAfresh();
    _voices
      ..reset()
      ..clear();
    _recent = Float32List(0);
    _lastEnd = -_pause;
    _waiting = null;
    _waited = 0;
  }

  void close() {
    for (final stream in _streams) {
      stream.free();
    }
    _spotter.free();
    _voices.free();
    _speaker?.free();
  }

  void _remember(Float32List samples) {
    final joined = Float32List(_recent.length + samples.length)
      ..setAll(0, _recent)
      ..setAll(_recent.length, samples);
    _recent = joined.length <= _voiceWindow
        ? joined
        : Float32List.fromList(
            Float32List.sublistView(joined, joined.length - _voiceWindow),
          );
  }

  Float32List? _voiceOf(Float32List audio) {
    if (!tellsVoicesApart) return null;
    final speaker = _speaker ??= sherpa.SpeakerEmbeddingExtractor(
      config: sherpa.SpeakerEmbeddingExtractorConfig(
        model: _speakerModel,
        numThreads: 1,
        debug: false,
      ),
    );
    final stream = speaker.createStream();
    try {
      stream
        ..acceptWaveform(samples: audio, sampleRate: sampleRate)
        ..inputFinished();
      return speaker.isReady(stream) ? speaker.compute(stream) : null;
    } finally {
      stream.free();
    }
  }

  static double similarity(Float32List a, Float32List b) {
    var dot = 0.0, na = 0.0, nb = 0.0;
    for (var i = 0; i < min(a.length, b.length); i++) {
      dot += a[i] * b[i];
      na += a[i] * a[i];
      nb += b[i] * b[i];
    }
    return na == 0 || nb == 0 ? 0 : dot / sqrt(na * nb);
  }

  /// One voice from several samples of it.
  static Float32List average(List<Float32List> prints) {
    final out = Float32List(prints.first.length);
    for (final p in prints) {
      final length = sqrt(p.fold<double>(0, (sum, v) => sum + v * v));
      if (length == 0) continue;
      for (var i = 0; i < out.length; i++) {
        out[i] += p[i] / length / prints.length;
      }
    }
    return out;
  }
}
