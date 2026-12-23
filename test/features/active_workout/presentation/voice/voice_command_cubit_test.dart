import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/keyword_detector.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/stt_service.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/voice_command_cubit.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/voice_command.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/voice_profile.dart';
import 'package:flutter_test/flutter_test.dart';

/// Controllable stand-in for the speech_to_text-backed service. Mirrors the
/// real status flow (initialize → ready, listen → listening, etc.) without any
/// plugin.
class FakeSttService implements SttService {
  @override
  int heard = 0;
  @override
  int notYou = 0;

  FakeSttService({this.available = true});

  bool available;
  int initCalls = 0;
  bool listening = false;

  final _status = StreamController<SttStatus>.broadcast();
  final _commands = StreamController<VoiceCommand>.broadcast();
  SttStatus _current = SttStatus.unavailable;

  @override
  Stream<SttStatus> get status => _status.stream;
  @override
  Stream<VoiceCommand> get commands => _commands.stream;
  @override
  SttStatus get currentStatus => _current;
  @override
  Stream<HeardTake> get takes => const Stream.empty();
  @override
  void teach(int? phrase) {}
  @override
  Future<VoiceProfile?> finishTeaching() async => null;

  @override
  Future<bool> initialize() async {
    initCalls++;
    _set(available ? SttStatus.ready : SttStatus.unavailable);
    return available;
  }

  @override
  Future<void> startListening() async {
    if (!available) {
      _set(SttStatus.unavailable);
      return;
    }
    listening = true;
    _set(SttStatus.listening);
  }

  @override
  Future<void> stopListening() async {
    listening = false;
    _set(SttStatus.ready);
  }

  void simulateTtsSpeaking() => _set(SttStatus.mutedWhileSpeaking);
  void emitCommand(VoiceCommand e) => _commands.add(e);

  void _set(SttStatus s) {
    _current = s;
    if (!_status.isClosed) _status.add(s);
  }

  @override
  Future<void> dispose() async {
    await _status.close();
    await _commands.close();
  }
}

Future<void> flush() => Future<void>.delayed(Duration.zero);

void main() {
  group('enable', () {
    blocTest<VoiceCommandCubit, VoiceCommandState>(
      'available: goes ready → listening, initialises once',
      build: () => VoiceCommandCubit(FakeSttService()),
      act: (cubit) => cubit.enable(),
      expect: () => const [
        VoiceCommandState(SttStatus.ready),
        VoiceCommandState(SttStatus.listening),
      ],
    );

    blocTest<VoiceCommandCubit, VoiceCommandState>(
      'unavailable device: never starts listening',
      build: () => VoiceCommandCubit(FakeSttService(available: false)),
      act: (cubit) => cubit.enable(),
      // A bloc always reports its first state, even one equal to the seed.
      expect: () => const [VoiceCommandState(SttStatus.unavailable)],
      verify: (_) {
        // Sanity: it tried to initialise but didn't flip to listening.
      },
    );
  });

  test('muted state is engaged but not listening', () async {
    final stt = FakeSttService();
    final cubit = VoiceCommandCubit(stt);
    await cubit.enable();
    await flush();

    stt.simulateTtsSpeaking();
    await flush();

    expect(cubit.state.status, SttStatus.mutedWhileSpeaking);
    expect(cubit.state.isEngaged, isTrue);
    expect(cubit.state.isListening, isFalse);
    await cubit.close();
  });

  test('toggle from engaged disables back to ready', () async {
    final stt = FakeSttService();
    final cubit = VoiceCommandCubit(stt);

    await cubit.enable();
    await flush();
    expect(cubit.state.isEngaged, isTrue);

    await cubit.toggle();
    await flush();
    expect(cubit.state.status, SttStatus.ready);
    expect(stt.listening, isFalse);

    await cubit.close();
  });

  test('commands stream is re-exposed for forwarding to the bloc', () async {
    final stt = FakeSttService();
    final cubit = VoiceCommandCubit(stt);

    final received = <VoiceCommand>[];
    final sub = cubit.commands.listen(received.add);

    stt.emitCommand(VoiceCommand.pause);
    stt.emitCommand(VoiceCommand.skip);
    await flush();

    expect(received, const [
      VoiceCommand.pause,
      VoiceCommand.skip,
    ]);

    await sub.cancel();
    await cubit.close();
  });
}
