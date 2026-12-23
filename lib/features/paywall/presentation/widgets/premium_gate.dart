import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/services/entitlement_service.dart';
import '../../domain/paywall_service.dart';
import '../paywall_screen.dart';

/// Pushes the contextual paywall for [feature]. Returns true if the user came
/// back entitled.
Future<bool?> openPaywall(BuildContext context, PremiumFeature feature) =>
    Navigator.of(context).push<bool>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PaywallScreen(feature: feature),
      ),
    );

/// go_router redirect for a premium-only route: sends non-entitled users to
/// the paywall, preserving the blocking feature.
Future<String?> premiumRouteRedirect(PremiumFeature feature) async {
  final premium = await getIt<EntitlementService>().isPremium;
  return premium ? null : '/paywall?feature=${feature.name}';
}

/// Wraps premium content. Entitled users see [child]; everyone else sees a
/// locked treatment that opens the paywall. Re-evaluates live on entitlement
/// changes (e.g. right after purchase).
class PremiumGate extends StatefulWidget {
  const PremiumGate({
    super.key,
    required this.feature,
    required this.child,
    this.locked,
  });

  final PremiumFeature feature;
  final Widget child;

  /// Optional custom locked treatment; receives a callback that opens the
  /// paywall. Defaults to the child with a lock overlay.
  final Widget Function(BuildContext context, VoidCallback openPaywall)? locked;

  @override
  State<PremiumGate> createState() => _PremiumGateState();
}

class _PremiumGateState extends State<PremiumGate> {
  final EntitlementService _entitlement = getIt<EntitlementService>();
  bool _premium = false;
  bool _ready = false;
  StreamSubscription<bool>? _sub;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final premium = await _entitlement.isPremium;
    if (mounted) {
      setState(() {
        _premium = premium;
        _ready = true;
      });
    }
    _sub = _entitlement.changes.listen((value) {
      if (mounted) setState(() => _premium = value);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _open() => openPaywall(context, widget.feature);

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const SizedBox.shrink();
    if (_premium) return widget.child;
    final locked = widget.locked;
    if (locked != null) return locked(context, _open);
    return _LockedOverlay(onTap: _open, child: widget.child);
  }
}

class _LockedOverlay extends StatelessWidget {
  const _LockedOverlay({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: 'Premium feature. Tap to unlock.',
      child: InkWell(
        onTap: onTap,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Opacity(opacity: 0.4, child: IgnorePointer(child: child)),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.lock_outline, color: scheme.onPrimaryContainer),
            ),
          ],
        ),
      ),
    );
  }
}
