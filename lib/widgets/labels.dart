import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_scope.dart';
import '../engine/advisor.dart';
import '../engine/ledger.dart';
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
