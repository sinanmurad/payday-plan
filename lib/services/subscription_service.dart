import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
import 'package:in_app_purchase_storekit/in_app_purchase_storekit.dart';
import 'package:in_app_purchase_storekit/store_kit_2_wrappers.dart';

import '../config.dart';

enum PurchaseOutcome { success, cancelled, pending, failed }

/// Abonelik fiyatları, mağazanın kullanıcının para biriminde yazdığı gibi.
class Prices {
  const Prices(this.monthly, [this.yearly]);
  final String monthly;

  /// null: yıllık seçenek mağazada yok.
  final String? yearly;
}

/// Abonelik. Ekranlar yalnızca bu arayüzü bilir; testlerde sahtesi
/// kullanılır.
abstract class SubscriptionService {
  /// null: mağazadan henüz cevap gelmedi.
  ValueListenable<bool?> get isPro;

  Future<void> start();

  /// Mağazaya ulaşılamazsa null.
  Future<Prices?> prices();
  Future<PurchaseOutcome> buy({bool yearly = false});
  Future<bool> restore();
  Future<void> refresh();

  /// Etkin aboneliğin Apple imzalı belgesi; yoksa null.
  Future<String?> proof();
}

/// Apple StoreKit 2. Aracı firma ve hesap yok.
///
/// Yetki yalnızca Transaction.currentEntitlements'tan okunur: Apple'ın
/// imzasını telefonda doğrulanmış, süresi geçmemiş ve iade edilmemiş
/// işlemler. İnternet yokken de telefondaki kayıttan çalışır.
///
/// Android sürümü henüz satışta değil; orada abonelik kapalıdır.
class StoreSubscription implements SubscriptionService {
  final ValueNotifier<bool?> _isPro = ValueNotifier(null);
  StreamSubscription<List<PurchaseDetails>>? _updates;

  static const _ids = [AppConfig.monthlyId, AppConfig.yearlyId];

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
  Future<Prices?> prices() async {
    if (!_supported) return null;
    try {
      final products = await SK2Product.products(_ids)
          .timeout(const Duration(seconds: 20));
      final found = {for (final p in products) p.id: p.displayPrice};
      final monthly = found[AppConfig.monthlyId];
      if (monthly != null) {
        return Prices(monthly, found[AppConfig.yearlyId]);
      }
    } catch (e) {
      debugPrint('Subscription.prices: $e');
    }
    return null;
  }

  @override
  Future<PurchaseOutcome> buy({bool yearly = false}) async {
    if (!_supported) return PurchaseOutcome.failed;
    try {
      // Yarım kalmış bir işlem varsa yeni ödeme istemeden onu tamamla.
      await refresh();
      if (_isPro.value == true) return PurchaseOutcome.success;

      final result = await SK2Product.purchase(
          yearly ? AppConfig.yearlyId : AppConfig.monthlyId);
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
      _isPro.value = active.any((t) => _ids.contains(t.productId));
      for (final t in await SK2Transaction.unfinishedTransactions()) {
        await SK2Transaction.finish(int.parse(t.id));
      }
    } catch (e) {
      debugPrint('Subscription.refresh: $e');
    }
  }

  @override
  Future<String?> proof() async {
    if (!_supported) return null;
    try {
      final active = await SK2Transaction.currentEntitlements();
      return active
          .where((t) => _ids.contains(t.productId))
          .firstOrNull
          ?.receiptData;
    } catch (e) {
      debugPrint('Subscription.proof: $e');
      return null;
    }
  }

  void dispose() {
    _updates?.cancel();
    _isPro.dispose();
  }
}
