import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/error/error_mapper.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/services/clock_service.dart';
import '../../../../core/utils/result.dart';
import '../../domain/entities/active_exercise.dart';
import '../../domain/entities/exercise_prescription.dart';
import '../../domain/entities/script_segment.dart';
import '../../domain/repositories/session_repository.dart';
import '../../domain/services/resume_recovery.dart';
import '../../domain/services/session_script_compiler.dart';
import 'active_workout_event.dart';
import 'active_workout_state.dart';

/// Session brain for the active workout (TDD §5/§8): compiles a plan into a
/// [SessionScript], opens + incrementally persists the session, and restores
/// a killed one. It does NOT run the clock — the screen hands [script] to the
/// [TimerBloc] and routes segment/transport back; set indices on
/// [ActiveWorkoutSetLogged] come from the current timer segment.
@injectable
class ActiveWorkoutBloc extends Bloc<ActiveWorkoutEvent, ActiveWorkoutState> {
  ActiveWorkoutBloc(
    this._repository,
    this._loader,
    this._resumer,
    this._compiler,
    this._clock,
  ) : super(const ActiveWorkoutState.initial()) {
    // One queue for every event. Separate handlers run concurrently, which
    // would let `finished` close the session while the last set is saving.
    on<ActiveWorkoutEvent>(
      (event, emit) => switch (event) {
        ActiveWorkoutStarted() => _onStarted(event, emit),
        ActiveWorkoutResumed() => _onResumed(event, emit),
        ActiveWorkoutRestarted() => _onRestarted(emit),
        ActiveWorkoutSetLogged() => _onSetLogged(event, emit),
        ActiveWorkoutFinished() => _onFinished(event, emit),
      },
      transformer: (events, mapper) => events.asyncExpand(mapper),
    );
  }

  final SessionRepository _repository;
  final WorkoutSessionLoader _loader;
  final SessionResumer _resumer;
  final SessionScriptCompiler _compiler;
  final ClockService _clock;

  String? _sessionId;
  String? _planId;
  int _run = 0;
  List<ActiveExercise> _exercises = const [];
  SessionScript? _script;
  int _loggedSets = 0;
  double _volume = 0;

  Future<void> _onStarted(
    ActiveWorkoutStarted event,
    Emitter<ActiveWorkoutState> emit,
  ) =>
      _start(event.planId, emit);

  Future<void> _onRestarted(Emitter<ActiveWorkoutState> emit) async {
    final planId = _planId;
    final sessionId = _sessionId;
    if (planId == null || sessionId == null) return;
    if (_loggedSets == 0) {
      // Nothing recorded yet, so the same session can simply begin again.
      _run++;
      emit(_snapshot());
      return;
    }
    // _start closes the open session, keeping the sets already done.
    await _start(planId, emit);
  }

  Future<void> _start(
    String planId,
    Emitter<ActiveWorkoutState> emit,
  ) async {
    final List<ActiveExercise> exercises;
    try {
      exercises = await _loader.loadPlanExercises(planId);
    } catch (e) {
      emit(ActiveWorkoutState.failure(ErrorMapper.fromObject(e)));
      return;
    }
    if (exercises.isEmpty) {
      emit(const ActiveWorkoutState.failure(CacheFailure('This workout has no exercises to do.')));
      return;
    }

    final SessionScript script;
    try {
      script = _compiler.compile([for (final e in exercises) _prescription(e)]);
    } catch (e) {
      emit(ActiveWorkoutState.failure(ErrorMapper.fromObject(e)));
      return;
    }

    await _endUnfinished();
    final result = await _repository.startSession(
      planId: planId,
      startedAt: _clock.now(),
    );
    switch (result) {
      case Ok(value: final id):
        _sessionId = id;
        _planId = planId;
        _run++;
        _exercises = exercises;
        _script = script;
        _loggedSets = 0;
        _volume = 0;
        emit(_snapshot());
      case Err(:final failure):
        emit(ActiveWorkoutState.failure(failure));
    }
  }

