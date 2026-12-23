import 'dart:async';

import 'package:injectable/injectable.dart';

import '../entitlements/entitlement_cache.dart';
import '../entitlements/purchases_gateway.dart';
import 'clock_service.dart';

/// Single source of truth for premium entitlement (TDD §1).
///
/// Repositories and BLoCs ask this service instead of taking `isPremium`
/// booleans through their signatures.
abstract class EntitlementService {
  /// True if premium is active. Cheap — reads cached in-memory state.
  Future<bool> get isPremium;

  /// Emits the active/inactive value whenever it flips (purchase, restore,
  /// expiry), so streams gated on premium can re-query.
  Stream<bool> get changes;

  /// Initialises the SDK and seeds state from the offline cache. Called once
  /// at startup, after Firebase/DI.
  Future<void> configure();

  /// Restores prior purchases (App Store / Play account) and re-evaluates.
  Future<void> restore();

  Future<void> dispose();
}

/// RevenueCat-backed implementation with a 7-day offline grace (PDD §5).
///
/// The rule is simple and testable: **premium == last-known-entitled AND that
/// knowledge is younger than the grace window.** Every entitlement report
/// stamps [_confirmedAt] with the current time, so:
///   - online, the value tracks RevenueCat live (a cancellation flips it at
///     once — no over-grant);
///   - offline, no reports arrive, the stamp freezes, and premium content keeps
///     working until the stamp ages past 7 days.
/// State is mirrored to encrypted storage so an offline cold start still knows
/// the last decision.
@LazySingleton(as: EntitlementService)
class EntitlementServiceImpl implements EntitlementService {
  EntitlementServiceImpl(this._gateway, this._cache, this._clock);

  final PurchasesGateway _gateway;
  final EntitlementCache _cache;
  final ClockService _clock;

  final _controller = StreamController<bool>.broadcast();
  StreamSubscription<EntitlementSnapshot>? _sub;

  bool _entitled = false;
  DateTime? _confirmedAt;
  static const _graceWindow = Duration(days: 7);

  bool _isActive(DateTime now) =>
      _entitled &&
      _confirmedAt != null &&
      now.isBefore(_confirmedAt!.add(_graceWindow));

  @override
  Future<bool> get isPremium async =>
      // Without a store key nobody could buy premium, so nothing is locked.
      !_gateway.isAvailable || _isActive(_clock.now());

  @override
  Stream<bool> get changes => _controller.stream;

  @override
  Future<void> configure() async {
    if (!_gateway.isAvailable) return;
    // Seed from cache first so an offline launch is correct immediately.
    final cached = await _cache.read();
    if (cached != null) {
      _entitled = cached.entitled;
      _confirmedAt = cached.confirmedAt;
      _emit();
    }

    await _gateway.configure();
    _sub ??= _gateway.entitlementChanges.listen(_apply);

    // Best-effort online refresh; failures (e.g. offline) leave the cached
    // value in place.
    try {
      await _applySnapshot(await _gateway.currentEntitlement());
    } catch (_) {/* keep cached state */}
  }

  @override
  Future<void> restore() async {
    final snapshot = await _gateway.restore();
    await _applySnapshot(snapshot);
  }

  void _apply(EntitlementSnapshot snapshot) {
    // Fire-and-forget persistence for listener-driven updates.
    unawaited(_applySnapshot(snapshot));
  }

  Future<void> _applySnapshot(EntitlementSnapshot snapshot) async {
    _entitled = snapshot.isEntitled;
    _confirmedAt = _clock.now();
    await _cache
        .write(CachedEntitlement(entitled: _entitled, confirmedAt: _confirmedAt!));
    _emit();
  }

  void _emit() {
    if (!_controller.isClosed) _controller.add(_isActive(_clock.now()));
  }

  @override
  @disposeMethod
  Future<void> dispose() async {
    await _sub?.cancel();
    await _controller.close();
  }
}
