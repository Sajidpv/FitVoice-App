import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/error/error_mapper.dart';
import '../../../../core/error/failures.dart';
import '../../domain/history_repository.dart';

part 'session_detail_cubit.freezed.dart';

@freezed
sealed class SessionDetailState with _$SessionDetailState {
  const factory SessionDetailState.loading() = SessionDetailLoading;
  const factory SessionDetailState.loaded(SessionDetail detail) =
      SessionDetailLoaded;
  const factory SessionDetailState.failure(Failure failure) =
      SessionDetailFailure;
}

@injectable
class SessionDetailCubit extends Cubit<SessionDetailState> {
  SessionDetailCubit(this._repo) : super(const SessionDetailState.loading());

  final HistoryRepository _repo;

  Future<void> load(String sessionId) async {
    emit(const SessionDetailState.loading());
    try {
      emit(SessionDetailState.loaded(await _repo.loadDetail(sessionId)));
    } catch (e) {
      emit(SessionDetailState.failure(ErrorMapper.fromObject(e)));
    }
  }
}
