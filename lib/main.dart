import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_scope.dart';
import 'l10n/app_localizations.dart';
import 'screens/found_screen.dart';
import 'screens/shell_screen.dart';
import 'screens/payday_screen.dart';
import 'screens/setup_screen.dart';
import 'services/economist_service.dart';
import 'services/plan_store.dart';
import 'services/reminder_service.dart';
import 'services/subscription_service.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final prefs = await SharedPreferences.getInstance();
  final subscription = StoreSubscription();
  unawaited(subscription.start());
  runApp(
    PaydayApp(
      store: PlanStore(prefs),
      subscription: subscription,
      reminders: LocalReminders(),
      economist: ServerEconomist(subscription),
    ),
  );
}

class PaydayApp extends StatelessWidget {
  const PaydayApp({
    super.key,
    required this.store,
    required this.subscription,
    required this.reminders,
    required this.economist,
    this.locale,
    this.fontFallback,
  });

  final PlanStore store;
  final SubscriptionService subscription;
  final ReminderService reminders;
  final EconomistService economist;

  /// Yalnızca testler için; normalde telefonun dili kullanılır.
  final Locale? locale;
  final List<String>? fontFallback;

  @override
  Widget build(BuildContext context) {
    Dates.setUp();
    return AppScope(
      store: store,
      subscription: subscription,
      reminders: reminders,
      economist: economist,
      child: MaterialApp(
        onGenerateTitle: (context) => context.l10n.appTitle,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(fallback: fontFallback),
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        // Telefonun dil sırasında desteklenen ilk dil; hiçbiri yoksa İngilizce.
        localeListResolutionCallback: pickLocale,
        home: const Root(),
      ),
    );
  }
}

/// İngiltere İngilizcesi ("payday", "15 Jan") konuşulan ülkeler.
const _british = {
  'GB', 'IE', 'AU', 'NZ', 'ZA', 'AE', 'SA', 'IN', 'SG', 'HK', 'MY', //
};

/// Telefonun dil sırasında desteklenen ilk dil; hiçbiri yoksa İngilizce.
Locale pickLocale(List<Locale>? wanted, Iterable<Locale> supported) {
  for (final w in wanted ?? const <Locale>[]) {
    if (w.languageCode == 'en') {
      return _british.contains(w.countryCode?.toUpperCase())
          ? const Locale('en', 'GB')
          : const Locale('en');
    }
    for (final s in supported) {
      if (s.languageCode == w.languageCode) return s;
    }
  }
  return const Locale('en');
}

/// Hangi ekranın açılacağına karar verir ve hatırlatmaları güncel tutar.
class Root extends StatefulWidget {
  const Root({super.key});

  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> with WidgetsBindingObserver {
  Timer? _scheduleTimer;
  Future<void> _scheduling = Future.value();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  ValueListenable<bool?>? _isPro;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isPro = AppScope.of(context).subscription.isPro;
    if (_isPro != isPro) {
      _isPro?.removeListener(_proChanged);
      _isPro = isPro..addListener(_proChanged);
    }
    _updateReminders();
  }

  void _proChanged() {
    if (!mounted) return;
    // Abonelik bittiyse açık kalan ekranlar da kapanır.
    if (_isPro?.value == false) {
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
    _updateReminders();
  }

  @override
  void dispose() {
    _scheduleTimer?.cancel();
    _isPro?.removeListener(_proChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // Gün değişmiş olabilir: rakamlar bugüne göre yeniden hesaplansın.
    final scope = AppScope.read(context);
    scope.store.refreshDay();
    scope.subscription.refresh();
    _checkPermission(scope);
  }

  Future<void> _checkPermission(AppScope scope) async {
    if (scope.store.remindersOn != true) return;
    if (!await scope.reminders.isAllowed()) {
      await scope.store.setReminders(false);
    }
  }

  void _updateReminders() {
    final scope = AppScope.read(context);
    final l10n = context.l10n;
    _scheduleTimer?.cancel();
    _scheduleTimer = Timer(const Duration(milliseconds: 600), () {
      final plan = scope.store.plan;
      final on = scope.store.remindersOn == true &&
          scope.subscription.isPro.value == true;
      _scheduling = _scheduling.then(
        (_) => plan != null && on
            ? scope.reminders.schedule(plan, l10n)
            : scope.store.remindersOn == false ||
                    scope.subscription.isPro.value == false
                ? scope.reminders.cancelAll()
                : Future.value(),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final plan = scope.store.plan;
    if (plan == null) return const SetupScreen();
    if (plan.paydayDue) return const PaydayScreen();
    return ValueListenableBuilder<bool?>(
      valueListenable: scope.subscription.isPro,
      builder: (context, isPro, _) => switch (isPro) {
        null => const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          ),
        true => const ShellScreen(),
        false => const FoundScreen(),
      },
    );
  }
}
