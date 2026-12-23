import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:injectable/injectable.dart';
import 'package:record/record.dart';

import 'keyword_detector.dart';
import 'tts_service.dart';
import 'voice_command.dart';
import 'voice_profile.dart';
import 'voice_profile_store.dart';
import 'voice_worker.dart';

/// Mic lifecycle status surfaced to the UI (via [VoiceCommandCubit]).
enum SttStatus {
  /// Voice control cannot run on this phone, or has not started yet.
  unavailable,

  /// Off, and can be switched on.
  ready,

  /// Listening for commands. Stays this way through silence, noise and
  /// brief microphone interruptions.
  listening,

  /// Ignoring sound while the coach is speaking.
  mutedWhileSpeaking,

  permissionDenied,

  /// The microphone could not be reopened after several tries.
  error,
}

/// Hands-free control during a workout.
abstract class SttService {
  /// One-time setup and permission request. Can be called again.
  Future<bool> initialize();

  Future<void> startListening();
  Future<void> stopListening();

  Stream<VoiceCommand> get commands;

  /// Attempts at the phrase being taught.
  Stream<HeardTake> get takes;

  /// Listens for attempts at a phrase, or for commands again when null.
  void teach(int? phrase);

  /// Learns from the attempts so far. Null if there were not enough.
  Future<VoiceProfile?> finishTeaching();

  /// Since the app was opened: commands understood, and commands left alone
  /// because the voice did not sound like the user's.
  int get heard;
  int get notYou;

  Stream<SttStatus> get status;
  SttStatus get currentStatus;

  Future<void> dispose();
}

/// Keeps one microphone stream open for the whole workout and looks for
/// commands in it on the phone. The phone's own speech service is not used
/// here: it ends every few seconds of silence, which made the mic blink.
@LazySingleton(as: SttService)
class ContinuousSttService implements SttService {
  ContinuousSttService(this._tts, this._profiles) {
    _speakingSub = _tts.speaking.listen(_onSpeakingChanged);
  }

  final TtsService _tts;
  final VoiceProfileStore _profiles;
  final AudioRecorder _recorder = AudioRecorder();

  final _commands = StreamController<VoiceCommand>.broadcast();
  final _takes = StreamController<HeardTake>.broadcast();
  final _statuses = StreamController<SttStatus>.broadcast();

  static const _config = RecordConfig(
    encoder: AudioEncoder.pcm16bits,
    sampleRate: KeywordDetector.sampleRate,
    numChannels: 1,
    // The phone's own noise and echo filters, tuned for a nearby voice.
    noiseSuppress: true,
    echoCancel: true,
    autoGain: true,
    androidConfig: AndroidRecordConfig(
      audioSource: AndroidAudioSource.voiceCommunication,
      // Taking over a Bluetooth headset would drop music to call quality.
      manageBluetooth: false,
    ),
    // Music keeps playing, and a notification sound does not end listening.
    audioInterruption: AudioInterruptionMode.none,
    audioRouteChange: AudioRouteChangeMode.follow,
  );

  /// The end of an utterance still echoes for a moment.
  static const _afterSpeech = Duration(milliseconds: 250);
  static const _stalled = Duration(seconds: 3);
  static const _maxFailures = 5;

  late final StreamSubscription<bool> _speakingSub;
  VoiceWorker? _worker;
  StreamSubscription<VoiceEvent>? _heardSub;
  StreamSubscription<Uint8List>? _audioSub;
  Timer? _unmute;
  Timer? _watchdog;

  bool _wanted = false;
  bool _opening = false;
  bool _muted = false;
  bool _onlyOwner = false;
  bool _taught = false;
  bool _teaching = false;

  @override
  int heard = 0;
  @override
  int notYou = 0;
  int _failures = 0;
  final Stopwatch _sinceAudio = Stopwatch();
  SttStatus _status = SttStatus.unavailable;

  @override
  Stream<VoiceCommand> get commands => _commands.stream;
  @override
  Stream<HeardTake> get takes => _takes.stream;
  @override
  Stream<SttStatus> get status => _statuses.stream;
  @override
  SttStatus get currentStatus => _status;

  @override
  Future<bool> initialize() async {
    try {
      if (!await _recorder.hasPermission()) {
        _emit(SttStatus.permissionDenied);
        return false;
      }
      if (_worker == null) {
        final worker = await VoiceWorker.start();
        _worker = worker;
        _heardSub = worker.heard.stream.listen(_onHeard);
      }
      if (_status != SttStatus.listening) _emit(SttStatus.ready);
      return true;
    } catch (_) {
      _emit(SttStatus.unavailable);
      return false;
    }
  }

