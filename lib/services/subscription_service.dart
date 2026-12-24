import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../config.dart';

enum PurchaseOutcome { success, cancelled, pending, failed }

/// Aylık abonelik. Ekranlar yalnızca bu arayüzü bilir; testlerde sahtesi
/// kullanılır.
abstract class SubscriptionService {
  /// null: mağazadan henüz cevap gelmedi.
  ValueListenable<bool?> get isPro;

  Future<void> start();

  /// Mağazanın kullanıcının para biriminde yazdığı fiyat; ulaşılamazsa null.
  Future<String?> monthlyPrice();
  Future<PurchaseOutcome> buy();
  Future<bool> restore();
  Future<void> refresh();
}

/// Hesap ve kullanıcı kimliği yok: RevenueCat rastgele, anonim kimlik üretir.
class StoreSubscription implements SubscriptionService {
  final ValueNotifier<bool?> _isPro = ValueNotifier(null);
  bool _configured = false;
  Package? _monthly;

  @override
  ValueListenable<bool?> get isPro => _isPro;

  @override
  Future<void> start() async {
    if (AppConfig.unlocked) {
      _isPro.value = true;
      return;
    }
    final key = AppConfig.revenueCatKey;
    if (key.isEmpty) {
      _isPro.value = false;
      return;
    }
    try {
      await Purchases.setLogLevel(
        kDebugMode ? LogLevel.debug : LogLevel.error,
      );
      await Purchases.configure(
        PurchasesConfiguration(key)
          // Araya girip sahte "abone" cevabı üretenlere karşı imza denetimi.
          ..entitlementVerificationMode =
              EntitlementVerificationMode.informational,
      );
      Purchases.addCustomerInfoUpdateListener(_apply);
      _configured = true;
      // Çevrimdışıyken SDK son bilinen aboneliği verir; açılışı bekletme.
      _apply(await Purchases.getCustomerInfo()
          .timeout(const Duration(seconds: 8)));
    } catch (e) {
      debugPrint('Subscription.start: $e');
      _isPro.value ??= false;
    }
  }

  @override
  Future<String?> monthlyPrice() async {
    if (!_configured) return null;
    try {
      final offerings = await Purchases.getOfferings();
      _monthly = offerings.current?.monthly;
      return _monthly?.storeProduct.priceString;
    } catch (e) {
      debugPrint('Subscription.monthlyPrice: $e');
      return null;
    }
  }

  @override
  Future<PurchaseOutcome> buy() async {
    final package = _monthly;
    if (package == null) return PurchaseOutcome.failed;
    try {
      final result = await Purchases.purchase(PurchaseParams.package(package));
      _apply(result.customerInfo);
      return _isPro.value == true
          ? PurchaseOutcome.success
          : PurchaseOutcome.pending;
    } on PlatformException catch (e) {
      return switch (PurchasesErrorHelper.getErrorCode(e)) {
        PurchasesErrorCode.purchaseCancelledError => PurchaseOutcome.cancelled,
        PurchasesErrorCode.paymentPendingError => PurchaseOutcome.pending,
        PurchasesErrorCode.productAlreadyPurchasedError =>
          await restore() ? PurchaseOutcome.success : PurchaseOutcome.failed,
        _ => PurchaseOutcome.failed,
      };
    } catch (e) {
      debugPrint('Subscription.buy: $e');
      return PurchaseOutcome.failed;
    }
  }

  @override
  Future<bool> restore() async {
    if (!_configured) return false;
    try {
      _apply(await Purchases.restorePurchases());
    } catch (e) {
      debugPrint('Subscription.restore: $e');
    }
    return _isPro.value == true;
  }

  @override
  Future<void> refresh() async {
    if (!_configured) return;
    try {
      _apply(await Purchases.getCustomerInfo());
    } catch (e) {
      debugPrint('Subscription.refresh: $e');
    }
  }

  void _apply(CustomerInfo info) {
    final entitlement = info.entitlements.active[AppConfig.entitlement];
    _isPro.value = entitlement != null &&
        entitlement.verification != VerificationResult.failed;
  }
}
