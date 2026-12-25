import 'package:flutter/foundation.dart';

/// Uygulamada hiçbir anahtar yoktur: abonelik doğrudan Apple üzerinden yürür,
/// yapay zekanın anahtarı sunucuda durur.
abstract final class AppConfig {
  /// Abonelik olmadan ekranları görmek için. Yalnızca geliştirme
  /// derlemesinde çalışır, mağaza sürümünde etkisizdir.
  static const bool unlocked =
      kDebugMode && bool.fromEnvironment('UNLOCKED');

  /// App Store Connect'teki aylık aboneliğin ürün kimliği.
  static const String monthlyId = 'com.saldovero.app.monthly';

  /// Yıllık abonelik. Mağazada tanımlı değilse uygulamada hiç görünmez.
  static const String yearlyId = 'com.saldovero.app.yearly';

  /// Ekonomist: kendi sunucumuz (server/economist).
  static const String economistUrl =
      'https://ngjreblajvtkyhlioyos.supabase.co/functions/v1/economist';

  static const String termsUrl =
      'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/';
  static const String manageUrlIos =
      'https://apps.apple.com/account/subscriptions';
  static const String manageUrlAndroid =
      'https://play.google.com/store/account/subscriptions?package=com.saldovero.app';
}
