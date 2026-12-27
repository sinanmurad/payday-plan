import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:payday_plan/engine/day.dart';
import 'package:payday_plan/engine/planner.dart';
import 'package:payday_plan/engine/recurrence.dart';
import 'package:payday_plan/engine/reminders.dart';

import 'support.dart';

void main() {
  group('gün', () {
    test('ay sonu ve artık yıl', () {
      expect('${Day.clamped(2027, 2, 31)}', '2027-02-28');
      expect('${Day.clamped(2028, 2, 31)}', '2028-02-29');
      expect('${Day(2026, 12, 31).addDays(1)}', '2027-01-01');
      expect(Day.tryParse('2027-02-30'), isNull);
      expect(Day.tryParse('2027-02-28'), Day(2027, 2, 28));
    });
    test('yaz saati günü kaydırmaz', () {
      for (var i = 0; i < 800; i++) {
        final d = Day(2026, 1, 1).addDays(i);
        expect(Day.fromLocal(d.toLocal()), d);
      }
    });
  });

  group('tekrar', () {
    List<String> list(Recurrence r, Day a, Day b) =>
        r.between(a, b).map((d) => '$d').toList();

    test('ayın 31i her ay son güne çekilir, sonra 31e döner', () {
      expect(
        list(Recurrence(Repeat.monthly, Day(2027, 1, 31)), Day(2027, 1, 1),
            Day(2027, 6, 1)),
        ['2027-01-31', '2027-02-28', '2027-03-31', '2027-04-30', '2027-05-31'],
      );
    });
    test('iki haftada bir, başlangıçtan önce üretmez', () {
      final r = Recurrence(Repeat.biweekly, Day(2027, 1, 15));
      expect(list(r, Day(2027, 1, 1), Day(2027, 2, 13)),
          ['2027-01-15', '2027-01-29', '2027-02-12']);
      expect(r.firstAfter(Day(2027, 1, 15)), Day(2027, 1, 29));
      expect(r.firstAfter(Day(2027, 1, 28)), Day(2027, 1, 29));
    });
    test('ayda iki kez', () {
      final r = Recurrence(Repeat.semimonthly, Day(2027, 1, 15), secondDay: 31);
      expect(list(r, Day(2027, 1, 1), Day(2027, 3, 16)), [
        '2027-01-15', '2027-01-31', '2027-02-15', '2027-02-28', '2027-03-15', //
      ]);
    });
    test('ayda iki kez: 29 ve 31 Şubatta tek gün olur', () {
      final r = Recurrence(Repeat.semimonthly, Day(2027, 1, 29), secondDay: 31);
      expect(list(r, Day(2027, 2, 1), Day(2027, 3, 1)), ['2027-02-28']);
    });
    test('yılda bir 29 Şubat ve tek sefer', () {
      expect(
        list(Recurrence(Repeat.yearly, Day(2028, 2, 29)), Day(2029, 1, 1),
            Day(2030, 1, 1)),
        ['2029-02-28'],
      );
      final once = Recurrence(Repeat.once, Day(2027, 5, 5));
      expect(once.firstAfter(Day(2027, 5, 4)), Day(2027, 5, 5));
      expect(once.firstAfter(Day(2027, 5, 5)), isNull);
    });
  });

  group('plan', () {
    test('market payı tam paraya yukarı yuvarlanır', () {
      final i = sampleInput(essentials: 12000);
      final plan = Plan.build(
        PlanInput(
          balance: i.balance,
          asOf: i.asOf,
          paycheck: i.paycheck,
          pay: i.pay,
          nextPay: i.nextPay,
          essentialsPerWeek: 12000,
          unit: 100,
        ),
        sampleToday,
      );
      expect(plan.current.essentials, 5200);
      expect(plan.periods[1].essentials, 24000);
    });
    test('tasarımdaki örnek, market parası olmadan', () {
      final plan = Plan.build(sampleInput(), sampleToday);
      expect(plan.safeToSpend, 41200 - 6800 - 14600);
      expect(plan.daysLeft, 3);
      expect(plan.perDay, 6600);
      expect(plan.periods[1].free, 114000 - 13200 - 38900 - 6500);
      final gap = plan.openGaps.first;
      expect(gap.start, Day(2027, 1, 29));
      expect(gap.openGap, 28000);
      expect(gap.unpaidBills.single.bill.name, 'Rent');
      final fix = plan.fixFor(gap);
      expect(fix.steps.single.from.start, Day(2027, 1, 15));
      expect(fix.total, 28000);
      expect(fix.stillShort, 0);
    });

    test('market ve yakıt gün sayısıyla, yukarı yuvarlanarak ayrılır', () {
      final plan = Plan.build(sampleInput(essentials: 12000), sampleToday);
      expect(plan.current.essentials, 5143); // 120 × 3/7 = 51,428…
      expect(plan.periods[1].essentials, 24000);
      expect(plan.periods[1].free, 31400);
      final gap = plan.openGaps.first;
      expect(gap.openGap, 52000);
      final fix = plan.fixFor(gap);
      expect(fix.steps.map((s) => s.amount), [14657, 31400]);
      expect(fix.stillShort, 5943);
    });

    test('ayırma kabul edilince serbest azalır, açık kapanır', () {
      final plan = Plan.build(
          sampleInput(accepted: [Day(2027, 1, 29)]), sampleToday);
      final p1 = plan.periods[1];
      expect(p1.held, 28000);
      expect(p1.free, 27400);
      expect(plan.periods[2].openGap, 0);
      expect(plan.acceptedSteps[Day(2027, 1, 29)]!.single.amount, 28000);
    });

    test('maaştan önce yetmiyorsa sıfır, açık ilk dönemde', () {
      final plan = Plan.build(sampleInput(balance: 10000), sampleToday);
      expect(plan.safeToSpend, 0);
      expect(plan.openGaps.first.index, 0);
      expect(plan.current.openGap, 11400);
      expect(plan.current.unpaidBills.single.bill.name, 'Insurance');
      expect(plan.fixFor(plan.current).steps, isEmpty);
    });

    test('kapanmayan açık sonraki maaştan düşer', () {
      final plan = Plan.build(sampleInput(balance: 10000), sampleToday);
      expect(plan.current.openGap, 11400);
      expect(plan.periods[1].debt, 11400);
      expect(plan.periods[1].free, 55400 - 11400);
      expect(plan.periods[2].openGap, 28000);
      expect(plan.periods[3].debt, 28000);
    });

    test('eksi bakiye', () {
      final plan = Plan.build(sampleInput(balance: -5000), sampleToday);
      expect(plan.safeToSpend, 0);
      expect(plan.current.openGap, 26400);
    });

    test('vadesi geçen fatura hesaptan çıkmış sayılır, serbest değişmez', () {
      final a = Plan.build(sampleInput(), sampleToday);
      final b = Plan.build(sampleInput(), sampleToday.addDays(2));
      expect(b.safeToSpend, a.safeToSpend);
      expect(b.accountNow, 41200 - 6800);
      expect(b.upcomingBills.single.bill.name, 'Insurance');
      expect(b.daysLeft, 1);
    });

    test('maaş günü gelince onay ister ve bakiyeyi tahmin eder', () {
      final plan = Plan.build(sampleInput(), Day(2027, 1, 19));
      expect(plan.paydayDue, isTrue);
      expect(
          plan.estimatedBalance, 41200 - 6800 - 14600 + 114000 - 13200);
    });

    test('geciken maaş: dönem uzar, arada düşen faturalar eklenir', () {
      final i = sampleInput();
      final plan = Plan.build(
        PlanInput(
          balance: i.balance,
          asOf: i.asOf,
          paycheck: i.paycheck,
          pay: i.pay,
          nextPay: i.nextPay,
          delayedTo: Day(2027, 1, 19),
          bills: i.bills,
        ),
        Day(2027, 1, 15),
      );
      expect(plan.paydayDue, isFalse);
      expect(plan.nextPayday, Day(2027, 1, 19));
      expect(plan.safeToSpend, 41200 - 6800 - 14600 - 13200);
      expect(plan.periods[1].end, Day(2027, 1, 29));
    });

    test('market harcaması önce ayrılan paradan düşer', () {
      PlanInput withSpent(int ess, int other) {
        final i = sampleInput(essentials: 12000);
        return PlanInput(
          balance: i.balance,
          asOf: i.asOf,
          paycheck: i.paycheck,
          pay: i.pay,
          nextPay: i.nextPay,
          essentialsPerWeek: 12000,
          spentEssentials: ess,
          spentOther: other,
          bills: i.bills,
        );
      }

      int safe(int e, int o) =>
          Plan.build(withSpent(e, o), sampleToday).safeToSpend;
      expect(safe(0, 0), 14657);
      expect(safe(3000, 0), 14657);
      expect(safe(6143, 0), 13657); // bütçeyi 10 aşan kısım
      expect(safe(0, 4000), 10657);
    });
  });

  test('rastgele 3000 plan: ayrılan para gerçekten yetiyor', () {
    final rnd = Random(7);
    for (var n = 0; n < 3000; n++) {
      final today = Day(2027, 1, 1).addDays(rnd.nextInt(400));
      final repeat = [
        Repeat.weekly,
        Repeat.biweekly,
        Repeat.semimonthly,
        Repeat.monthly,
      ][rnd.nextInt(4)];
      final next = today.addDays(1 + rnd.nextInt(28));
      final pay = Recurrence(repeat, next, secondDay: 1 + rnd.nextInt(31));
      final bills = [
        for (var i = 0; i < rnd.nextInt(9); i++)
          bill('b$i', 1 + rnd.nextInt(90000), today.addDays(rnd.nextInt(60)),
              Repeat.values[rnd.nextInt(Repeat.values.length)]),
      ];
      PlanInput input(List<Day> accepted) => PlanInput(
            balance: rnd.nextInt(1) + 50000 + n * 13 % 90000,
            asOf: today,
            paycheck: 60000 + n * 37 % 200000,
            pay: pay,
            nextPay: next,
            essentialsPerWeek: n * 11 % 20000,
            bills: bills,
            accepted: accepted,
          );
      final base = Plan.build(input(const []), today);
      final keys = [
        for (final p in base.openGaps)
          if (p.index > 0) p.key,
      ];
      final plan = Plan.build(input(keys), today);

      // Dönemler boşluksuz ve sıralı.
      for (var i = 1; i < plan.periods.length; i++) {
        expect(plan.periods[i].start, plan.periods[i - 1].end);
        expect(plan.periods[i].end > plan.periods[i].start, isTrue);
      }
      // Ayrılan = kapatılan.
      final held = plan.periods.fold(0, (s, p) => s + p.held);
      final covered = plan.periods.fold(0, (s, p) => s + p.covered);
      expect(held, covered);
      for (final p in plan.periods) {
        expect(p.free, greaterThanOrEqualTo(0));
        expect(p.openGap, greaterThanOrEqualTo(0));
        expect(p.held, lessThanOrEqualTo(p.surplus > 0 ? p.surplus : 0));
      }
      expect(plan.safeToSpend, lessThanOrEqualTo(base.safeToSpend));
      expect(plan.perDay * plan.daysLeft,
          lessThanOrEqualTo(plan.safeToSpend));

      // Ekranda ve ekonomiste giden hesap kuruşu kuruşuna tutar.
      for (final (day, extra) in [(today, false), (today, true)]) {
        final i = input(keys);
        final p = extra
            ? Plan.build(
                PlanInput(
                  balance: i.balance + 30000,
                  asOf: i.asOf,
                  paycheck: i.paycheck,
                  pay: i.pay,
                  nextPay: i.nextPay,
                  essentialsPerWeek: i.essentialsPerWeek,
                  bills: i.bills,
                  accepted: i.accepted,
                  reserved: n * 7 % 20000,
                  incomes: [
                    bill('x', 5000 + n, today.addDays(1 + n % 9),
                        Repeat.monthly),
                  ],
                ),
                day)
            : plan;
        if (p.current.openGap > 0) continue;
        expect(
          p.freeParts.fold(p.accountNow, (sum, x) => sum + x.amount),
          p.safeToSpend,
          reason: 'hesap n=$n $extra',
        );
      }

      // Önizlemede gösterilen ile kabul edilince olan birebir aynı.
      for (final p in base.openGaps.where((p) => p.index > 0).take(2)) {
        final fix = base.fixFor(p);
        final after = Plan.build(input([p.key]), today);
        expect(
          (after.acceptedSteps[p.key] ?? const [])
              .map((s) => (s.from.index, s.amount)),
          fix.steps.map((s) => (s.from.index, s.amount)),
        );
        expect(after.periodFor(p.key)!.openGap, fix.stillShort);
      }

      // Gerçek hayat benzetimi: her dönem serbest paranın tamamı ilk gün
      // harcanır. Açık kalmadıysa kasa hiçbir gün eksiye düşmez.
      if (plan.openGaps.isEmpty) {
        var cash = 0;
        for (final p in plan.periods) {
          cash += p.income - p.free - p.essentials;
          expect(cash, greaterThanOrEqualTo(0), reason: 'n=$n');
          for (final b in p.bills) {
            cash -= b.bill.amount;
            expect(cash, greaterThanOrEqualTo(0), reason: 'n=$n ${b.key}');
          }
        }
      }

      // Hiçbir şey yapılmadan geçen günler serbesti değiştirmez.
      final later = today.addDays(rnd.nextInt(today.daysUntil(next)));
      expect(Plan.build(input(keys), later).safeToSpend, plan.safeToSpend);
    }
  });

  test('hatırlatmalar: maaş günleri, ayırma ve bir hafta önce uyarı', () {
    final open = remindersFor(Plan.build(sampleInput(), sampleToday));
    expect(open.any((r) => r.date <= sampleToday), isFalse);
    expect(
      open.where((r) => r.kind == ReminderKind.shortSoon).first.date,
      Day(2027, 1, 25),
    );
    final held = remindersFor(Plan.build(
        sampleInput(accepted: [Day(2027, 1, 29)]), sampleToday));
    expect(held.first.kind, ReminderKind.paydayHold);
    expect(held.first.date, Day(2027, 1, 15));
  });
}
