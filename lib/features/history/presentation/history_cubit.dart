import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:injectable/injectable.dart';

import '../../../core/error/error_mapper.dart';
import '../../../core/error/failures.dart';
import '../domain/history_repository.dart';

part 'history_cubit.freezed.dart';

@freezed
sealed class HistoryState with _$HistoryState {
  const factory HistoryState.loading() = HistoryLoading;
  const factory HistoryState.loaded({
    required List<WorkoutHistoryEntry> entries,
    required Map<DateTime, double> intensities,
  }) = HistoryLoaded;
  const factory HistoryState.failure(Failure failure) = HistoryFailure;
}

@injectable
class HistoryCubit extends Cubit<HistoryState> {
  HistoryCubit(this._repo) : super(const HistoryState.loading());

  final HistoryRepository _repo;
  StreamSubscription<List<WorkoutHistoryEntry>>? _sub;

  void watch() {
    _sub?.cancel();
    emit(const HistoryState.loading());
    _sub = _repo.watchHistory().listen(
          (entries) => emit(
            HistoryState.loaded(entries: entries, intensities: _byDay(entries)),
          ),
          onError: (Object e) =>
              emit(HistoryState.failure(ErrorMapper.fromObject(e))),
        );
  }

  /// Workout minutes per calendar day, so bodyweight days show as clearly as
  /// heavy ones.
  Map<DateTime, double> _byDay(List<WorkoutHistoryEntry> entries) {
    final map = <DateTime, double>{};
    for (final e in entries) {
      final day =
          DateTime(e.startedAt.year, e.startedAt.month, e.startedAt.day);
      map[day] = (map[day] ?? 0) + (e.duration?.inMinutes.clamp(1, 120) ?? 1);
    }
    return map;
  }

  @override
  Future<void> close() {
    _sub?.cancel();
    return super.close();
  }
}
