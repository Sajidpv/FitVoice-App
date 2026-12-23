import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:injectable/injectable.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/auth/auth_service.dart';
import '../../../../core/database/app_database.dart' as db;
import '../../domain/entities/plan.dart';
import '../../domain/entities/plan_item.dart';
import '../../domain/repositories/plan_repository.dart';
import 'plan_builder_editor.dart';

part 'plan_builder_cubit.freezed.dart';

@freezed
sealed class PlanBuilderState with _$PlanBuilderState {
  const factory PlanBuilderState.loading() = PlanBuilderLoading;
  const factory PlanBuilderState.editing({
    required Plan draft,
    required Map<String, String> exerciseNames,
    @Default(false) bool saving,
    @Default(<String>[]) List<String> errors,
    @Default(false) bool justSaved,
  }) = PlanBuilderEditing;
  const factory PlanBuilderState.failure(String message) = PlanBuilderFailure;
}

@injectable
class PlanBuilderCubit extends Cubit<PlanBuilderState> {
  PlanBuilderCubit(this._repo, this._auth, this._db)
      : super(const PlanBuilderState.loading());

  final PlanRepository _repo;
  final AuthService _auth;
  final db.AppDatabase _db;
  final _uuid = const Uuid();

  late Plan _draft;
  Map<String, String> _names = const {};

  Future<void> load(String? planId) async {
    emit(const PlanBuilderState.loading());
    try {
      final exercises = await _db.exercisesDao.watchAll().first;
      _names = {for (final e in exercises) e.id: e.name};
      _draft = planId == null
          ? _newPlan()
          : (await _repo.watchPlanDetail(planId).first ?? _newPlan());
      _emitEditing();
    } catch (e) {
      emit(PlanBuilderState.failure(e.toString()));
    }
  }

  Plan _newPlan() => Plan(
        id: _uuid.v4(),
        name: '',
        description: '',
        level: 'beginner',
        goal: 'general',
        daysPerWeek: 3,
        isPremium: false,
        isCustom: true,
        ownerUid: _auth.current?.uid,
      );

  void setName(String value) {
    _draft = _draft.copyWith(name: value);
    _emitEditing();
  }

  void setLevel(String value) {
    _draft = _draft.copyWith(level: value);
    _emitEditing();
  }

  void setGoal(String value) {
    _draft = _draft.copyWith(goal: value);
    _emitEditing();
  }

  void setDaysPerWeek(int value) {
    _draft = _draft.copyWith(daysPerWeek: value);
    _emitEditing();
  }

  void addExercise(String exerciseId) {
    final item = PlanBuilderEditor.newItem(
      id: _uuid.v4(),
      planId: _draft.id,
      exerciseId: exerciseId,
      orderIndex: _draft.items.length,
    );
    _draft = _draft.copyWith(items: PlanBuilderEditor.add(_draft.items, item));
    _emitEditing();
  }

  void removeItem(int index) {
    _draft =
        _draft.copyWith(items: PlanBuilderEditor.removeAt(_draft.items, index));
    _emitEditing();
  }

  void reorder(int oldIndex, int newIndex) {
    _draft = _draft.copyWith(
        items: PlanBuilderEditor.reorder(_draft.items, oldIndex, newIndex));
    _emitEditing();
  }

  void updateItem(int index, PlanItem item) {
    _draft = _draft.copyWith(
        items: PlanBuilderEditor.replaceAt(_draft.items, index, item));
    _emitEditing();
  }

  Future<void> save() async {
    final errors = PlanBuilderEditor.validate(_draft);
    if (errors.isNotEmpty) {
      _emitEditing(errors: errors);
      return;
    }
    _emitEditing(saving: true);
    final result = await _repo.saveCustomPlan(_draft);
    if (result.isOk) {
      _emitEditing(justSaved: true);
    } else {
      _emitEditing(
          errors: [result.failureOrNull?.message ?? 'Could not save plan.']);
    }
  }

  void _emitEditing({
    bool saving = false,
    List<String> errors = const [],
    bool justSaved = false,
  }) {
    emit(PlanBuilderState.editing(
      draft: _draft,
      exerciseNames: _names,
      saving: saving,
      errors: errors,
      justSaved: justSaved,
    ));
  }
}
