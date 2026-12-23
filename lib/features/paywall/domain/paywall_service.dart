import '../../../core/entitlements/purchases_gateway.dart' show PurchaseResultKind;

export '../../../core/entitlements/purchases_gateway.dart' show PurchaseResultKind;

/// Which gated feature sent the user to the paywall — drives the contextual
/// hero (flows §8). `trial` is the post-first-workout prompt (PDD §5).
enum PremiumFeature {
  premiumPlans,
  planBuilder,
  progress,
  videoDownloads,
  trial,
}

/// A purchasable option, UI-ready (no SDK types).
class PaywallPackage {
  const PaywallPackage({
    required this.id,
    required this.title,
    required this.priceString,
    required this.kind,
    this.trialDescription,
  });

  final String id;
  final String title;
  final String priceString;

  /// 'annual' | 'monthly' | 'lifetime' | 'custom'.
  final String kind;
  final String? trialDescription;

  bool get isAnnual => kind == 'annual';
  bool get hasTrial => trialDescription != null;
}

class PaywallOffer {
  const PaywallOffer(this.packages);

  final List<PaywallPackage> packages;

  PaywallPackage? get annual => _firstWhereOrNull((p) => p.isAnnual);
  PaywallPackage? get monthly => _firstWhereOrNull((p) => p.kind == 'monthly');

  PaywallPackage? _firstWhereOrNull(bool Function(PaywallPackage) test) {
    for (final p in packages) {
      if (test(p)) return p;
    }
    return null;
  }

  bool get isEmpty => packages.isEmpty;
}

abstract class PaywallService {
  /// The current offering's packages. Empty if none is configured/available.
  Future<PaywallOffer> loadOffer();

  /// Buys [package]; result distinguishes purchased / cancelled / error.
  Future<PurchaseResultKind> purchase(PaywallPackage package);

  /// Restores prior purchases and re-evaluates entitlement.
  Future<void> restore();
}