  @override
  Future<void> startListening() async {
    final worker = _worker;
    if (worker == null) {
      _emit(SttStatus.unavailable);
      return;
    }
    _wanted = true;
    _failures = 0;
    _onlyOwner = await _profiles.onlyOwner();
    final profile = await _profiles.load();
    _taught = profile != null;
    worker
      ..setProfile(profile)
      ..reset();
    if (!_wanted) return;
    _setMuted(_tts.isSpeaking);
    _worker?.coachSpeaks(_muted && !_deaf);
    _emit(_deaf ? SttStatus.mutedWhileSpeaking : SttStatus.listening);
    _watchdog ??= Timer.periodic(_stalled, (_) => _checkAlive());
    await _open();
  }

  @override
  Future<void> stopListening() async {
    _wanted = false;
    _watchdog?.cancel();
    _watchdog = null;
    _unmute?.cancel();
    await _closeMic();
    if (_worker != null) _emit(SttStatus.ready);
  }

  @override
  void teach(int? phrase) {
    _teaching = phrase != null;
    _worker?.teach(phrase);
  }

  @override
  Future<VoiceProfile?> finishTeaching() async => _worker?.finishTeaching();

  Future<void> _open() async {
    if (_opening || !_wanted) return;
    _opening = true;
    try {
      await _closeMic();
      final audio = await _recorder.startStream(_config);
      if (!_wanted) {
        await _closeMic();
        return;
      }
      _sinceAudio
        ..reset()
        ..start();
      _audioSub = audio.listen(_onAudio, onError: (_) {}, cancelOnError: false);
    } catch (_) {
      // The watchdog tries again.
      _sinceAudio
        ..reset()
        ..start();
    } finally {
      _opening = false;
    }
  }

  Future<void> _closeMic() async {
    await _audioSub?.cancel();
    _audioSub = null;
    try {
      await _recorder.stop();
    } catch (_) {}
  }

  void _onAudio(Uint8List pcm) {
    _sinceAudio.reset();
    _failures = 0;
    if (!_deaf) _worker?.feed(pcm);
  }

  /// Another app or a phone call can take the microphone. Reopen quietly and
  /// only tell the user once it clearly is not coming back.
  void _checkAlive() {
    if (!_wanted || _opening || _sinceAudio.elapsed < _stalled) return;
    if (++_failures > _maxFailures) {
      _wanted = false;
      _watchdog?.cancel();
      _watchdog = null;
      unawaited(_closeMic());
      _emit(SttStatus.error);
      return;
    }
    unawaited(_open());
  }

  /// A taught voice can be told from the coach's, so the phone goes on
  /// listening for "pause" and "stop" while the coach talks.
  bool get _deaf => _muted && (kIsWeb || !_taught || _teaching);

  void _onHeard(VoiceEvent event) {
    if (!_wanted || _deaf) return;
    switch (event) {
      case HeardTake():
        _takes.add(event);
      case HeardCommand(:final command, :final isOwner):
        if (isOwner || !_onlyOwner) {
          heard++;
          _commands.add(command);
        } else {
          notYou++;
        }
    }
  }

  void _onSpeakingChanged(bool speaking) {
    _unmute?.cancel();
    if (speaking) {
      _setMuted(true);
      if (!_deaf) {
        _worker?.coachSpeaks(true);
      } else if (_wanted) {
        _emit(SttStatus.mutedWhileSpeaking);
      }
      return;
    }
    _unmute = Timer(_afterSpeech, () {
      // Nothing was missed, so nothing half-heard has to be forgotten.
      if (_deaf) _worker?.reset();
      _worker?.coachSpeaks(false);
      _setMuted(false);
      if (_wanted) _emit(SttStatus.listening);
    });
  }

  void _setMuted(bool value) => _muted = value;

  void _emit(SttStatus status) {
    if (status == _status && status != SttStatus.unavailable) return;
    _status = status;
    if (!_statuses.isClosed) _statuses.add(status);
  }

  @override
  @disposeMethod
  Future<void> dispose() async {
    await stopListening();
    await _speakingSub.cancel();
    await _heardSub?.cancel();
    _worker?.dispose();
    await _recorder.dispose();
    await _commands.close();
    await _takes.close();
    await _statuses.close();
  }
}
