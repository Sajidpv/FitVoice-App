import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:injectable/injectable.dart';

import '../../../core/services/entitlement_service.dart';
import '../domain/paywall_service.dart';

part 'paywall_cubit.freezed.dart';

@freezed
sealed class PaywallState with _$PaywallState {
  const factory PaywallState.loading() = PaywallLoading;
  const factory PaywallState.loaded({
    required PaywallOffer offer,
    PaywallPackage? selected,
    String? notice,
  }) = PaywallLoaded;
  const factory PaywallState.purchasing() = PaywallPurchasing;
  const factory PaywallState.purchased() = PaywallPurchased;
  const factory PaywallState.error(String message) = PaywallError;
}

@injectable
class PaywallCubit extends Cubit<PaywallState> {
  PaywallCubit(this._paywall, this._entitlement)
      : super(const PaywallState.loading());

  final PaywallService _paywall;
  final EntitlementService _entitlement;

  PaywallOffer? _offer;
  PaywallPackage? _selected;

  Future<void> load() async {
    emit(const PaywallState.loading());
    try {
      final offer = await _paywall.loadOffer();
      _offer = offer;
      _selected = offer.annual ??
          offer.monthly ??
          (offer.packages.isNotEmpty ? offer.packages.first : null);
      emit(PaywallState.loaded(offer: offer, selected: _selected));
    } catch (_) {
      emit(const PaywallState.error(
          'Subscriptions are unavailable right now. Please try again later.'));
    }
  }

  void select(PaywallPackage package) {
    _selected = package;
    final offer = _offer;
    if (offer != null) {
      emit(PaywallState.loaded(offer: offer, selected: package));
    }
  }

  Future<void> purchase() async {
    final package = _selected;
    if (package == null) return;
    emit(const PaywallState.purchasing());
    try {
      switch (await _paywall.purchase(package)) {
        case PurchaseResultKind.purchased:
          emit(const PaywallState.purchased());
        case PurchaseResultKind.cancelled:
          _emitLoaded();
        case PurchaseResultKind.error:
          _emitLoaded(notice: 'Purchase failed. Please try again.');
      }
    } catch (_) {
      _emitLoaded(notice: 'Purchase failed. Please try again.');
    }
  }

  Future<void> restore() async {
    emit(const PaywallState.purchasing());
    try {
      await _paywall.restore();
      if (await _entitlement.isPremium) {
        emit(const PaywallState.purchased());
      } else {
        _emitLoaded(notice: 'No purchases to restore.');
      }
    } catch (_) {
      _emitLoaded(notice: 'Could not restore purchases.');
    }
  }

  void _emitLoaded({String? notice}) {
    final offer = _offer;
    if (offer != null) {
      emit(PaywallState.loaded(
          offer: offer, selected: _selected, notice: notice));
    } else {
      emit(const PaywallState.loading());
    }
  }
}
