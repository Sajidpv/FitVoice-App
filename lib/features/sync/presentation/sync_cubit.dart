import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:injectable/injectable.dart';

import '../../../core/database/app_database.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/sync/sync_engine.dart';

part 'sync_cubit.freezed.dart';

enum SyncStatus { synced, syncing, offline, error }

@freezed
abstract class SyncState with _$SyncState {
  const factory SyncState({
    @Default(SyncStatus.synced) SyncStatus status,
    @Default(0) int pendingCount,
    @Default(0) int conflictCount,
  }) = _SyncState;
}

/// Backs the sync status indicator (flows §10). Reflects connectivity + the
/// outbound queue depth, and exposes a manual [syncNow].
@injectable
class SyncCubit extends Cubit<SyncState> {
  SyncCubit(this._engine, this._connectivity, this._db)
      : super(const SyncState()) {
    _init();
  }

  final SyncEngine _engine;
  final ConnectivityService _connectivity;
  final AppDatabase _db;

  StreamSubscription<bool>? _connSub;
  StreamSubscription<int>? _pendingSub;
  bool _online = true;
  int _pending = 0;
  bool _syncing = false;

  void _init() {
    _connSub = _connectivity.onStatusChange.listen((online) {
      _online = online;
      _recompute();
    });
    _pendingSub = _db.syncQueueDao.watchPendingCount().listen((count) {
      _pending = count;
      _recompute();
    });
    _connectivity.isOnline.then((online) {
      _online = online;
      _recompute();
    });
  }

  Future<void> syncNow() async {
    if (_syncing) return;
    if (!_online) {
      _recompute();
      return;
    }
    _syncing = true;
    emit(state.copyWith(status: SyncStatus.syncing));
    try {
      await _engine.drainOnce();
      final conflicts = await _engine.pullUserData();
      _syncing = false;
      emit(state.copyWith(
        status: _online ? SyncStatus.synced : SyncStatus.offline,
        pendingCount: _pending,
        conflictCount: conflicts.length,
      ));
    } catch (_) {
      _syncing = false;
      emit(state.copyWith(status: SyncStatus.error));
    }
  }

  void _recompute() {
    if (_syncing) {
      emit(state.copyWith(pendingCount: _pending));
      return;
    }
    final status = !_online
        ? SyncStatus.offline
        : (_pending > 0 ? SyncStatus.syncing : SyncStatus.synced);
    emit(state.copyWith(status: status, pendingCount: _pending));
  }

  @override
  Future<void> close() {
    _connSub?.cancel();
    _pendingSub?.cancel();
    return super.close();
  }
}
