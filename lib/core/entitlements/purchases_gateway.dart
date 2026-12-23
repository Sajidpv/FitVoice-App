import 'dart:async';

import 'package:flutter/services.dart' show PlatformException;
import 'package:injectable/injectable.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

/// A point-in-time entitlement read, SDK-free so callers/tests don't depend on
/// RevenueCat types.
class EntitlementSnapshot {
  const EntitlementSnapshot({required this.isEntitled});
  final bool isEntitled;
}

/// A purchasable package, normalised away from RevenueCat's [Package]. Holds
/// the raw package so the gateway can complete the purchase, but nothing above
/// the gateway touches it.
class OfferingPackage {
  const OfferingPackage({
    required this.id,
    required this.title,
    required this.priceString,
    required this.kind,
    required this.trialDescription,
    required this.raw,
  });

  final String id;
  final String title;
  final String priceString;

  /// 'annual' | 'monthly' | 'lifetime' | 'custom' (RevenueCat PackageType).
  final String kind;

  /// e.g. "7-day free trial", or null when there's no intro offer.
  final String? trialDescription;

  final Object raw;
}

enum PurchaseResultKind { purchased, cancelled, error }

class PurchaseOutcome {
  const PurchaseOutcome(this.kind, {this.snapshot, this.message});
  final PurchaseResultKind kind;
  final EntitlementSnapshot? snapshot;
  final String? message;
}

/// Seam over the static `Purchases` API (TDD §1). Behind an interface so the
/// EntitlementService and PaywallService are unit-testable without the SDK or
/// a store connection.
abstract class PurchasesGateway {
  /// False when this build has no RevenueCat key, so nothing can be sold.
  bool get isAvailable;

  Future<void> configure();
  Stream<EntitlementSnapshot> get entitlementChanges;
  Future<EntitlementSnapshot> currentEntitlement();
  Future<List<OfferingPackage>> currentOffering();
  Future<PurchaseOutcome> purchase(OfferingPackage package);
  Future<EntitlementSnapshot> restore();
  void dispose();
}

/// RevenueCat-backed implementation. NOTE: the exact purchases_flutter 8.7.0
/// call shapes (esp. `purchasePackage`'s return type) should be confirmed
/// against the installed SDK — this is the one layer that can't be
/// compile-checked here. Everything that depends on entitlement state goes
/// through [EntitlementSnapshot], so a signature tweak stays contained to
/// this file.
@LazySingleton(as: PurchasesGateway)
class RevenueCatGateway implements PurchasesGateway {
  RevenueCatGateway();

  /// Configured in the RevenueCat dashboard; injected at build time via
  /// --dart-define. Use platform-specific keys in production.
  static const String _apiKey =
      String.fromEnvironment('REVENUECAT_API_KEY', defaultValue: '');
  static const String _entitlementId = 'premium';

  @override
  bool get isAvailable => _apiKey.isNotEmpty;

  final StreamController<EntitlementSnapshot> _changes =
      StreamController<EntitlementSnapshot>.broadcast();
  bool _configured = false;

  void _requireConfigured() {
    if (!_configured) throw StateError('Purchases are unavailable.');
  }

  EntitlementSnapshot _snapshot(CustomerInfo info) =>
      EntitlementSnapshot(isEntitled: info.entitlements.active.containsKey(_entitlementId));

  @override
  Future<void> configure() async {
    if (_configured) return;
    if (_apiKey.isEmpty) {
      throw StateError('REVENUECAT_API_KEY is not set for this build.');
    }
    await Purchases.setLogLevel(LogLevel.info);
    await Purchases.configure(PurchasesConfiguration(_apiKey));
    Purchases.addCustomerInfoUpdateListener(
        (info) => _changes.add(_snapshot(info)));
    _configured = true;
  }

  @override
  Stream<EntitlementSnapshot> get entitlementChanges => _changes.stream;

  @override
  Future<EntitlementSnapshot> currentEntitlement() async {
    _requireConfigured();
    return _snapshot(await Purchases.getCustomerInfo());
  }

  @override
  Future<List<OfferingPackage>> currentOffering() async {
    _requireConfigured();
    final offerings = await Purchases.getOfferings();
    final current = offerings.current;
    if (current == null) return const [];
    return current.availablePackages.map(_map).toList();
  }

  OfferingPackage _map(Package package) {
    final product = package.storeProduct;
    return OfferingPackage(
      id: package.identifier,
      title: product.title,
      priceString: product.priceString,
      kind: package.packageType.name,
      trialDescription: _trial(product),
      raw: package,
    );
  }

  String? _trial(StoreProduct product) {
    final intro = product.introductoryPrice;
    if (intro == null || intro.price != 0) return null;
    final unit = intro.periodUnit.name; // day / week / month / year
    final n = intro.periodNumberOfUnits;
    return '$n-$unit free trial';
  }

  @override
  Future<PurchaseOutcome> purchase(OfferingPackage package) async {
    try {
      final result = await Purchases.purchase(
        PurchaseParams.package(package.raw as Package),
      );
      return PurchaseOutcome(PurchaseResultKind.purchased,
          snapshot: _snapshot(result.customerInfo));
    } on PlatformException catch (e) {
      if (PurchasesErrorHelper.getErrorCode(e) ==
          PurchasesErrorCode.purchaseCancelledError) {
        return const PurchaseOutcome(PurchaseResultKind.cancelled);
      }
      return PurchaseOutcome(PurchaseResultKind.error, message: e.message);
    } catch (e) {
      return PurchaseOutcome(PurchaseResultKind.error, message: e.toString());
    }
  }

  @override
  Future<EntitlementSnapshot> restore() async {
    _requireConfigured();
    return _snapshot(await Purchases.restorePurchases());
  }

  @override
  @disposeMethod
  void dispose() => _changes.close();
}
