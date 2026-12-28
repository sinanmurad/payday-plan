import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import 'engine/day.dart';
import 'engine/money.dart';
import 'l10n/app_localizations.dart';
import 'services/economist_service.dart';
import 'services/plan_store.dart';
import 'services/reminder_service.dart';
import 'services/subscription_service.dart';

/// Ekranların ortak bağımlılıkları.
class AppScope extends InheritedNotifier<PlanStore> {
  const AppScope({
    super.key,
    required PlanStore store,
    required this.subscription,
    required this.reminders,
    required this.economist,
    required super.child,
  }) : super(notifier: store);

  final SubscriptionService subscription;
  final ReminderService reminders;
  final EconomistService economist;

  PlanStore get store => notifier!;

  static AppScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!;

  static AppScope read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!;
}

extension ContextX on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this)!;
  String get lang => Localizations.localeOf(this).toLanguageTag();

  /// "Kira, 1 Şubat"
  String pair(String a, String b) => switch (lang) {
        'ar' => '$a، $b',
        'ja' => '$a、$b',
        _ => '$a, $b',
      };
  Money money(String currency) => Money(currency, lang);
}

extension TidyX on String {
  /// Kısaltma noktasıyla biten tarihten sonra çift nokta kalmasın ("Feb..").
  String get tidy => replaceAll('..', '.');
}

/// Tarih yazımı. Rakamlar her dilde 0-9 (tutarlarla aynı).
class Dates {
  Dates(this.locale);
  final String locale;

  static void setUp() => DateFormat.useNativeDigitsByDefaultFor('ar', false);

  String short(Day d) => DateFormat.MMMd(locale).format(d.toLocal(12));
  /// Cümle içinde: "18 Ocak".
  String day(Day d) => DateFormat.MMMMd(locale).format(d.toLocal(12));
  String month(Day d) => DateFormat.yMMM(locale).format(d.toLocal(12));
  String fullMonth(Day d) =>
      DateFormat.yMMMM(locale).format(d.toLocal(12));
  String long(Day d) => DateFormat.MMMMEEEEd(locale).format(d.toLocal(12));

  /// Bir hafta içindeyse gün adı, değilse tarih.
  String near(Day d, Day today) {
    final days = today.daysUntil(d);
    return days >= 0 && days < 7
        ? DateFormat.EEEE(locale).format(d.toLocal(12))
        : short(d);
  }
}

extension DatesX on BuildContext {
  Dates get dates => Dates(lang);
}
