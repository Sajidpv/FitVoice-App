import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import 'stt_service.dart';
import 'voice_command.dart';

/// Mic state for the active-workout UI (TDD §6). Thin wrapper over
/// [SttStatus] with the booleans a view actually binds to.
class VoiceCommandState extends Equatable {
  const VoiceCommandState(this.status);

  final SttStatus status;

  /// Mic is live and hearing commands.
  bool get isListening => status == SttStatus.listening;

  /// Mic is intentionally deaf while TTS speaks (half-duplex) — still
  /// "engaged" from the user's perspective.
  bool get isMutedWhileSpeaking => status == SttStatus.mutedWhileSpeaking;

  /// Engaged (listening or transiently muted) vs. off.
  bool get isEngaged => isListening || isMutedWhileSpeaking;

  bool get isAvailable => status != SttStatus.unavailable;
  bool get needsPermission => status == SttStatus.permissionDenied;
  bool get hasError => status == SttStatus.error;

  @override
  List<Object?> get props => [status];
}

/// Exposes voice control to the screen (TDD §6/§8). Owns the mic lifecycle and
/// publishes its status as cubit state; the recognised commands themselves
/// flow on [commands] for the active-workout screen to act on.
@injectable
class VoiceCommandCubit extends Cubit<VoiceCommandState> {
  VoiceCommandCubit(this._stt)
      : super(const VoiceCommandState(SttStatus.unavailable)) {
    _statusSub = _stt.status.listen((s) => emit(VoiceCommandState(s)));
  }

  final SttService _stt;
  StreamSubscription<SttStatus>? _statusSub;

  Stream<VoiceCommand> get commands => _stt.commands;

  /// Turn the mic on (initialise if needed, then listen).
  Future<void> enable() async {
    final available = await _stt.initialize();
    if (available) await _stt.startListening();
  }

  /// Turn the mic off.
  Future<void> disable() => _stt.stopListening();

  Future<void> toggle() => state.isEngaged ? disable() : enable();

  @override
  Future<void> close() async {
    await _statusSub?.cancel();
    return super.close();
  }
}
