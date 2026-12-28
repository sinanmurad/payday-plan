import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:payday_plan/engine/advisor.dart';
import 'package:payday_plan/engine/brief.dart';
import 'package:payday_plan/engine/day.dart';
import 'package:payday_plan/engine/flow.dart';
import 'package:payday_plan/engine/ledger.dart';
import 'package:payday_plan/engine/money.dart';
import 'package:payday_plan/engine/planner.dart';
import 'package:payday_plan/engine/recurrence.dart';
import 'package:payday_plan/engine/talk.dart';
import 'package:payday_plan/services/plan_store.dart';
import 'package:payday_plan/widgets/horizon.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

/// SENKRON TESTİ: her işlemden sonra rakam tam gerektiği kadar değişmeli ve
/// bütün ekranlar aynı rakamı vermeli.
void main() {
  final lira = Money('TRY', 'tr');
  late Day today;
  late SharedPreferences prefs;
  PlanStore open() => PlanStore(prefs, today: () => today);

  Future<PlanStore> person({
    int balance = 3261000,
    List<Living> living = const [],
    List<Bill> bills = const [],
    int days = 21,
  }) async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    today = Day(2026, 12, 28);
    final s = open();
    await s.saveSetup(
      currency: 'TRY',
      balance: balance,
      paycheck: 8000000,
      pay: Recurrence(Repeat.monthly, today.addDays(days)),
      living: living,
      bills: bills,
    );
    return s;
  }

  Living daily(String id, Cat cat, int amount) => Living(
      id: id, name: id, cat: cat, amount: amount, every: Every.day,
      pay: Living.cash);

  /// Açıkken eksi: rakamın kendisi, sıfırda durmadan.
  int net(PlanStore s) => s.plan!.current.surplus;

  void same(PlanStore s, String why) {
    final p = s.plan!;
    if (p.current.openGap == 0) {
      expect(p.freeParts.fold(p.inAccount, (a, x) => a + x.amount),
          p.safeToSpend, reason: 'hesap kartı: $why');
    }
    expect(eveningValues(p).first, p.inAccount, reason: 'manzara: $why');
    // Yapay zekaya verilen rakam, ana ekrandakinin aynısı.
    final f = s.facts!;
    final t = talkOf(
        f,
        lira,
        briefOf(f, lira,
            question: '', cardsLeft: s.cardsLeft, livingNames: const {}),
        date: (d) => '$d',
        cardsLeft: s.cardsLeft);
    expect(t.values['account']!.$1.replaceAll(RegExp(r',\d\d$'), ''),
        lira.formatFloor(p.inAccount).replaceAll(RegExp(r',\d\d$'), ''),
        reason: 'yapay zeka hesap: $why');
    if (p.current.openGap == 0) {
      expect(t.fill('{free}'), contains(lira.formatFloor(p.safeToSpend)),
          reason: 'yapay zeka: $why');
      final left = todayLeft(p, s.data!.spends);
      if (left >= lira.unit) {
        expect(t.fill('{today}'), contains(lira.formatFloor(left)));
      }
    }
    for (final x in t.findings) {
      expect(t.fill(x), isNotNull, reason: x);
    }
    final again = PlanData.tryParse(jsonEncode(s.data!.toJson()))!;
    final q = Plan.build(again.inputAt(today), today);
    expect((q.safeToSpend, q.inAccount), (p.safeToSpend, p.inAccount),
        reason: 'kayıt: $why');
    expect(open().plan!.safeToSpend, p.safeToSpend, reason: 'açılış: $why');
  }

  group('smd\'nin bulduğu hatalar', () {
    test('iş yemeği 500 iken arkadaşlarla 1.000: tamamı serbest paradan',
        () async {
      final s = await person(living: [daily('Yemek', Cat.eatingOut, 50000)]);
      final before = s.plan!.safeToSpend;
      final account = s.plan!.inAccount;
      await s.spend(100000, essentials: false, cat: Cat.eatingOut);
      expect(s.plan!.safeToSpend, before - 100000);
      expect(s.plan!.inAccount, account - 100000);
      expect(s.data!.living.single.amount, 50000);
      expect(todayLeft(s.plan!, s.data!.spends), before ~/ 21 - 100000);
      same(s, 'yemek');
    });

    test('10 gün sonra eklenen gider geçmiş günler için düşmez', () async {
      final s = await person();
      today = today.addDays(10);
      final before = s.plan!.safeToSpend;
      final account = s.plan!.inAccount;
      await s.saveLiving(daily('Yemek', Cat.food, 50000));
      expect(before - s.plan!.safeToSpend, 11 * 50000);
      expect(s.plan!.inAccount, account);
      today = today.addDays(1);
      expect(s.plan!.inAccount, account - 50000);
      expect(before - s.plan!.safeToSpend, 11 * 50000);
      same(s, 'sonradan');
    });

    test('silinen gider iz bırakmaz, geçen günleri yerinde kalır', () async {
      final s = await person(living: [
        daily('Yemek', Cat.food, 50000),
        daily('Kahve', Cat.eatingOut, 10000),
      ]);
      await s.spend(20000, essentials: true, cat: Cat.eatingOut);
      today = today.addDays(3);
      final safe = s.plan!.safeToSpend;
      final account = s.plan!.inAccount;
      await s.removeLiving('Kahve');
      // 3 gün × 100 kahve gitti (200'ü yazılı); kalan 18 günü serbest.
      expect(s.plan!.inAccount, account);
      expect(s.plan!.safeToSpend, safe + 18 * 10000);
      same(s, 'kahve');
    });

    test('bugün farklı tuttu: yalnızca fark', () async {
      final s = await person(living: [daily('Yemek', Cat.food, 50000)]);
      final safe = s.plan!.safeToSpend;
      await s.setToday('Yemek', 70000);
      expect(s.plan!.safeToSpend, safe - 20000);
      await s.setToday('Yemek', 0);
      expect(s.plan!.safeToSpend, safe + 50000);
      await s.setToday('Yemek', 50000);
      expect(s.plan!.safeToSpend, safe);
      expect(s.data!.living.single.actual, isEmpty);
    });

    test('gün geçince güvenle harca değişmez, hesaptaki para iner', () async {
      final s = await person(living: [daily('Yemek', Cat.food, 50000)]);
      final safe = s.plan!.safeToSpend;
      final account = s.plan!.inAccount;
      for (var i = 1; i < 21; i++) {
        today = today.addDays(1);
        expect(s.plan!.safeToSpend, safe);
        expect(s.plan!.inAccount, account - i * 50000);
        final living = s.plan!.freeParts
            .firstWhere((x) => x.kind == FreeKind.living);
        expect(-living.amount, 50000 * s.plan!.daysLeft);
      }
    });

    test('ödenen faturanın günü aynı ay ikinci kez gelmez', () async {
      final due = Day(2026, 12, 28);
      final s = await person(bills: [bill('Kira', 100000, due)]);
      await s.markPaid(s.plan!.upcomingBills.single);
      expect(s.lastPaid('Kira'), due);
    });
  });

  test('rastgele 250 kişi, 12.000 işlem: her ekran aynı rakam', () async {
    const near = 300; // haftalık payların yuvarlanması
    for (var u = 0; u < 250; u++) {
      final rnd = Random(1000 + u);
      int money(int max) => (1 + rnd.nextInt(max)) * 100;
      final s = await person(
        balance: 1000000 + money(60000),
        days: 8 + rnd.nextInt(22),
        living: [
          daily('Yemek', Cat.food, money(600)),
          if (rnd.nextBool())
            Living(
                id: 'Market', name: '', cat: Cat.home, amount: money(3000),
                every: Every.week, pay: Living.cash),
        ],
        bills: [
          for (var i = 0; i < rnd.nextInt(4); i++)
            bill('F$i', money(3000), Day(2026, 12, 29 + rnd.nextInt(2)),
                Repeat.monthly),
        ],
      );
      var made = 0;
      for (var n = 0; n < 48; n++) {
        final why = 'kişi=$u işlem=$n';
        final d = s.data!;
        final was = net(s);
        final account = s.plan!.inAccount;
        final left = s.plan!.daysLeft;
        final open = [
          for (final x in d.spends)
            if (!x.auto && !x.living && x.id > d.checkAt) x,
        ];
        final list = [
          for (final x in d.living)
            if (x.every == Every.day &&
                !d.spends.any((y) =>
                    y.living && !y.auto && y.cat == x.cat && y.id > d.checkAt))
              x,
        ];
        // Bugünkü payı zaten sayılmış olanın bir günü eksiktir.
        bool done(Living x) =>
            x.actual[today] != null ||
            x.since != null && x.since! > today;
        int? want; // güvenle harcanandaki beklenen değişim
        int? moved = 0; // hesaptaki paradaki beklenen değişim
        switch (rnd.nextInt(11)) {
          case 0 || 1:
            final v = money(1500);
            await s.spend(v,
                essentials: false, cat: Cat.values[rnd.nextInt(11)]);
            want = -v;
            moved = -v;
          case 2 when open.isNotEmpty:
            final x = open[rnd.nextInt(open.length)];
            await s.removeSpend(x);
            want = x.amount;
            moved = x.amount;
          case 3 when open.isNotEmpty:
            final x = open[rnd.nextInt(open.length)];
            final v = money(1500);
            await s.editSpend(x, amount: v, cat: x.cat);
            want = x.amount - v;
            moved = want;
          case 4:
            final v = money(400);
            await s.saveLiving(daily('yeni${made++}',
                Cat.values[rnd.nextInt(11)], v));
            want = -v * left;
          case 5 when list.isNotEmpty:
            final x = list[rnd.nextInt(list.length)];
            await s.removeLiving(x.id);
            want = x.amount * left - (done(x) ? x.amount : 0);
          case 6 when list.isNotEmpty:
            final x = list[rnd.nextInt(list.length)];
            final v = money(600);
            await s.saveLiving(x.copyWith(amount: v));
            want = (x.amount - v) * (left - (done(x) ? 1 : 0));
          case 7 when list.isNotEmpty:
            final x = list[rnd.nextInt(list.length)];
            final v = rnd.nextInt(3) == 0 ? 0 : money(900);
            await s.setToday(x.id, v);
            want = x.since != null && x.since! > today
                ? 0
                : (x.actual[today] ?? x.amount) - v;
            moved = null;
          case 8:
            final plan = d.living.isEmpty
                ? null
                : d.living[rnd.nextInt(d.living.length)];
            if (plan == null) break;
            await s.spend(money(200), essentials: true, cat: plan.cat);
            moved = null;
          case 9:
            final v = max(0, account + money(3000) - money(3000));
            await s.setBalance(v);
            expect(s.plan!.inAccount, v, reason: why);
            moved = null;
          default:
            if (left <= 1) {
              today = today.addDays(1);
              await s.confirmPayday(s.plan!.estimatedBalance);
              moved = null;
            } else {
              today = today.addDays(1);
              want = 0;
              moved = null;
              expect(s.plan!.inAccount, lessThanOrEqualTo(account + near),
                  reason: why);
            }
        }
        if (want != null) {
          expect((net(s) - was - want).abs(), lessThanOrEqualTo(near),
              reason: 'güvenle harca $why want=$want got=${net(s) - was}');
        }
        if (moved != null) {
          expect((s.plan!.inAccount - account - moved).abs(),
              lessThanOrEqualTo(near),
              reason: 'hesap $why want=$moved '
                  'got=${s.plan!.inAccount - account}');
        }
        same(s, why);

        // Geri al: her şey birebir önceki hali.
        if (rnd.nextInt(6) == 0) {
          final now = s.data!;
          await s.restore(d);
          expect(jsonEncode(s.data!.toJson()), jsonEncode(d.toJson()));
          await s.restore(now);
        }

        // Analiz: son bakiyeden dünün sonuna kadar harcanan, hesaptan düşülen
        // ile aynı.
        final x = s.data!;
        final from = x.asOf;
        if (from < today &&
            !x.spends.any((y) => y.living && !y.auto && y.id > x.checkAt)) {
          final shown = flowOf(s.flowSource!, from, today).spending;
          final old = x.spends
              .where((y) =>
                  y.id <= x.checkAt &&
                  y.day >= from &&
                  y.day < today &&
                  (!y.auto || y.from == null || y.from! >= y.day))
              .fold(0, (a, y) => a + y.amount);
          final taken = s.plan!.livingSoFar -
              x.living.fold<int>(0, (a, y) => a + (y.actual[today] ?? 0)) +
              x.spends
                  .where((y) =>
                      y.id > x.checkAt &&
                      (y.auto
                          ? y.closed && (y.day < today || y.from! < today)
                          : y.day < today))
                  .fold(0, (a, y) => a + y.amount);
          expect((shown - old - taken).abs(), lessThanOrEqualTo(near),
              reason: 'analiz $why shown=$shown old=$old taken=$taken');
        }
      }
    }
  }, timeout: const Timeout(Duration(minutes: 4)));
}