  /// Starting something new ends whatever was left open, keeping its sets.
  Future<void> _endUnfinished() async {
    try {
      final unfinished = await _resumer.findResumable();
      if (unfinished == null) return;
      await _repository.finishSession(
        sessionId: unfinished.sessionId,
        outcome: SessionOutcome.abandoned,
        endedAt: _clock.now(),
        totalVolume: unfinished.volume > 0 ? unfinished.volume : null,
      );
    } catch (_) {
      // Never let old data stop a new workout.
    }
  }

  Future<void> _onResumed(
    ActiveWorkoutResumed event,
    Emitter<ActiveWorkoutState> emit,
  ) async {
    final ResumableSession? resumable;
    try {
      resumable = await _resumer.findResumable();
    } catch (e) {
      emit(ActiveWorkoutState.failure(ErrorMapper.fromObject(e)));
      return;
    }
    if (resumable == null) {
      // Nothing to resume — caller falls back to the normal start flow.
      emit(const ActiveWorkoutState.initial());
      return;
    }

    final SessionScript script;
    try {
      script = _compiler.compile(
        [for (final e in resumable.exercises) _prescription(e)],
        done: resumable.done,
      );
    } catch (e) {
      emit(ActiveWorkoutState.failure(ErrorMapper.fromObject(e)));
      return;
    }

    _sessionId = resumable.sessionId;
    _planId = resumable.planId;
    _run++;
    _exercises = resumable.exercises;
    _loggedSets = resumable.loggedSets;
    _volume = resumable.volume;
    _script = script;

    emit(_snapshot());
  }

  Future<void> _onSetLogged(
    ActiveWorkoutSetLogged event,
    Emitter<ActiveWorkoutState> emit,
  ) async {
    final sessionId = _sessionId;
    if (sessionId == null) return;
    if (event.exerciseIndex < 0 || event.exerciseIndex >= _exercises.length) {
      return;
    }
    final exercise = _exercises[event.exerciseIndex];

    final result = await _repository.logSet(
      sessionId: sessionId,
      completedAt: _clock.now(),
      draft: LoggedSetDraft(
        exerciseId: exercise.exerciseId,
        planItemId: exercise.planItemId,
        setIndex: event.setIndex,
        reps: event.reps,
        weight: event.weight,
        durationSeconds: event.durationSeconds,
      ),
    );

    switch (result) {
      case Ok():
        _loggedSets += 1;
        _exercises = [
          for (var i = 0; i < _exercises.length; i++)
            i == event.exerciseIndex
                ? exercise.withLast(reps: event.reps, weight: event.weight)
                : _exercises[i],
        ];
        if (event.reps != null && event.weight != null) {
          _volume += event.reps! * event.weight!;
        }
        emit(_snapshot());
      case Err(:final failure):
        emit(_snapshot(error: failure));
    }
  }

  Future<void> _onFinished(
    ActiveWorkoutFinished event,
    Emitter<ActiveWorkoutState> emit,
  ) async {
    final sessionId = _sessionId;
    if (sessionId != null) {
      _sessionId = null; // anything queued after this is ignored
      await _repository.finishSession(
        sessionId: sessionId,
        outcome: event.outcome,
        endedAt: _clock.now(),
        totalVolume: _volume > 0 ? _volume : null,
      );
    }
    emit(ActiveWorkoutState.done(event.outcome));
  }

  ExercisePrescription _prescription(ActiveExercise e) =>
      ExercisePrescription(
        exerciseName: e.name,
        scheme: e.scheme,
        sets: e.sets,
        reps: e.targetReps,
        workSeconds: e.workSeconds,
        restSeconds: e.restSeconds,
        restAfter: e.restAfter,
        supersetGroup: e.supersetGroup,
      );

  ActiveWorkoutState _snapshot({Failure? error}) =>
      ActiveWorkoutState.inProgress(
        sessionId: _sessionId ?? '',
        exercises: _exercises,
        script: _script,
        run: _run,
        loggedSets: _loggedSets,
        volume: _volume,
        error: error,
      );
}
