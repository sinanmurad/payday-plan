import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:payday_plan/engine/advisor.dart';
import 'package:payday_plan/engine/cards.dart';
import 'package:payday_plan/engine/day.dart';
import 'package:payday_plan/engine/economist.dart';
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

  CreditCard card({
    int statement = 100000,
    int part = 0,
    int rate = 0,
    Day? due,
    Day? asOf,
  }) =>
      CreditCard(
        id: 'c',
        name: 'Card',
        statement: statement,
        statementDue: due ?? Day(2027, 1, 20),
        due: Recurrence(Repeat.monthly, due ?? Day(2027, 1, 20)),
        asOf: asOf ?? Day(2026, 12, 25),
        part: part,
        rateBps: rate,
      );
  CardLoad load({
    int perMonth = 0,
    List<Spend> spends = const [],
    List<Bill> bills = const [],
  }) =>
      CardLoad(
        card: 'c',
        living: [
          if (perMonth > 0)
            Living(
                id: 'x',
                name: '',
                cat: Cat.food,
                amount: perMonth,
                every: Every.month,
                pay: 'c'),
        ],
        bills: bills,
        spends: spends,
        unit: 100,
      );
  List<int> pays(CreditCard c, CardLoad l) =>
      c.dues(Day(2027, 4, 1), l).map((x) => x.pay).toList();

  group('ekstre', () {
    test('yazılı gider ekstreyi büyütmez; ekstre yoksa tahmin olur', () {
      expect(pays(card(), load(perMonth: 60000)), [100000, 100000, 100000]);
      expect(pays(card(), load(perMonth: 150000)), [100000, 100000, 100000]);
      expect(pays(card(statement: 0), load(perMonth: 150000)),
          [150000, 150000, 150000]);
    });

    test('kesilmişse yazılan rakam kesindir', () {
      final c = card(asOf: Day(2027, 1, 12));
      expect(c.exact, isTrue);
      expect(pays(c, load(perMonth: 150000)), [100000, 100000, 100000]);
    });

    test('harcama, kesim gününe göre doğru ekstreye girer', () {
      Spend s(int id, Day d) =>
          Spend(id: id, day: d, amount: 5000, cat: Cat.fun, card: 'c');
      expect(pays(card(), load(spends: [s(1, Day(2027, 1, 10))])),
          [105000, 100000, 100000]);
      expect(pays(card(), load(spends: [s(1, Day(2027, 1, 11))])),
          [100000, 105000, 100000]);
      expect(card().dueFor(Day(2027, 1, 10)), Day(2027, 1, 20));
      expect(card().dueFor(Day(2027, 1, 11)), Day(2027, 2, 20));
    });

    test('bir kısmı ödenince kalan faiziyle devreder', () {
      final c = card(part: 30000, rate: 2400);
      final d = c.dues(Day(2027, 4, 1), load(perMonth: 20000));
      expect(d.map((x) => x.billed), [100000, 91400, 82628]);
      expect(d.map((x) => x.pay), [30000, 30000, 30000]);
      expect(c.growth(load(perMonth: 20000)), 20000 + 1400 - 30000);
      expect(c.growth(load(perMonth: 40000)), 11400);
      expect(c.holdSteady(load(perMonth: 40000), 100), 42000);
    });

    test('kısmi ödeme borç bitince durur', () {
      expect(pays(card(part: 60000), load()), [60000, 40000, 0]);
    });

    test('kesim günü ayın kaçıysa aradaki gün', () {
      expect(closeDaysFor(Day(2027, 1, 20), 10), 10);
      expect(closeDaysFor(Day(2027, 1, 5), 25), 11);
      expect(closeDaysFor(Day(2027, 3, 5), 31), 5);
    });

    test('karta benzeyen adlar', () {
      for (final n in [
        'Kredi kartı', 'Göknur kredi kartı', 'KREDİ KARTI', 'Visa', //
        'Credit card', 'Tarjeta', 'Kreditkarte',
      ]) {
        expect(looksLikeCard(n), isTrue, reason: n);
      }
      for (final n in ['Kira', 'Elektrik', 'Rent', 'Kredi', 'Loan']) {
        expect(looksLikeCard(n), isFalse, reason: n);
      }
    });

    test('kayıt ve okuma aynı', () {
      final c = card(part: 100, rate: 2400);
      expect(CreditCard.tryParse(c.toJson())!.toJson(), c.toJson());
      expect(CreditCard.tryParse({'id': 'x'}), isNull);
    });
  });

  group('smd örneği', () {
    test('önce soru sorulur; nakitse aylık açık ve çözümü', () async {
      final s = open();
      await saveSmd(s);
      expect(tipsFor(s.facts!).first.kind, TipKind.askPay);
      await s.payWith(Living.cash);
      final f = s.facts!;
      final r = reportFor(f);
      // 80.000 − 65.000 − 33.068
      expect(r.month.income, 8000000);
      expect(r.month.bills, 6500000);
      expect(r.month.living, 3306800);
      expect(r.month.left, -1806800);
      expect(r.health, Health.deficit);
      expect(tipsFor(f).first.kind, TipKind.deficit);
      expect(tipsFor(f).any((t) => t.kind == TipKind.moveBill), isFalse);
      expect(r.cuts.map((c) => c.item.id).take(2), ['yemek', 'sigara']);
      expect(r.cuts.first.to, 25000);
      expect(r.cuts.fold(0, (a, c) => a + c.saves) + r.still, 1806800);
      expect(r.sixMonths, 1806800 * 6);
    });

    test('kartlaysa aynı para iki kez sayılmaz', () async {
      final s = open();
      await saveSmd(s);
      final before = s.plan!;
      expect(before.current.essentials, greaterThan(2600000));
      await s.payWith('k1');
      expect(s.data!.cards.map((c) => c.id), ['k1', 'k2']);
      expect(s.data!.bills.length, 7);
      final p = s.plan!;
      expect(p.current.essentials, 0);
      expect(p.safeToSpend, 3000000);
      final r = reportFor(s.facts!);
      // Yazılı giderler 35.000'lik kart ödemesinin içindedir.
      expect(r.month.cards, 3500000);
      expect(r.month.left, 8000000 - 3000000 - 3500000);
      expect(r.health, Health.good);
      expect(open().data!.toJson(), s.data!.toJson());
    });
  });

  test('kartla harcama hesaba dokunmaz, ekstreye eklenir', () async {
    final s = open();
    await saveSmd(s, pay: 'k1');
    int cardPay(int i) => s.plan!.periods
        .expand((p) => p.bills)
        .where((b) => b.bill.id == 'card:k2')
        .elementAt(i)
        .bill
        .amount;
    final safe = s.plan!.safeToSpend;
    final first = cardPay(0);
    await s.spend(120000, essentials: false, card: 'k2');
    expect(s.plan!.safeToSpend, safe);
    expect(cardPay(0), first + 120000);
    await s.removeSpend(s.data!.spends.single);
    expect(cardPay(0), first);
    await s.spend(300000, essentials: false, card: 'k2', parts: 3);
    expect([cardPay(0), cardPay(1)], [first + 100000, first + 100000]);
    expect(todayLeft(s.plan!, s.data!.spends), s.plan!.perDay);
    final buy = checkBuy(s.plan!, 9000000,
        card: s.data!.cards.first);
    expect(buy.verdict, Verdict.no);
  });

  /// İkinci karta limit yazar.
  Future<void> withLimit(PlanStore s) {
    final c = s.data!.cards.firstWhere((c) => c.id == 'k2');
    return s.saveCard(CreditCard(
        id: c.id,
        name: c.name,
        statement: c.statement,
        statementDue: c.statementDue,
        due: c.due,
        asOf: c.asOf,
        limit: 5000000,
        free: 3000000));
  }

  test('karttan ödenen fatura limitten düşer, maaştan değil', () async {
    final s = open();
    await saveSmd(s, pay: 'k1');
    await withLimit(s);
    int left() => s.cardsLeft['k2']!;
    int cardsPay() => s.plan!.periods[1].bills
        .where((b) => CreditCard.isCardBill(b.bill))
        .fold(0, (a, b) => a + b.bill.amount);
    final d = s.data!;
    await s.saveSetup(
      currency: d.currency,
      balance: d.balance,
      paycheck: d.paycheck,
      pay: d.pay,
      living: d.living,
      cards: d.cards,
      bills: [
        for (final b in d.bills)
          b.id == 'Telefon' ? b.copyWith(pay: () => Living.anyCard) : b,
      ],
    );
    expect(cardsPay(), 3500000);
    expect(reportFor(s.facts!).month.cards, 3500000);
    expect(left(), 3000000);
    final account = s.plan!.accountNow;
    final before = s.data!;
    final due = s.billsAhead.firstWhere((b) => b.bill.id == 'Telefon');
    await s.markPaid(due, amount: 200000, card: 'k2');
    expect(left(), 2800000);
    expect(s.plan!.accountNow, account);
    expect(cardsPay(), 3500000);
    expect(s.billsAhead.any((b) => b.bill.id == 'Telefon'), isFalse);
    // İki kez basmak iki kez düşmez.
    await s.markPaid(due, amount: 200000, card: 'k2');
    expect(left(), 2800000);
    expect(open().data!.toJson(), s.data!.toJson());
    // Geri alma ve kaydı silme aynı sonucu verir.
    final after = s.data!;
    await s.restore(before);
    expect(left(), 3000000);
    await s.restore(after);
    await s.removeSpend(s.data!.spends.single);
    expect(left(), 3000000);
    expect(s.billsAhead.any((b) => b.bill.id == 'Telefon'), isTrue);
    await s.restore(after);
    // Kart ödenince limit geri açılır, bir kez.
    today = today.addDays(24);
    await s.confirmPayday(8000000);
    today = today.addDays(3);
    expect(left(), 4300000);
    await s.setBalance(3000000);
    expect(left(), 4300000);
    // Kartla alışveriş limitten düşer, taksitte tamamı.
    await s.spend(300000, essentials: false, card: 'k2', parts: 3);
    expect(left(), 4000000);
  });

  test('geçmiş fatura, sonradan yazılan limitten ikinci kez düşmez', () async {
    final s = open();
    await saveSmd(s, pay: 'k1');
    final phone = s.data!.bills.firstWhere((b) => b.id == 'Telefon');
    // Son ödeme günü beş gün önceydi, limit bugün yazıldı.
    await s.setFree('k2', 0);
    await withLimit(s);
    await s.setFree('k2', 100000);
    final due = DueBill(phone, s.today.addDays(-5));
    final card = s.data!.cards.firstWhere((c) => c.id == 'k2');
    expect(card.counts(due.date, s.today), isTrue);
    expect(card.counts(s.today, s.today), isFalse);
    final account = s.plan!.accountNow;
    await s.markPaid(due, amount: 250000, card: 'k2', counted: true);
    expect(s.cardsLeft['k2'], 100000);
    expect(s.plan!.accountNow, account);
    expect(open().data!.toJson(), s.data!.toJson());
    // Kayıt silinince limit şişmez.
    await s.removeSpend(s.data!.spends.single);
    expect(s.cardsLeft['k2'], 100000);
  });

  test('hesaptan ödenecek fatura kartla ödenirse ekstre büyür', () async {
    final s = open();
    await saveSmd(s, pay: 'k1');
    final due = s.billsAhead.firstWhere((b) => b.bill.id == 'Dogalgaz');
    final account = s.plan!.accountNow;
    int sum() => s.plan!.periods
        .expand((p) => p.bills)
        .where((b) => b.date <= due.date || CreditCard.isCardBill(b.bill))
        .where((b) => b.date <= due.date.addDays(35))
        .fold(0, (a, b) => a + b.bill.amount);
    final before = sum();
    await s.markPaid(due, card: 'k2');
    expect(s.plan!.accountNow, account);
    expect(sum(), before);
  });

  test('aynı kart hem kart hem fatura: uyarı ve silme', () async {
    expect(sameCard('Oğuzhan', 'Oğuzhan kredi kartı'), isTrue);
    expect(sameCard('oğuzhan ', 'Oğuzhan'), isTrue);
    expect(sameCard('Ziraat kredi', 'Ziraat kredi kartı'), isFalse);
    expect(sameCard('Kredi', 'Kredi kartı'), isFalse);
    expect(sameCard('Kira', 'Kredi kartı'), isFalse);
    final s = open();
    await saveSmd(s, pay: 'k1');
    final d = s.data!;
    await s.saveSetup(
      currency: d.currency,
      balance: d.balance,
      paycheck: d.paycheck,
      pay: d.pay,
      living: d.living,
      cards: d.cards,
      bills: [
        ...d.bills,
        bill('Kredi kartı 2', 1500000, today.addDays(26)),
      ],
    );
    final tip = tipsFor(s.facts!).first;
    expect(tip.kind, TipKind.twice);
    await s.removeBill(tip.bill!.id);
    expect(tipsFor(s.facts!).any((t) => t.kind == TipKind.twice), isFalse);
    expect(s.data!.bills.length, 7);
  });

  test('maaş: tek seferlik, zam, eksik yatan', () async {
    final s = open();
    await saveSmd(s, pay: 'k1');
    List<int> income() =>
        s.plan!.periods.skip(1).map((p) => p.income).toList();
    expect(income().take(2), [8000000, 8000000]);
    await s.setPay(s.plan!.periods[1].key, 9500000, onward: false);
    expect(income().take(2), [9500000, 8000000]);
    await s.setPay(s.plan!.periods[2].key, 10000000, onward: true);
    expect(income()[1], 10000000);
    expect(income().last, 10000000);
    expect(s.data!.paycheck, 8000000);
    today = today.addDays(24);
    await s.confirmPayday(12000000, received: 9000000);
    // Beklenen 95.000, yatan 90.000.
    expect(s.data!.lowPay, 9000000);
    expect(income().first, 10000000);
    expect(open().data!.toJson(), s.data!.toJson());
    final f = tipsFor(s.facts!).firstWhere((t) => t.kind == TipKind.lowPay);
    expect((f.amount, f.amount2), (9000000, 10000000));
    await s.setBasePay(9000000);
    expect(income().toSet(), {9000000});
    expect(tipsFor(s.facts!).any((t) => t.kind == TipKind.lowPay), isFalse);
  });

  test('ekstre kesilince sorulur, gerçek rakam geçer', () async {
    final s = open();
    await saveSmd(s, pay: Living.cash);
    await s.saveCard(card(statement: 100000, asOf: today));
    expect(s.data!.cards.single.waiting(today), isNull);
    today = Day(2027, 1, 11);
    expect(tipsFor(s.facts!).any((t) => t.kind == TipKind.statement), isTrue);
    await s.setStatement('c', 140000);
    expect(tipsFor(s.facts!).any((t) => t.kind == TipKind.statement), isFalse);
    expect(
        s.plan!.periods
            .expand((p) => p.bills)
            .firstWhere((b) => b.bill.id == 'card:c')
            .bill
            .amount,
        140000);
  });

  test('ödendi işareti karta çevrilince kaybolmaz', () async {
    final s = open();
    await saveSmd(s);
    final due = s.plan!.periods[1].bills.firstWhere((b) => b.bill.id == 'k1');
    await s.markPaid(due);
    await s.payWith('k1');
    expect(
        s.plan!.periods[1].bills.any((b) => b.bill.id == 'card:k1'), isFalse);
    expect(s.plan!.accountNow, 1000000);
  });

  test('kart silinince giderler yeniden sorulur, plan temkinli kalır',
      () async {
    final s = open();
    await saveSmd(s, pay: 'k1');
    await s.removeCard('k1');
    expect(s.data!.living.every((x) => x.pay == null), isTrue);
    expect(s.plan!.current.essentials, greaterThan(2600000));
  });

  test('karttan çekilen fatura hesaptan ayrıca düşmez', () async {
    final s = open();
    await saveSmd(s, pay: 'k1');
    final d = s.data!;
    final before = reportFor(s.facts!).month;
    await s.saveSetup(
      currency: d.currency,
      balance: d.balance,
      paycheck: d.paycheck,
      pay: d.pay,
      living: d.living,
      bills: [
        for (final b in d.bills)
          b.id == 'Telefon' ? b.copyWith(pay: () => 'k2') : b,
      ],
    );
    final after = reportFor(s.facts!).month;
    expect(after.bills, before.bills - 500000);
    expect(after.cards, before.cards);
    expect(
        s.plan!.periods
            .expand((p) => p.bills)
            .any((b) => b.bill.id == 'Telefon'),
        isFalse);
  });

  test('120 kart kullanıcısı, 200 gün: banka uyarısız eksiye düşmez',
      () async {
    final rnd = Random(41);
    var paidCards = 0;
    for (var u = 0; u < 120; u++) {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      final start = Day(2027, 1, 1).addDays(rnd.nextInt(300));
      today = start;
      final s = open();
      final check = 150000 + rnd.nextInt(150000);
      final perDay = (1 + rnd.nextInt(30)) * 100;
      final rent = 10000 + rnd.nextInt(40000);
      final rentDue =
          Recurrence(Repeat.monthly, start.addDays(1 + rnd.nextInt(28)));
      var bank = 50000 + rnd.nextInt(100000);
      final cardDue =
          Recurrence(Repeat.monthly, start.addDays(12 + rnd.nextInt(16)));
      const close = 10;
      // Kurulumda karttaki gerçek borç biliniyor.
      final toClose = start.daysUntil(cardDue.anchor.addDays(-close)) + 1;
      // Olağan bir ay: ilk ekstre de tam aylıktır.
      var owed = perDay * (31 - toClose) + rnd.nextInt(20000);
      await s.saveSetup(
        currency: 'USD',
        balance: bank,
        paycheck: check,
        pay: Recurrence(rnd.nextBool() ? Repeat.monthly : Repeat.biweekly,
            start.addDays(1 + rnd.nextInt(14))),
        living: [
          Living(
              id: 'f',
              name: '',
              cat: Cat.food,
              amount: perDay,
              every: Every.day,
              pay: 'c'),
        ],
        bills: [
          Bill(id: 'rent', name: 'rent', amount: rent, due: rentDue),
        ],
        cards: [
          CreditCard(
              id: 'c',
              name: 'c',
              statement: owed + perDay * toClose,
              statementDue: cardDue.anchor,
              due: cardDue,
              asOf: start),
        ],
      );
      var billed = 0;
      var warned = s.plan!.current.openGap > 0;
      for (var n = 0; n < 200; n++) {
        today = start.addDays(n);
        if (n > 0 && s.plan!.paydayDue) {
          bank += check;
          await s.confirmPayday(bank);
          warned = s.plan!.current.openGap > 0;
        }
        final c = s.data!.cards.single;
        if (c.waiting(today) != null) {
          await s.setStatement('c', billed);
          warned = warned || s.plan!.current.openGap > 0;
        }
        for (final g in s.plan!.openGaps.where((p) => p.index > 0)) {
          await s.hold(g.key);
        }
        // Serbest parayı nakit harcar, arada kartla fazladan alır.
        final free = s.plan!.safeToSpend;
        final spend = rnd.nextInt(5) == 0 ? free : free ~/ 6;
        bank -= spend;
        await s.spend(spend, essentials: false);
        owed += perDay;
        if (rnd.nextInt(12) == 0) {
          final extra = 100 * (1 + rnd.nextInt(60));
          owed += extra;
          await s.spend(extra, essentials: false, card: 'c');
          // Sonradan alınan, bu dönemi aşarsa uyarı çıkar.
          warned = warned || s.plan!.current.openGap > 0;
        }
        if (rentDue.between(today, today.addDays(1)).isNotEmpty) bank -= rent;
        if (cardDue.between(today, today.addDays(1)).isNotEmpty) {
          bank -= billed;
          billed = 0;
          paidCards++;
        }
        if (cardDue
            .between(today.addDays(close), today.addDays(close + 1))
            .isNotEmpty) {
          billed = owed;
          owed = 0;
        }
        if (!warned) {
          expect(bank, greaterThanOrEqualTo(0), reason: 'u=$u n=$n $today');
        }
        reportFor(s.facts!);
        pathFor(s.facts!);
      }
    }
    expect(paidCards, greaterThan(600));
  });
}
