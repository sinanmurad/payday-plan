import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:payday_plan/engine/advisor.dart';
import 'package:payday_plan/engine/day.dart';
import 'package:payday_plan/engine/ledger.dart';
import 'package:payday_plan/engine/money.dart';
import 'package:payday_plan/engine/planner.dart';
import 'package:payday_plan/engine/recurrence.dart';
import 'package:payday_plan/services/plan_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

Debt debt({int owed = 100000, int payment = 30000, int rate = 0, Day? due}) =>
    Debt(
      id: 'd',
      name: 'Card',
      owed: owed,
      asOf: sampleToday,
      payment: payment,
      due: Recurrence(Repeat.monthly, due ?? Day(2027, 1, 20)),
      rateBps: rate,
    );

void main() {
  final plan = Plan.build(sampleInput(), sampleToday);

  test('günlük giderin haftalığı', () {
    Living x(int a, Every e) =>
        Living(id: 'x', name: '', cat: Cat.smoking, amount: a, every: e);
    expect(x(13000, Every.day).perWeek, 91000);
    expect(x(13000, Every.day).perYear, 4745000);
    expect(x(9100, Every.week).perWeek, 9100);
    expect(x(36500, Every.month).perWeek, 8400);
  });

  test('ülkeye göre maaş sıklığı', () {
    expect(payRepeatForRegion('TR'), Repeat.monthly);
    expect(payRepeatForRegion('US'), Repeat.biweekly);
    expect(payRepeatForRegion(null), Repeat.monthly);
  });

  group('borç', () {
    test('faizsiz taksit doğru günde biter, sonra düşülmez', () {
      final d = debt();
      expect(d.payoff().end, Day(2027, 4, 20));
      expect(d.payoff().interest, 0);
      expect(d.owedAt(Day(2027, 1, 20)), 100000);
      expect(d.owedAt(Day(2027, 2, 21)), 40000);
      expect(d.owedAt(Day(2028, 1, 1)), 0);
      final p = Plan.build(
          sampleInput().copyWith(bills: [
            Bill(
                id: 'x',
                name: 'x',
                amount: 100,
                due: d.due,
                last: Day(2027, 1, 20)),
          ]),
          sampleToday);
      expect(p.periods.expand((x) => x.bills).length, 1);
    });

    test('faizi karşılamayan ödeme hiç bitmez', () {
      expect(debt(payment: 1000, rate: 2400).payoff().end, isNull);
    });

    test('fazladan ödeme erken bitirir ve faizi azaltır', () {
      final d = debt(owed: 500000, payment: 30000, rate: 2400);
      final a = d.payoff();
      final b = d.payoff(extra: 100000);
      expect(b.end! < a.end!, isTrue);
      expect(b.interest, lessThan(a.interest));
    });
  });

  test('birikim açık yaratmaz; açık için ayırma birikimden önce gelir', () {
    final want = sampleInput().copyWith(saving: const [Pace(100000, 900000)]);
    final a = Plan.build(want, sampleToday);
    expect(a.periods[1].saving, 55400);
    expect(a.periods[1].free, 0);
    expect(a.periods[2].openGap, plan.periods[2].openGap);
    final b = Plan.build(
        want.copyWith(accepted: [Day(2027, 1, 29)]), sampleToday);
    expect(b.periods[2].openGap, 0);
    expect(b.periods[1].held, 28000);
    expect(b.periods[1].saving, 27400);
  });

  test('hedef dolunca ayırma durur', () {
    const p = Pace(1000, 2500);
    expect([1, 2, 3, 4].map(p.at), [1000, 1000, 500, 0]);
  });

  group('alabilir miyim', () {
    test('peşin: evet, sıkışık, hayır', () {
      final yes = checkBuy(plan, 5000);
      expect(yes.verdict, Verdict.yes);
      expect((yes.before, yes.after), (6600, 4933));
      expect(checkBuy(plan, 10000).verdict, Verdict.tight);
      final no = checkBuy(plan, 30000);
      expect(no.verdict, Verdict.no);
      expect(no.gapAmount, 10200);
      expect(no.gap!.index, 0);
      expect(no.days, 5);
    });

    test('taksit var olan açığı büyütürse hayır', () {
      final a = checkBuy(plan, 30000, parts: 3);
      expect(a.verdict, Verdict.no);
      expect(a.gap!.index, greaterThan(0));
    });

    test('taksit sayısı ve son gün', () {
      final b = instalmentBill(10000, 3, Day(2027, 1, 31));
      expect(b.amount, 3334);
      expect(b.due.anchor, Day(2027, 2, 28));
      expect(
          b.due.between(Day(2027, 1, 1), b.last!.addDays(1)).length, 3);
    });
  });

  test('bugünün payı: harcadıkça bugünden düşer', () {
    expect(todayLeft(plan, const []), 6600);
    final after = Plan.build(
        sampleInput().copyWith(spentOther: 3000), sampleToday);
    expect(
        todayLeft(after, [
          Spend(id: 1, day: sampleToday, amount: 3000, cat: Cat.fun),
        ]),
        3600);
  });

  group('öneriler', () {
    Facts facts({
      List<Spend> spends = const [],
      List<Living> living = const [],
      List<Debt> debts = const [],
      Plan? of,
      Day? start,
    }) =>
        Facts(
          plan: of ?? plan,
          bills: sampleBills(),
          spends: spends,
          living: living,
          debts: debts,
          cycleStart: start ?? Day(2027, 1, 7),
        );

    test('açık her zaman ilk; hız uyarısı doğru günü verir', () {
      final t = tipsFor(facts(spends: [
        Spend(id: 1, day: Day(2027, 1, 10), amount: 99000, cat: Cat.fun),
      ]));
      expect(t.first.kind, TipKind.gap);
      expect(t.first.amount, 28000);
      final pace = t.firstWhere((x) => x.kind == TipKind.pace);
      // 198 $ ÷ günde 198 $ = 1 gün.
      expect(pace.day, Day(2027, 1, 13));
    });

    test('bakiye 4 gün eskiyse hatırlatır', () {
      final old = Plan.build(sampleInput(), sampleToday.addDays(1));
      expect(tipsFor(facts(of: old)).any((x) => x.kind == TipKind.stale),
          isFalse);
      final long = Plan.build(
          PlanInput(
            balance: 50000,
            asOf: sampleToday.addDays(-4),
            paycheck: 100000,
            pay: Recurrence(Repeat.monthly, Day(2027, 1, 30)),
            nextPay: Day(2027, 1, 30),
          ),
          sampleToday);
      expect(tipsFor(facts(of: long)).first.kind, TipKind.stale);
    });

    test('alışkanlık yalnız kısılabilir giderlerde', () {
      Living x(Cat c) => Living(
          id: '1', name: '', cat: c, amount: 1000, every: Every.day);
      expect(
          tipsFor(facts(living: [x(Cat.health)]))
              .any((t) => t.kind == TipKind.habit),
          isFalse);
      final h = tipsFor(facts(living: [x(Cat.smoking)])).last;
      expect((h.kind, h.amount, h.amount2), (TipKind.habit, 365000, 15208));
    });

    test('yol sırası: açık kapanmadan birikime geçilmez', () {
      final p = pathFor(facts(debts: [debt()]));
      expect(p.map((s) => s.kind), StepKind.values);
      expect(p.indexWhere((s) => !s.done), 1);
      expect(p[1].need, greaterThanOrEqualTo(28000));
      expect(p[2].suggest, 0);
    });
  });

  test('hesap çizgisi: en düşük nokta', () {
    final line = balanceLine(plan);
    expect(line.first.balance, 41200);
    // 14 Ocak: 412 − 68 − 146.
    expect(line[2].balance, 19800);
    // 1 Şubat: 198 + 1140 − 586 + 1140 − 1420.
    expect(line.firstWhere((p) => p.day == Day(2027, 2, 1)).balance, 47200);
    expect(lowestPoint(line)!.day, Day(2027, 1, 14));
  });

  test('aşağı yuvarlama iki basamak', () {
    expect(roundDown(487300, 100), 480000);
    expect(roundDown(9900, 100), 9900);
    expect(roundDown(50, 100), 0);
  });

  group('kayıt', () {
    late SharedPreferences prefs;
    late Day today;
    PlanStore open() => PlanStore(prefs, today: () => today);

    Future<PlanStore> ready({int perWeek = 0, int balance = 41200}) async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      today = sampleToday;
      final s = open();
      await s.saveSetup(
        currency: 'USD',
        balance: balance,
        paycheck: 114000,
        pay: Recurrence(Repeat.biweekly, Day(2027, 1, 15)),
        essentialsPerWeek: perWeek,
        bills: sampleBills(),
      );
      return s;
    }

    test('eski kayıt (haftalık market) okunur', () async {
      final s = await ready(perWeek: 7000);
      final j = s.data!.toJson()
        ..remove('living')
        ..['essentialsPerWeek'] = 7000;
      await prefs.setString('plan_v1', jsonEncode(j));
      expect(open().data!.essentialsPerWeek, 7000);
    });

    test('bakiye kontrolü: aradaki harcama bulunur', () async {
      final s = await ready(perWeek: 7000);
      today = Day(2027, 1, 14);
      expect(s.plan!.accountNow, 34400);
      expect(s.plan!.livingSoFar, 2000);
      await s.setBalance(30000);
      expect(s.data!.lastDiff, -2400);
      expect(
          s.data!.spends.map((x) => (x.amount, x.living)),
          [(2000, true), (2400, false)]);
      expect(s.billsSoFar, 6800);
      // Aynı gün tekrar bakınca yeni harcama uydurulmaz.
      await s.setBalance(30000);
      expect(s.data!.spends.length, 2);
      expect(open().data!.toJson(), s.data!.toJson());
    });

    test('yanlış harcama silinince para geri gelir; kontrolden sonra gelmez',
        () async {
      final s = await ready();
      final safe = s.plan!.safeToSpend;
      await s.spend(1000, essentials: false, cat: Cat.fun);
      await s.removeSpend(s.data!.spends.single);
      expect(s.plan!.safeToSpend, safe);
      await s.spend(1000, essentials: false);
      await s.setBalance(40200);
      final now = s.plan!.safeToSpend;
      await s.removeSpend(s.data!.spends.first);
      expect(s.plan!.safeToSpend, now);
    });

    test('maaş günü birikim ayrılır, dönem geçmişe yazılır', () async {
      final s = await ready();
      await s.saveGoal(const Goal(
          id: 'g', name: 'Trip', target: 15000, perPay: 10000));
      today = Day(2027, 1, 15);
      await s.confirmPayday(130000);
      expect(s.data!.goals.single.saved, 10000);
      expect(s.plan!.safeToSpend, 130000 - 58600 - 10000);
      expect(s.plan!.accountNow, 130000);
      final c = s.data!.cycles.single;
      expect((c.bills, c.saved), (21400, 10000));
      // Hedefi silmek parayı serbest bırakır.
      await s.removeGoal('g');
      expect(s.plan!.safeToSpend, 130000 - 58600);
    });

    test('büyük ödeme için biriken, günü gelince ödemeye gider', () async {
      final s = await ready(balance: 100000);
      Bill car(Day d) => bill('car', 60000, d, Repeat.once);
      Future<void> set(Day d) => s.saveSetup(
            currency: 'USD',
            balance: 100000,
            paycheck: 114000,
            pay: s.data!.pay,
            bills: [car(d)],
          );
      await set(Day(2027, 2, 20));
      await s.saveGoal(const Goal(
          id: 'bill:car', name: 'car', target: 60000, saved: 50000));
      expect(s.plan!.safeToSpend, 50000);
      expect(
          s.plan!.periods.expand((p) => p.bills).single.bill.amount, 10000);
      await set(Day(2027, 1, 14));
      expect(s.plan!.safeToSpend, 40000);
      await s.markPaid(s.plan!.upcomingBills.single);
      expect(s.plan!.safeToSpend, 40000);
      expect(s.data!.goals, isEmpty);
    });

    test('borç: taksitler düşer, fazladan ödeme işler', () async {
      final s = await ready();
      await s.saveDebt(debt(due: Day(2027, 1, 14)));
      expect(s.plan!.safeToSpend, 0);
      today = Day(2027, 1, 15);
      expect(s.facts!.debts.single.owed, 70000);
      await s.confirmPayday(130000);
      await s.payExtra('d', 20000);
      expect(s.facts!.debts.single.owed, 50000);
      expect(s.plan!.accountNow, 110000);
      await s.payExtra('d', 50000);
      expect(s.data!.debts, isEmpty);
    });

    test('kuruşsuz para birimine geçiş her şeyi aynı rakamda tutar', () async {
      final s = await ready();
      await s.saveDebt(debt());
      await s.spend(2000, essentials: false);
      await s.saveSetup(
        currency: 'JPY',
        balance: 412,
        paycheck: 1140,
        pay: s.data!.pay,
        bills: const [],
      );
      expect(s.data!.debts.single.owed, 1000);
      expect(s.data!.spends.single.amount, 20);
    });

    test('150 kullanıcı, 150 gün: borç, birikim ve bakiye kontrolüyle '
        'uyarısız eksiye düşmez', () async {
      final rnd = Random(29);
      var periods = 0;
      for (var u = 0; u < 150; u++) {
        SharedPreferences.setMockInitialValues({});
        prefs = await SharedPreferences.getInstance();
        final start = Day(2027, 1, 1).addDays(rnd.nextInt(300));
        today = start;
        final s = open();
        final check = 80000 + rnd.nextInt(150000);
        final perWeek = rnd.nextInt(100) * 100;
        final bills = [
          for (var i = 0; i < 3; i++)
            bill(
                'b$i',
                500 + rnd.nextInt(30000),
                start.addDays(rnd.nextInt(60)),
                Repeat.values[rnd.nextInt(Repeat.values.length)]),
        ];
        var bank = rnd.nextInt(100000);
        await s.saveSetup(
          currency: 'USD',
          balance: bank,
          paycheck: check,
          pay: Recurrence(Repeat.values[1 + rnd.nextInt(4)],
              start.addDays(1 + rnd.nextInt(14)),
              secondDay: 1 + rnd.nextInt(31)),
          essentialsPerWeek: perWeek,
          bills: bills,
        );
        final loan = Debt(
          id: 'loan',
          name: 'loan',
          owed: 20000 + rnd.nextInt(200000),
          asOf: today,
          payment: 5000 + rnd.nextInt(20000),
          due: Recurrence(
              Repeat.monthly, start.addDays(1 + rnd.nextInt(28))),
          rateBps: rnd.nextInt(4000),
        );
        await s.saveDebt(loan);
        await s.saveGoal(Goal(
            id: Goal.cushionId,
            name: '',
            target: 100000,
            perPay: rnd.nextInt(30000)));
        final loanDays = loan.bill.last;
        var warned = false;
        var budget = 0;
        void newPeriod() {
          periods++;
          warned = s.plan!.current.openGap > 0;
          budget = s.plan!.current.essentials;
        }

        newPeriod();
        for (var n = 0; n < 150; n++) {
          today = start.addDays(n);
          if (n > 0 && s.plan!.paydayDue) {
            bank += check;
            await s.confirmPayday(bank);
            newPeriod();
          }
          for (final g in s.plan!.openGaps.where((p) => p.index > 0)) {
            await s.hold(g.key);
          }
          final free = s.plan!.safeToSpend;
          final spend = rnd.nextInt(4) == 0 ? free : free ~/ 5;
          bank -= spend;
          await s.spend(spend, essentials: false);
          final food = min(budget, perWeek ~/ 7);
          bank -= food;
          budget -= food;
          for (final b in bills) {
            if (b.due.between(today, today.addDays(1)).isNotEmpty) {
              bank -= b.amount;
            }
          }
          if (loan.due.between(today, today.addDays(1)).isNotEmpty &&
              (loanDays == null || today <= loanDays)) {
            bank -= loan.payment;
          }
          if (!warned) {
            expect(bank, greaterThanOrEqualTo(s.plan!.input.reserved),
                reason: 'u=$u $today');
          }
          tipsFor(s.facts!);
          pathFor(s.facts!);
          expect(open().data!.toJson(), s.data!.toJson());
        }
      }
      expect(periods, greaterThan(800));
    });
  });
}
