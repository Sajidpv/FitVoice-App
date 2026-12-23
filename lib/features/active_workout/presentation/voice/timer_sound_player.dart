import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/settings/workout_preferences.dart';
import '../../../../core/settings/workout_preferences_store.dart';
import '../bloc/timer_state.dart';
import 'tick_planner.dart';
import 'tts_service.dart';

/// Plays the ticks and beeps of a running timer.
abstract class TimerSoundPlayer {
  /// Loads the sounds and the user's choices. Call when a timer starts.
  Future<void> prepare();
  void follow(TimerState state);
  Future<void> stop();
}

@LazySingleton(as: TimerSoundPlayer)
class DeviceTimerSoundPlayer implements TimerSoundPlayer {
  DeviceTimerSoundPlayer(this._preferences, this._tts);

  final WorkoutPreferencesStore _preferences;
  final TtsService _tts;
  final _planner = TickPlanner();
  final _players = <TimerSound, AudioPlayer>{};
  Future<void>? _loaded;
  TimerSounds _mode = TimerSounds.off;
  double _volume = 1;

  /// So that the coach stays clear above it.
  static const _behindTheCoach = .3;

  /// Music and the microphone carry on underneath.
  static final _context = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.media,
      audioFocus: AndroidAudioFocus.none,
    ),
    iOS: AudioContextIOS(
      category: AVAudioSessionCategory.playAndRecord,
      options: const {
        AVAudioSessionOptions.mixWithOthers,
        AVAudioSessionOptions.defaultToSpeaker,
        AVAudioSessionOptions.allowBluetooth,
      },
    ),
  );

  @override
  Future<void> prepare() async {
    final p = await _preferences.load();
    _mode = p.timerSounds;
    _volume = p.coachVolume;
    if (_mode == TimerSounds.off) return;
    try {
      // The workout never waits long for its sounds.
      await (_loaded ??= _load()).timeout(const Duration(seconds: 2));
    } catch (_) {
      // Silent, or late; the timer itself goes on.
      if (_players.isEmpty) _loaded = null;
    }
  }

  Future<void> _load() async {
    for (final sound in TimerSound.values) {
      final player = AudioPlayer(playerId: 'timer-${sound.name}');
      await player.setAudioContext(_context);
      await player.setPlayerMode(PlayerMode.lowLatency);
      await player.setReleaseMode(ReleaseMode.stop);
      final path = 'sounds/${sound.name}.wav';
      // The website's files carry a hash in their names, which only the
      // bundle can look up.
      await player.setSource(
        kIsWeb
            ? BytesSource(
                (await rootBundle.load('assets/$path')).buffer.asUint8List(),
                mimeType: 'audio/wav',
              )
            : AssetSource(path),
      );
      _players[sound] = player;
    }
  }

  @override
  void follow(TimerState state) {
    final sound = _planner.next(state, _mode);
    if (state is TimerRunPaused || state is TimerRunStopped) {
      unawaited(stop());
    }
    if (sound != null) unawaited(_play(sound));
  }

  Future<void> _play(TimerSound sound) async {
    final player = _players[sound];
    if (player == null) return;
    try {
      // Skipping ahead must not leave the old rhythm running.
      for (final MapEntry(:key, :value) in _players.entries) {
        if (key != sound && value.state == PlayerState.playing) {
          unawaited(value.stop());
        }
      }
      await player.stop();
      await player.setVolume(
        _tts.isSpeaking ? _volume * _behindTheCoach : _volume,
      );
      await player.resume();
    } catch (_) {
      // e.g. a browser that wants a tap first.
    }
  }

  @override
  Future<void> stop() async {
    for (final player in _players.values) {
      try {
        await player.stop();
      } catch (_) {}
    }
  }
}
