import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
import 'package:in_app_purchase_storekit/in_app_purchase_storekit.dart';
import 'package:in_app_purchase_storekit/store_kit_2_wrappers.dart';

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

/// Apple StoreKit 2. Aracı firma, hesap ve sunucu yok.
///
/// Yetki yalnızca Transaction.currentEntitlements'tan okunur: Apple'ın
/// imzasını telefonda doğrulanmış, süresi geçmemiş ve iade edilmemiş
/// işlemler. İnternet yokken de telefondaki kayıttan çalışır.
///
/// Android sürümü henüz satışta değil; orada abonelik kapalıdır.
class StoreSubscription implements SubscriptionService {
  final ValueNotifier<bool?> _isPro = ValueNotifier(null);
  StreamSubscription<List<PurchaseDetails>>? _updates;

  bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  @override
  ValueListenable<bool?> get isPro => _isPro;

  @override
  Future<void> start() async {
    if (AppConfig.unlocked) {
      _isPro.value = true;
      return;
    }
    if (!_supported) {
      _isPro.value = false;
      return;
    }
    try {
      InAppPurchaseStoreKitPlatform.registerPlatform();
      // Yenileme, iade, aile onayı gibi uygulama dışı değişiklikler.
      _updates = InAppPurchasePlatform.instance.purchaseStream.listen(
        (_) => unawaited(refresh()),
        onError: (Object e) => debugPrint('Subscription.updates: $e'),
      );
    } catch (e) {
      debugPrint('Subscription.start: $e');
    }
    await refresh();
    _isPro.value ??= false;
  }

  @override
  Future<String?> monthlyPrice() async {
    if (!_supported) return null;
    try {
      final products = await SK2Product.products([AppConfig.monthlyId])
          .timeout(const Duration(seconds: 20));
      for (final p in products) {
        if (p.id == AppConfig.monthlyId) return p.displayPrice;
      }
    } catch (e) {
      debugPrint('Subscription.monthlyPrice: $e');
    }
    return null;
  }

  @override
  Future<PurchaseOutcome> buy() async {
    if (!_supported) return PurchaseOutcome.failed;
    try {
      // Yarım kalmış bir işlem varsa yeni ödeme istemeden onu tamamla.
      await refresh();
      if (_isPro.value == true) return PurchaseOutcome.success;

      final result = await SK2Product.purchase(AppConfig.monthlyId);
      switch (result) {
        case SK2ProductPurchaseResult.userCancelled:
          return PurchaseOutcome.cancelled;
        case SK2ProductPurchaseResult.pending:
          return PurchaseOutcome.pending;
        case SK2ProductPurchaseResult.unverified:
          return PurchaseOutcome.failed;
        case SK2ProductPurchaseResult.success:
          await refresh();
          return _isPro.value == true
              ? PurchaseOutcome.success
              : PurchaseOutcome.failed;
      }
    } catch (e) {
      debugPrint('Subscription.buy: $e');
      return PurchaseOutcome.failed;
    }
  }

  @override
  Future<bool> restore() async {
    if (!_supported) return false;
    await refresh();
    if (_isPro.value == true) return true;
    try {
      // Apple hesabıyla eşitler; kullanıcıdan giriş isteyebilir.
      await AppStore().sync();
    } catch (e) {
      debugPrint('Subscription.restore: $e');
    }
    await refresh();
    return _isPro.value == true;
  }

  @override
  Future<void> refresh() async {
    if (!_supported || AppConfig.unlocked) return;
    try {
      final active = await SK2Transaction.currentEntitlements();
      _isPro.value = active.any((t) => t.productId == AppConfig.monthlyId);
      for (final t in await SK2Transaction.unfinishedTransactions()) {
        await SK2Transaction.finish(int.parse(t.id));
      }
    } catch (e) {
      debugPrint('Subscription.refresh: $e');
    }
  }

  void dispose() {
    _updates?.cancel();
    _isPro.dispose();
  }
}
