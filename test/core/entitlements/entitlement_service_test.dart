import 'dart:async';

import 'package:fitvoice/core/entitlements/entitlement_cache.dart';
import 'package:fitvoice/core/entitlements/purchases_gateway.dart';
import 'package:fitvoice/core/services/clock_service.dart';
import 'package:fitvoice/core/services/entitlement_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeClock extends ClockService {
  _FakeClock(this.t);
  DateTime t;
  @override
  DateTime now() => t;
}

class _FakeCache implements EntitlementCache {
  _FakeCache([this.stored]);
  CachedEntitlement? stored;
  @override
  Future<CachedEntitlement?> read() async => stored;
  @override
  Future<void> write(CachedEntitlement value) async => stored = value;
  @override
  Future<void> clear() async => stored = null;
}

class _FakeGateway implements PurchasesGateway {
  _FakeGateway({
    this.current = const EntitlementSnapshot(isEntitled: false),
    this.currentThrows = false,
    this.restoreSnapshot = const EntitlementSnapshot(isEntitled: false),
  });

  EntitlementSnapshot current;

  @override
  bool isAvailable = true;
  bool currentThrows;
  EntitlementSnapshot restoreSnapshot;
  final _changes = StreamController<EntitlementSnapshot>.broadcast();

  void emit(EntitlementSnapshot snapshot) => _changes.add(snapshot);

  @override
  Future<void> configure() async {}
  @override
  Stream<EntitlementSnapshot> get entitlementChanges => _changes.stream;
  @override
  Future<EntitlementSnapshot> currentEntitlement() async {
    if (currentThrows) throw StateError('offline');
    return current;
  }

  @override
  Future<List<OfferingPackage>> currentOffering() async => const [];
  @override
  Future<PurchaseOutcome> purchase(OfferingPackage package) async =>
      const PurchaseOutcome(PurchaseResultKind.purchased,
          snapshot: EntitlementSnapshot(isEntitled: true));
  @override
  Future<EntitlementSnapshot> restore() async => restoreSnapshot;
  @override
  void dispose() {}
}

void main() {
  final t0 = DateTime(2024, 3, 1, 12);

  test('offline cold start: premium holds within the 7-day grace', () async {
    final clock = _FakeClock(t0.add(const Duration(days: 6, hours: 23)));
    final cache = _FakeCache(CachedEntitlement(entitled: true, confirmedAt: t0));
    final service =
        EntitlementServiceImpl(_FakeGateway(currentThrows: true), cache, clock);

    await service.configure(); // online refresh fails → cached state stands

    expect(await service.isPremium, isTrue);
  });

  test('offline cold start: premium lapses once past the grace window',
      () async {
    final clock = _FakeClock(t0.add(const Duration(days: 7, minutes: 1)));
    final cache = _FakeCache(CachedEntitlement(entitled: true, confirmedAt: t0));
    final service =
        EntitlementServiceImpl(_FakeGateway(currentThrows: true), cache, clock);

    await service.configure();

    expect(await service.isPremium, isFalse);
  });

  test('a live confirmation refreshes the grace anchor', () async {
    final clock = _FakeClock(t0);
    final cache = _FakeCache();
    final service = EntitlementServiceImpl(
      _FakeGateway(current: const EntitlementSnapshot(isEntitled: true)),
      cache,
      clock,
    );

    await service.configure();
    expect(await service.isPremium, isTrue);
    expect(cache.stored?.entitled, isTrue); // persisted for offline

    clock.t = t0.add(const Duration(days: 6));
    expect(await service.isPremium, isTrue);

    clock.t = t0.add(const Duration(days: 8));
    expect(await service.isPremium, isFalse);
  });

  test('a verified cancellation drops premium immediately', () async {
    final clock = _FakeClock(t0);
    final gateway =
        _FakeGateway(current: const EntitlementSnapshot(isEntitled: true));
    final service = EntitlementServiceImpl(gateway, _FakeCache(), clock);

    await service.configure();
    expect(await service.isPremium, isTrue);

    gateway.emit(const EntitlementSnapshot(isEntitled: false));
    await Future<void>.delayed(Duration.zero); // let the listener apply

    expect(await service.isPremium, isFalse);
  });

  test('restore grants premium', () async {
    final clock = _FakeClock(t0);
    final service = EntitlementServiceImpl(
      _FakeGateway(restoreSnapshot: const EntitlementSnapshot(isEntitled: true)),
      _FakeCache(),
      clock,
    );

    await service.configure();
    expect(await service.isPremium, isFalse);

    await service.restore();
    expect(await service.isPremium, isTrue);
  });

  test('nothing is locked in a build that cannot sell premium', () async {
    final gateway = _FakeGateway()..isAvailable = false;
    final service =
        EntitlementServiceImpl(gateway, _FakeCache(), _FakeClock(t0));
    await service.configure();
    expect(await service.isPremium, isTrue);
  });
}
