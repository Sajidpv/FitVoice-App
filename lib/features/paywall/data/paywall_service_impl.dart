import 'package:injectable/injectable.dart';

import '../../../core/entitlements/purchases_gateway.dart';
import '../../../core/services/entitlement_service.dart';
import '../domain/paywall_service.dart';

@LazySingleton(as: PaywallService)
class PaywallServiceImpl implements PaywallService {
  PaywallServiceImpl(this._gateway, this._entitlement);

  final PurchasesGateway _gateway;
  final EntitlementService _entitlement;

  /// Last loaded offering, kept so a [PaywallPackage] (id-only) can be mapped
  /// back to the raw package the gateway needs to complete the purchase.
  List<OfferingPackage> _loaded = const [];

  @override
  Future<PaywallOffer> loadOffer() async {
    _loaded = await _gateway.currentOffering();
    return PaywallOffer([
      for (final p in _loaded)
        PaywallPackage(
          id: p.id,
          title: p.title,
          priceString: p.priceString,
          kind: p.kind,
          trialDescription: p.trialDescription,
        ),
    ]);
  }

  @override
  Future<PurchaseResultKind> purchase(PaywallPackage package) async {
    OfferingPackage? raw;
    for (final p in _loaded) {
      if (p.id == package.id) {
        raw = p;
        break;
      }
    }
    if (raw == null) return PurchaseResultKind.error;

    final outcome = await _gateway.purchase(raw);
    // On success RevenueCat fires its listener, which EntitlementService is
    // already subscribed to — so entitlement state updates without an extra
    // call here.
    return outcome.kind;
  }

  @override
  Future<void> restore() => _entitlement.restore();
}
