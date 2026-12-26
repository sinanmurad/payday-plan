import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_scope.dart';
import '../config.dart';
import '../services/subscription_service.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/forms.dart' show Choices;
import 'privacy_screen.dart';

bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;

/// Tarayıcı açılamazsa uygulama hata vermez.
Future<void> openUrl(String url) async {
  try {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (e) {
    debugPrint('openUrl: $e');
  }
}

Future<void> openTerms() => openUrl(
      _isAndroid
          ? 'https://play.google.com/about/play-terms/'
          : AppConfig.termsUrl,
    );

/// Satın alma ekranı. Fiyat, denemenin olmadığı, yenileme ve iptal düğmenin
/// hemen üstünde açıkça yazar.
class SubscribeScreen extends StatefulWidget {
  const SubscribeScreen({super.key});

  @override
  State<SubscribeScreen> createState() => _SubscribeScreenState();
}

class _SubscribeScreenState extends State<SubscribeScreen> {
  Prices? _prices;
  bool _yearly = false;
  bool _loading = true;
  bool _busy = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
  }

  Future<void> _load() async {
    final service = AppScope.read(context).subscription;
    final prices = await service.prices();
    if (!mounted) return;
    setState(() {
      _prices = prices;
      _loading = false;
    });
  }

  void _retry() {
    setState(() => _loading = true);
    _load();
  }

  Future<void> _buy() async {
    setState(() => _busy = true);
    final outcome = await AppScope.read(context).subscription.buy(
          yearly: _yearly && _prices?.yearly != null,
        );
    if (!mounted) return;
    setState(() => _busy = false);
    final l = context.l10n;
    switch (outcome) {
      case PurchaseOutcome.success:
        Navigator.of(context).popUntil((r) => r.isFirst);
      case PurchaseOutcome.pending:
        showNote(context, l.purchasePending);
      case PurchaseOutcome.failed:
        showNote(context, l.purchaseFailed);
      case PurchaseOutcome.cancelled:
        break;
    }
  }

  Future<void> _restore() async {
    setState(() => _busy = true);
    final ok = await AppScope.read(context).subscription.restore();
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      Navigator.of(context).popUntil((r) => r.isFirst);
    } else {
      showNote(context, context.l10n.restoreNone);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final monthly = _prices?.monthly;
    final yearly = _prices?.yearly;
    final perYear = _yearly && yearly != null;
    final price = perYear ? yearly : monthly;
    final shop = _isAndroid ? 'Google Play' : 'App Store';
    final link = TextButton.styleFrom(
      foregroundColor: AppColors.onDeepMuted,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      textStyle: Theme.of(context).textTheme.bodyMedium!.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        decoration: TextDecoration.underline,
      ),
    );
    return PageFrame(
      background: AppColors.deep,
      top: const BackRow(color: Colors.white, close: true),
      gap: 16,
      bottom: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: _loading
              ? const SizedBox(
                  height: 150,
                  child: Center(child: CircularProgressIndicator()),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 14,
                  children: price == null
                      ? [
                          Text(
                            l.storeUnavailable,
                            style: const TextStyle(fontSize: 16, height: 1.4),
                          ),
                          FilledButton(
                            onPressed: _retry,
                            child: Text(l.tryAgain),
                          ),
                        ]
                      : [
                          if (yearly != null)
                            Choices<bool>(
                              options: const [false, true],
                              selected: _yearly,
                              label: (y) => y
                                  ? l.planYearly(yearly)
                                  : l.planMonthly(monthly!),
                              onPick: (y) => setState(() => _yearly = y),
                            ),
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.end,
                            spacing: 8,
                            children: [
                              Text(
                                price,
                                style: const TextStyle(
                                  fontSize: 40,
                                  height: 1.1,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -1,
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(
                                  perYear ? l.perYear : l.perMonth,
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            perYear
                                ? l.paywallTermsYear(price, shop)
                                : l.paywallTerms(price, shop),
                            style: const TextStyle(fontSize: 16, height: 1.4),
                          ),
                          FilledButton(
                            onPressed: _busy ? null : _buy,
                            child: _busy
                                ? const SizedBox.square(
                                    dimension: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 3,
                                    ),
                                  )
                                : Text(
                                    perYear
                                        ? l.subscribeForYear(price)
                                        : l.subscribeFor(price),
                                    textAlign: TextAlign.center,
                                  ),
                          ),
                        ],
                ),
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            TextButton(
              style: link,
              onPressed: _busy ? null : _restore,
              child: Text(l.restore),
            ),
            TextButton(
              style: link,
              onPressed: openTerms,
              child: Text(l.terms),
            ),
            TextButton(
              style: link,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const PrivacyScreen()),
              ),
              child: Text(l.privacy),
            ),
          ],
        ),
      ],
      children: [
        Heading(l.paywallTitle, size: 36, color: Colors.white),
        for (final (title, body) in [
          (l.ecoSetting, '${l.benefit6Body} ${l.aiLimits}'),
          (l.benefit1, l.benefit1Body),
          (l.benefit2, l.benefit2Body),
          (l.benefit3, l.benefit3Body),
          (l.benefit4, l.benefit4Body),
          (l.benefit5, l.benefit5Body),
        ])
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    height: 1.35,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                Text(
                  body,
                  style: const TextStyle(
                    fontSize: 18,
                    height: 1.35,
                    color: AppColors.onDeepMuted,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
