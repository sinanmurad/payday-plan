import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_scope.dart';
import '../engine/advisor.dart';
import '../engine/cards.dart';
import '../engine/ledger.dart';
import '../engine/planner.dart';
import '../l10n/app_localizations.dart';
import '../screens/home_screen.dart' show gapTitle;
import 'common.dart';

String catLabel(AppLocalizations l, Cat c) => switch (c) {
      Cat.food => l.catFood,
      Cat.transport => l.catTransport,
      Cat.eatingOut => l.catEatingOut,
      Cat.smoking => l.catSmoking,
      Cat.kids => l.catKids,
      Cat.health => l.catHealth,
      Cat.home => l.catHome,
      Cat.clothes => l.catClothes,
      Cat.fun => l.catFun,
      Cat.subs => l.catSubs,
      Cat.other => l.catOther,
      Cat.auto => l.catAuto,
    };

IconData catIcon(Cat c) => switch (c) {
      Cat.food => Icons.shopping_basket_outlined,
      Cat.transport => Icons.directions_bus_outlined,
      Cat.eatingOut => Icons.local_cafe_outlined,
      Cat.smoking => Icons.smoking_rooms_outlined,
      Cat.kids => Icons.child_care_outlined,
      Cat.health => Icons.medical_services_outlined,
      Cat.home => Icons.chair_outlined,
      Cat.clothes => Icons.checkroom_outlined,
      Cat.fun => Icons.sports_esports_outlined,
      Cat.subs => Icons.autorenew_rounded,
      Cat.other => Icons.category_outlined,
      Cat.auto => Icons.compare_arrows_rounded,
    };

/// Türün renkleri; simgesi [catIcon].
Look catLook(Cat c) => Look.of(
      catIcon(c),
      switch (c) {
        Cat.food || Cat.health => Look.green,
        Cat.transport || Cat.subs => Look.blue,
        Cat.eatingOut => Look.red,
        Cat.kids || Cat.clothes => Look.pink,
        Cat.home => Look.violet,
        Cat.fun => Look.yellow,
        Cat.smoking || Cat.other || Cat.auto => Look.grey,
      },
    );

/// Ödemenin adından simge: her dilde hazır adlar, ayrıca Türkçe ve İngilizce
/// sık geçen kelimeler.
Look billLook(AppLocalizations l, Bill b) {
  if (CreditCard.isCardBill(b)) {
    return Look.of(Icons.credit_card_rounded, Look.blue);
  }
  final n = b.name.toLowerCase();
  bool has(List<String> words) => words.any((w) => n.contains(w.toLowerCase()));
  if (n == 'su') return Look.of(Icons.water_drop_rounded, Look.blue);
  return has([l.billRent, 'kira', 'rent', 'aidat', 'mortgage'])
      ? Look.of(Icons.home_rounded, Look.violet)
      : has([l.billElectric, 'elektrik', 'electric', 'enerji', 'energy'])
          ? Look.of(Icons.bolt_rounded, Look.yellow)
          : has(['doğalgaz', 'dogalgaz', 'gas', 'ısınma', 'heating'])
              ? Look.of(Icons.local_fire_department_rounded, Look.red)
              : has(['water', 'su faturası', 'iski'])
                  ? Look.of(Icons.water_drop_rounded, Look.blue)
                  : has([l.billPhone, 'telefon', 'phone', 'mobile'])
                      ? Look.of(Icons.smartphone_rounded, Look.violet)
                      : has([l.billInternet, 'internet', 'wifi'])
                          ? Look.of(Icons.wifi_rounded, Look.blue)
                          : has([l.billInsurance, 'sigorta', 'insurance'])
                              ? Look.of(Icons.shield_rounded, Look.green)
                              : has([l.billLoan, 'kredi', 'loan']) ||
                                      b.id.startsWith('debt:')
                                  ? Look.of(Icons.account_balance_rounded,
                                      Look.pink)
                                  : Look.of(
                                      Icons.receipt_long_rounded, Look.grey);
}

String everyLabel(AppLocalizations l, Every e) => switch (e) {
      Every.day => l.everyDay,
      Every.week => l.everyWeek,
      Every.month => l.everyMonth,
    };

String livingName(AppLocalizations l, Living x) =>
    x.name.isEmpty ? catLabel(l, x.cat) : x.name;

String goalName(AppLocalizations l, Goal g) =>
    g.isCushion ? l.cushionName : g.name;

/// "%24,5"
String percent(BuildContext context, int bps) =>
    (NumberFormat.percentPattern(context.lang)..maximumFractionDigits = 2)
        .format(bps / 10000);

/// Önerinin başlığı ve açıklaması.
(String, String) tipText(BuildContext context, Tip t) {
  final l = context.l10n;
  final m = context.planMoney;
  final d = context.dates;
  final plan = AppScope.of(context).store.plan!;
  final day = t.day == null ? '' : d.short(t.day!);
  final a = m.format(t.amount);
  final b = m.format(t.amount2);
  return switch (t.kind) {
    TipKind.income => (l.incomeArrived(t.name, a), l.incomeArrivedBody),
    TipKind.twice => (l.twiceTitle(t.name), l.twiceBody),
    TipKind.lowPay => (l.lowPayTitle(a), l.lowPayBody(b)),
    TipKind.askPay => (l.payHow, l.askPayBody),
    TipKind.statement => (l.tipCutTitle(t.name), l.tipCutBody),
    TipKind.deficit => (l.anDeficit(a), l.anDeficitBody),
    TipKind.cardGrows => (l.tipCardGrows(t.name, a), l.tipCardGrowsBody(b)),
    TipKind.cushion => (l.stepCushion, l.stepCushionBody),
    TipKind.gap => (gapTitle(context, plan, t.period!), l.tipGapBody),
    TipKind.pace => (
        l.tipPaceTitle(day),
        l.tipPaceBody(m.formatFloor(t.amount), d.short(plan.nextPayday)),
      ),
    TipKind.stale => (l.tipStaleTitle, l.tipStaleBody),
    TipKind.debtGrows => (l.tipGrowsTitle(t.name), l.tipGrowsBody(a)),
    TipKind.moveBill => (l.tipMoveTitle(t.name, day), l.tipMoveBody(a)),
    TipKind.bigBill => (l.tipBigTitle(t.name, day), l.tipBigBody(a)),
    TipKind.payExtra => (
        l.tipExtraTitle(a, t.name),
        l.tipExtraBody(d.month(t.day!), b),
      ),
    TipKind.catUp => (l.tipUpTitle(catLabel(l, t.cat!), a), l.tipUpBody),
    TipKind.ahead => (l.tipAheadTitle(a), l.tipAheadBody),
    TipKind.habit => (
        l.tipHabitTitle(t.name.isEmpty ? catLabel(l, _habitCat(context)) : t.name, a),
        l.tipHabitBody(b),
      ),
  };
}

Cat _habitCat(BuildContext context) {
  final list = AppScope.of(context)
      .store
      .data!
      .living
      .where((x) => x.cat.isHabit)
      .toList()
    ..sort((a, b) => b.perYear.compareTo(a.perYear));
  return list.isEmpty ? Cat.other : list.first.cat;
}
