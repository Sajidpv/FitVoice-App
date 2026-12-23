import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/error/error_mapper.dart';
import '../../../../core/error/failures.dart';
import '../../domain/repositories/workout_stats_repository.dart';

part 'summary_cubit.freezed.dart';

@freezed
sealed class SummaryState with _$SummaryState {
  const factory SummaryState.loading() = SummaryLoading;
  const factory SummaryState.loaded({
    required SessionSummary summary,
    required List<PrAchievement> prs,
  }) = SummaryLoaded;
  const factory SummaryState.failure(Failure failure) = SummaryFailure;
}

/// Loads the post-workout summary (flows §6) for one finished session.
@injectable
class SummaryCubit extends Cubit<SummaryState> {
  SummaryCubit(this._stats) : super(const SummaryState.loading());

  final WorkoutStatsRepository _stats;

  Future<void> load(String sessionId) async {
    emit(const SummaryState.loading());
    try {
      final summary = await _stats.summarize(sessionId);
      final prs = await _stats.personalRecords(sessionId);
      emit(SummaryState.loaded(summary: summary, prs: prs));
    } catch (e) {
      emit(SummaryState.failure(ErrorMapper.fromObject(e)));
    }
  }
}
