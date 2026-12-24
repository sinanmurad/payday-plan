import 'package:flutter/foundation.dart';

/// Derleme sırasında --dart-define ile verilir. Bunlar RevenueCat'in herkese
/// açık SDK anahtarlarıdır; gizli anahtar uygulamaya asla girmez.
abstract final class AppConfig {
  static const String _iosKey = String.fromEnvironment('REVENUECAT_IOS_KEY');
  static const String _androidKey =
      String.fromEnvironment('REVENUECAT_ANDROID_KEY');

  /// Abonelik olmadan ekranları görmek için. Yalnızca geliştirme
  /// derlemesinde çalışır, mağaza sürümünde etkisizdir.
  static const bool unlocked =
      kDebugMode && bool.fromEnvironment('UNLOCKED');

  static String get revenueCatKey => switch (defaultTargetPlatform) {
        TargetPlatform.iOS => _iosKey,
        TargetPlatform.android => _androidKey,
        _ => '',
      };

  static const String entitlement = 'pro';

  static const String termsUrl =
      'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/';
  static const String manageUrlIos =
      'https://apps.apple.com/account/subscriptions';
  static const String manageUrlAndroid =
      'https://play.google.com/store/account/subscriptions?package=com.paydayplan.app';
}
