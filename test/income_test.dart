import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:payday_plan/engine/advisor.dart';
import 'package:payday_plan/engine/day.dart';
import 'package:payday_plan/engine/economist.dart';
import 'package:payday_plan/engine/flow.dart';
import 'package:payday_plan/engine/money.dart';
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
    today = Day(2027, 1, 5);
  });
  PlanStore open() => PlanStore(prefs, today: () => today);

  /// Maaş ayın 1'i, eş maaşı 15'i, kira 20'si.
  Future<PlanStore> couple({int balance = 100000, int rent = 150000}) async {
    final s = open();
    await s.saveSetup(
      currency: 'USD',
      balance: balance,
      paycheck: 200000,
      pay: Recurrence(Repeat.monthly, Day(2027, 2, 1)),
      bills: [
        bill('phone', 10000, Day(2027, 1, 10)),
        bill('rent', rent, Day(2027, 1, 20)),
      ],
      incomes: [bill('Asya', 120000, Day(2027, 1, 15))],
    );
    return s;
  }

  group('hafta sonu', () {
    List<String> list(Recurrence r, Day a, Day b) =>
        r.between(a, b).map((d) => '$d').toList();

    test('ayın son iş günü', () {
      // 31 Ocak 2027 pazar, 28 Şubat pazar, 31 Mart çarşamba.
      final r = Recurrence(Repeat.monthly, Day(2027, 1, 29),
          usualDay: 31, weekend: Weekend.before);
      expect(list(r, Day(2027, 1, 1), Day(2027, 6, 1)), [
        '2027-01-29', '2027-02-26', '2027-03-31', '2027-04-30', '2027-05-31', //
      ]);
      expect(r.firstAfter(Day(2027, 1, 29)), Day(2027, 2, 26));
      expect(Recurrence.tryParse(r.toJson())!.toJson(), r.toJson());
    });
    test('sonraki iş günü, ay değiştirse de', () {
      final r = Recurrence(Repeat.monthly, Day(2027, 1, 29),
          usualDay: 31, weekend: Weekend.after);
      expect(list(r, Day(2027, 1, 1), Day(2027, 4, 1)),
          ['2027-01-29', '2027-03-01', '2027-03-31']);
    });
    test('cuma-cumartesi tatili', () {
      // 27 Şubat 2027 cumartesi.
      final r = Recurrence(Repeat.monthly, Day(2027, 1, 27),
          weekend: Weekend.before, fridayOff: true);
      expect(r.firstAfter(Day(2027, 1, 27)), Day(2027, 2, 25));
    });
    test('resmî tatil: Türkiye, ABD, Suudi Arabistan', () {
      Day after(Recurrence r) => r.firstAfter(r.anchor)!;
      Recurrence r(Day a, Weekend w, String c, {bool fri = false}) =>
          Recurrence(Repeat.monthly, a,
              weekend: w, country: c, fridayOff: fri);
      // Kurban Bayramı 16-19 Mayıs 2027, 15'i cumartesi: önceki iş günü 14.
      expect(after(r(Day(2027, 4, 19), Weekend.before, 'TR')),
          Day(2027, 5, 14));
      expect(after(r(Day(2027, 4, 16), Weekend.after, 'TR')),
          Day(2027, 5, 20));
      // Bağımsızlık Günü pazara gelince pazartesi de tatil.
      expect(after(r(Day(2027, 6, 4), Weekend.after, 'US')),
          Day(2027, 7, 6));
      // Ramazan Bayramı 9-14 Mart 2027: 10 Mart yerine 8 Mart.
      final sa = after(r(Day(2027, 2, 10), Weekend.before, 'SA', fri: true));
      expect(sa, Day(2027, 3, 8));
      // Bilinmeyen ülke yalnızca hafta sonunu atlar.
      expect(after(r(Day(2027, 4, 19), Weekend.before, 'XX')),
          Day(2027, 5, 19));
    });
    test('ülke paradan ve telefonun bölgesinden bulunur', () {
      expect(payCountry('EUR', 'DE'), 'DE');
      expect(payCountry('EUR', 'TR'), isNull);
      expect(payCountry('TRY', 'US'), 'TR');
      expect(payCountry('USD', 'EC'), 'EC');
      expect(payCountry('USD', 'TR'), 'US');
      expect(payCountry('CHF', null), 'CH');
      for (final c in supportedCurrencies) {
        final x = payCountry(c, null);
        if (c != 'EUR') expect(x, isNotNull, reason: c);
      }
    });
    test('tatillerle hiçbir maaş kaybolmaz, sırası bozulmaz', () {
      for (final c in ['TR', 'US', 'GB', 'SA', 'JP', 'KR', 'BR']) {
        for (var i = 0; i < 120; i++) {
          final a = Day(2027, 1, 1).addDays(i * 3);
          for (final rep in [
            Repeat.weekly, Repeat.biweekly, Repeat.semimonthly, //
            Repeat.monthly, Repeat.fourweekly,
          ]) {
            for (final w in [Weekend.before, Weekend.after]) {
              final shifted = Recurrence(rep, a,
                  weekend: w, country: c, fridayOff: c == 'SA');
              final plain = Recurrence(rep, a);
              final to = a.addDays(700);
              final x = shifted.between(a, to), y = plain.between(a, to);
              for (var j = 1; j < x.length; j++) {
                expect(x[j] > x[j - 1], isTrue);
              }
              // Haftalıkta iki maaş aynı iş gününe düşebilir.
              expect((x.length - y.length).abs(),
                  lessThanOrEqualTo(rep == Repeat.weekly ? 14 : 1),
                  reason: '$c $a $rep $w');
            }
          }
        }
      }
    });
    test('dört haftada bir', () {
      final r = Recurrence(Repeat.fourweekly, Day(2027, 1, 8));
      expect(list(r, Day(2027, 1, 1), Day(2027, 4, 3)),
          ['2027-01-08', '2027-02-05', '2027-03-05', '2027-04-02']);
    });
    test('her gün ve kuralda yakın iki maaş çıkmaz', () {
      for (var i = 0; i < 366; i++) {
        final a = Day(2027, 1, 1).addDays(i);
        for (final w in Weekend.values) {
          for (final u in [1, 15, 28, 30, 31]) {
            final r = Recurrence(Repeat.monthly, a, usualDay: u, weekend: w);
            final d = r.between(a, a.addDays(400));
            expect(d.first >= a, isTrue);
            for (var j = 1; j < d.length; j++) {
              expect(d[j - 1].daysUntil(d[j]), greaterThan(8));
            }
            // Parça parça sormak bütünü verir.
            expect([
              for (var k = 0; k < 400; k += 20)
                ...r.between(a.addDays(k), a.addDays(k + 20)),
            ], d);
          }
        }
      }
    });
  });

  test('ikinci maaş gelmeden harcanamaz ama kirayı karşılar', () async {
    final s = await couple();
    final p = s.plan!;
    // 1.000 + 1.200 − 100 − 1.500 = 600 kalır; eş maaşından önce en çok 900.
    expect(p.openGaps, isEmpty);
    expect(p.current.left, 60000);
    expect(p.safeToSpend, 60000);
    // Şubat: 2.000 + 1.200 − 100 − 1.500.
    expect(p.periods[1].left, 160000);
    expect(p.periods[1].free, 160000);
    final low = await couple(rent: 50000);
    // Sonunda 1.600 kalır ama bugün yalnızca 900 var.
    expect(low.plan!.current.left, 160000);
    expect(low.plan!.safeToSpend, 90000);
    expect(monthOf(s.facts!).income, 320000);
  });

  test('ikinci maaştan önceki fatura ona güvenmez', () async {
    final s = await couple(balance: 5000);
    final p = s.plan!;
    expect(p.safeToSpend, 0);
    expect(p.current.openGap, 35000);
    expect(p.current.unpaidBills.map((b) => b.bill.name), ['phone', 'rent']);
    final t = await couple(balance: 5000, rent: 50000);
    // Ay sonunda para var, 10 Ocak'ta 50 eksik.
    expect(t.plan!.current.openGap, 5000);
    expect(t.plan!.current.unpaidBills.single.bill.name, 'phone');
    expect(t.plan!.periods[1].debt, 0);
  });

  test('geldi mi: onaylanınca eklenir, onaylanmazsa sayılmaz', () async {
    final s = await couple();
    today = Day(2027, 1, 16);
    expect(s.plan!.current.extras, isEmpty);
    expect(s.plan!.current.openGap, 60000);
    final tip = tipsFor(s.facts!).first;
    expect(tip.kind, TipKind.income);
    await s.receive(tip.due!, 115000);
    await s.receive(tip.due!, 115000);
    expect(s.plan!.accountNow, 100000 - 10000 + 115000);
    expect(s.plan!.openGaps, isEmpty);
    expect(tipsFor(s.facts!).any((t) => t.kind == TipKind.income), isFalse);
    final f = flowOf(s.flowSource!, Day(2027, 1, 1), Day(2027, 2, 1));
    expect(f.income, 115000);
    expect(
        flowOf(s.flowSource!, Day(2027, 2, 1), Day(2027, 3, 1)).income, 320000);
    expect(open().data!.toJson(), s.data!.toJson());
  });

  test('bakiye kontrolünde "içinde" denince harcama uydurulmaz', () async {
    final s = await couple();
    today = Day(2027, 1, 16);
    final key = s.incomesDue.single.key;
    await s.setBalance(205000, arrived: {key});
    expect(s.data!.lastDiff, -5000);
    expect(s.incomesDue, isEmpty);
    expect(s.plan!.accountNow, 205000);
  });

  test('yıllık ikramiye olağan aya girmez ama geldiği dönemde görünür',
      () async {
    final s = await couple();
    final d = s.data!;
    await s.saveSetup(
      currency: 'USD',
      balance: d.balance,
      paycheck: d.paycheck,
      pay: d.pay,
      bills: d.bills,
      incomes: [
        ...d.incomes,
        bill('bonus', 500000, Day(2027, 2, 10), Repeat.yearly),
      ],
    );
    expect(monthOf(s.facts!).income, 320000);
    expect(s.plan!.periods[1].left, 660000);
    expect(s.plan!.periods[1].free, lessThan(660000));
  });

  test('yedek: aynen geri gelir, bozuk dosya hiçbir şeyi değiştirmez',
      () async {
    final s = await couple();
    await s.spend(1000, essentials: false);
    final text = s.exportText()!;
    final before = jsonEncode(s.data!.toJson());
    for (final bad in [
      '', 'x', '[]', '{}', '{"app":"saldovero"}', //
      '{"app":"saldovero","v":1,"plan":{}}',
      text.replaceFirst('saldovero', 'baska'),
      text.replaceFirst('"USD"', '"XXX"'),
      text.replaceFirst('"paycheck":200000', '"paycheck":-5'),
      text.replaceFirst('"paycheck":200000', '"paycheck":9000000000000000000'),
      text.substring(0, text.length ~/ 2),
    ]) {
      expect(await s.importText(bad), isFalse, reason: bad);
      expect(jsonEncode(s.data!.toJson()), before);
    }
    await s.eraseAll();
    expect(await s.importText(text), isTrue);
    expect(jsonEncode(s.data!.toJson()), before);
    expect(jsonEncode(open().data!.toJson()), before);
  });

  test('150 kullanıcı, 200 gün: iki üç gelirle uyarısız eksiye düşmez',
      () async {
    final rnd = Random(53);
    var arrivals = 0;
    for (var u = 0; u < 150; u++) {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      final start = Day(2027, 1, 1).addDays(rnd.nextInt(300));
      today = start;
      final s = open();
      final check = 100000 + rnd.nextInt(150000);
      final anchor = start.addDays(1 + rnd.nextInt(20));
      final pay = Recurrence(
          const [
            Repeat.monthly, Repeat.fourweekly, Repeat.biweekly, //
          ][rnd.nextInt(3)],
          anchor,
          weekend: Weekend.values[rnd.nextInt(3)]);
      final incomes = [
        for (var i = 0; i < 1 + rnd.nextInt(2); i++)
          bill('i$i', 10000 + rnd.nextInt(120000),
              start.addDays(rnd.nextInt(30)),
              const [
                Repeat.monthly, Repeat.weekly, Repeat.once, Repeat.yearly, //
              ][rnd.nextInt(4)]),
      ];
      final bills = [
        for (var i = 0; i < 4; i++)
          bill('b$i', 1000 + rnd.nextInt(50000),
              start.addDays(rnd.nextInt(40))),
      ];
      var bank = rnd.nextInt(150000);
      await s.saveSetup(
        currency: 'USD',
        balance: bank,
        paycheck: check,
        pay: pay,
        bills: bills,
        incomes: incomes,
      );
      var warned = s.plan!.current.openGap > 0;
      for (var n = 0; n < 200; n++) {
        today = start.addDays(n);
        if (n > 0 && s.plan!.paydayDue) {
          bank += check;
          await s.confirmPayday(bank);
          warned = s.plan!.current.openGap > 0;
        }
        // Gelirler bazen hiç gelmez: o zaman uyarı çıkmalı.
        for (final x in s.incomesDue.where((x) => x.date == today)) {
          if (rnd.nextInt(6) > 0) {
            final got = x.bill.amount - rnd.nextInt(x.bill.amount ~/ 4);
            bank += got;
            await s.receive(x, got);
            arrivals++;
          }
        }
        warned = warned || s.plan!.current.openGap > 0;
        for (final g in s.plan!.openGaps.where((p) => p.index > 0)) {
          await s.hold(g.key);
        }
        final free = s.plan!.safeToSpend;
        expect(free, greaterThanOrEqualTo(0));
        final spend = rnd.nextInt(4) == 0 ? free : free ~/ 5;
        bank -= spend;
        await s.spend(spend, essentials: false);
        for (final b in bills) {
          if (b.due.between(today, today.addDays(1)).isNotEmpty) {
            bank -= b.amount;
          }
        }
        if (!warned) {
          expect(bank, greaterThanOrEqualTo(0), reason: 'u=$u n=$n $today');
        }
        tipsFor(s.facts!);
        reportFor(s.facts!);
        for (final p in s.plan!.periods) {
          expect(p.left, greaterThanOrEqualTo(p.free));
        }
      }
    }
    expect(arrivals, greaterThan(500));
  });
}
