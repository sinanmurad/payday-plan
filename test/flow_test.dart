import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:payday_plan/engine/day.dart';
import 'package:payday_plan/engine/flow.dart';
import 'package:payday_plan/engine/ledger.dart';
import 'package:payday_plan/engine/planner.dart';
import 'package:payday_plan/engine/recurrence.dart';
import 'package:payday_plan/services/plan_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

void main() {
  late Day today;
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    today = Day(2026, 12, 25);
  });
  PlanStore open() => PlanStore(prefs, today: () => today);
  // Her satırın içi, satırın tutarını eksiksiz açıklamalı.
  MoneyFlow flow(PlanStore s, Day a, Day b) {
    final f = flowOf(s.flowSource!, a, b);
    for (final x in f.items) {
      final inside = x.found +
          x.lines.fold(0, (sum, y) => sum + y.amount) +
          x.plans.fold(0, (sum, y) => sum + y.$2);
      expect(inside, x.total, reason: '${x.kind} ${x.cat}');
      expect(x.found, greaterThanOrEqualTo(0));
    }
    return f;
  }

  int of(MoneyFlow f, FlowKind k, [Cat? c]) => f.items
      .where((x) => x.kind == k && (c == null || x.cat == c))
      .fold(0, (a, x) => a + x.total);

  test('aralıklar', () {
    // 25 Aralık 2026 cuma.
    expect(flowRange(FlowUnit.week, today, 0, 1),
        (Day(2026, 12, 21), Day(2026, 12, 28)));
    expect(flowRange(FlowUnit.week, today, 0, 0),
        (Day(2026, 12, 20), Day(2026, 12, 27)));
    expect(flowRange(FlowUnit.week, today, 0, 6),
        (Day(2026, 12, 19), Day(2026, 12, 26)));
    expect(flowRange(FlowUnit.month, today, 1, 1),
        (Day(2027, 1, 1), Day(2027, 2, 1)));
    expect(flowRange(FlowUnit.month, today, -12, 1),
        (Day(2025, 12, 1), Day(2026, 1, 1)));
  });

  test('smd: ocak ayının tamamı, kart ödemesi iki kez sayılmaz', () async {
    final s = open();
    await saveSmd(s, pay: 'k1');
    final f = flow(s, Day(2027, 1, 1), Day(2027, 2, 1));
    expect(f.income, 8000000);
    expect(of(f, FlowKind.bills), 3000000);
    // 35.000'lik kart ödemelerinin 33.702'si yazılı; kalanı bilinmiyor.
    expect(of(f, FlowKind.cards), closeTo(129800, 2));
    expect(of(f, FlowKind.spending, Cat.eatingOut), 31 * 50000);
    expect(of(f, FlowKind.spending, Cat.smoking), 31 * 13000);
    expect(of(f, FlowKind.spending, Cat.food), closeTo(1107143, 2));
    expect(f.total, closeTo(3000000 + 129800 + 2263000 + 1107143, 4));
    expect(f.sure, 0);
  });

  test('yazılan harcama tahminin yerine geçer', () async {
    final s = open();
    await saveSmd(s, pay: 'k1');
    final a = flow(s, today, today.addDays(1));
    expect(of(a, FlowKind.spending, Cat.eatingOut), 50000);
    await s.spend(30000, essentials: true, cat: Cat.eatingOut, card: 'k1');
    final b = flow(s, today, today.addDays(1));
    expect(b.total, a.total);
    expect(b.sure, 30000);
    await s.spend(40000, essentials: true, cat: Cat.eatingOut, card: 'k1');
    expect(
        of(flow(s, today, today.addDays(1)), FlowKind.spending, Cat.eatingOut),
        70000);
    await s.spend(9900, essentials: false, cat: Cat.fun);
    expect(of(flow(s, today, today.addDays(1)), FlowKind.spending, Cat.fun),
        9900);
  });

  test('bakiye kontrolünde bulunan, türlere ve günlere yayılır', () async {
    final s = open();
    await saveSmd(s, pay: Living.cash);
    today = today.addDays(5);
    await s.setBalance(s.plan!.accountNow - s.plan!.livingSoFar - 100000);
    final f = flow(s, Day(2026, 12, 25), today);
    expect(of(f, FlowKind.spending, Cat.auto), 100000);
    expect(f.guess, 0);
    expect(of(f, FlowKind.spending, Cat.eatingOut),
        greaterThan(of(f, FlowKind.spending, Cat.smoking)));
    expect(f.daily.every((d) => d.$1 > 0), isTrue);
  });

  test('ödenen fatura deftere bir kez yazılır, silinse de kalır', () async {
    final s = open();
    await saveSmd(s, pay: 'k1');
    final jan = (Day(2027, 1, 1), Day(2027, 2, 1));
    final before = of(flow(s, jan.$1, jan.$2), FlowKind.bills);
    today = Day(2027, 1, 18);
    await s.confirmPayday(8000000);
    today = Day(2027, 1, 25);
    expect(of(flow(s, jan.$1, jan.$2), FlowKind.bills), before);
    await s.setBalance(3000000);
    expect(of(flow(s, jan.$1, jan.$2), FlowKind.bills), before);
    expect(of(flow(s, jan.$1, jan.$2), FlowKind.cards), closeTo(129800, 2));
    final d = s.data!;
    await s.saveSetup(
      currency: d.currency,
      balance: d.balance,
      paycheck: d.paycheck,
      pay: d.pay,
      living: d.living,
      bills: const [],
    );
    expect(of(flow(s, jan.$1, jan.$2), FlowKind.bills), before);
    expect(open().data!.toJson(), s.data!.toJson());
    expect(flow(s, jan.$1, jan.$2).income, 8000000);
  });

  test('erken ödenen fatura ve geri alma', () async {
    final s = open();
    await saveSmd(s, pay: 'k1');
    final before = s.data!;
    final due = s.plan!.periods[1].bills.first;
    await s.markPaid(due);
    expect(of(flow(s, today, today.addDays(1)), FlowKind.bills),
        due.bill.amount);
    await s.restore(before);
    expect(of(flow(s, today, today.addDays(1)), FlowKind.bills), 0);
  });

  test('bozuk kayıtta önceki sağlam kayıt açılır', () async {
    final s = open();
    await saveSmd(s, pay: 'k1');
    await s.spend(100, essentials: false);
    await prefs.setString('plan_v1', '{"currency":"TRY"');
    final again = open();
    expect(again.data, isNotNull);
    expect(again.data!.bills.length, 7);
    await s.eraseAll();
    expect(open().data, isNull);
  });

  test('rastgele 60 kullanıcı: günler haftayı, haftalar toplamı verir',
      () async {
    final rnd = Random(7);
    for (var u = 0; u < 60; u++) {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      today = Day(2027, 1, 1).addDays(rnd.nextInt(365));
      final start = today;
      final s = open();
      await saveSmd(s, pay: rnd.nextBool() ? 'k1' : Living.cash);
      for (var n = 1; n < 45; n++) {
        today = start.addDays(n);
        if (s.plan!.paydayDue) {
          await s.confirmPayday(s.plan!.estimatedBalance + rnd.nextInt(90000));
        }
        if (rnd.nextInt(4) == 0) {
          await s.spend(1 + rnd.nextInt(90000),
              essentials: rnd.nextBool(),
              cat: Cat.values[rnd.nextInt(11)],
              card: rnd.nextBool() && s.data!.cards.isNotEmpty ? 'k1' : null,
              parts: 1);
        }
        if (rnd.nextInt(6) == 0) {
          await s.setBalance(max(0, s.plan!.accountNow - rnd.nextInt(200000)));
        }
        final from = start.addDays(-3);
        final all = flow(s, from, from.addDays(56));
        for (final x in all.items) {
          expect(x.sure, greaterThanOrEqualTo(0));
          expect(x.guess, greaterThanOrEqualTo(0));
        }
        expect(all.daily.fold(0, (a, d) => a + d.$1 + d.$2), all.spending);
        // Kesin kısım dönemlere bölününce aynı kalır.
        var sure = 0;
        for (var w = 0; w < 8; w++) {
          sure += flow(s, from.addDays(w * 7), from.addDays(w * 7 + 7)).sure;
        }
        expect(sure, all.sure, reason: 'u=$u n=$n');
      }
    }
  });

  test('bir yıllık kayıtla hızlı', () async {
    final s = open();
    await saveSmd(s, pay: 'k1');
    for (var i = 0; i < 360; i++) {
      today = today.addDays(1);
      if (s.plan!.paydayDue) await s.confirmPayday(9000000);
      await s.spend(1000, essentials: false, cat: Cat.fun);
    }
    final w = Stopwatch()..start();
    for (var i = 0; i < 20; i++) {
      flow(s, today.addDays(-30), today.addDays(1));
    }
    expect(w.elapsedMilliseconds / 20, lessThan(60));
    expect(s.data!.bills.first.due.repeat, Repeat.monthly);
    expect(DueBill.keyOf('a', today), contains('a|'));
  });
}
