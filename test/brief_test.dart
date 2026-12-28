import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:payday_plan/engine/brief.dart';
import 'package:payday_plan/engine/command.dart';
import 'package:payday_plan/engine/recurrence.dart';
import 'package:payday_plan/engine/reply.dart';
import 'package:payday_plan/engine/advisor.dart';
import 'package:payday_plan/engine/day.dart';
import 'package:payday_plan/engine/habits.dart';
import 'package:payday_plan/engine/talk.dart';
import 'package:payday_plan/engine/ledger.dart';
import 'package:payday_plan/engine/money.dart';
import 'package:payday_plan/services/plan_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

void main() {
  late PlanStore store;
  final money = Money('TRY', 'tr');
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = PlanStore(await SharedPreferences.getInstance(),
        today: () => Day(2026, 12, 26));
    await saveSmd(store, card: 'Axess Murat', pay: 'k1');
    await store.spend(45000,
        essentials: false, cat: Cat.food, note: 'gizli not');
  });
  Brief brief(String q) => briefOf(store.facts!, money,
      question: q,
      cardsLeft: store.cardsLeft,
      livingNames: const {'sigara': 'Sigara'});
  Talk talk([List<Object?> calc = const []]) =>
      talkOf(store.facts!, money, brief('x'),
          date: (d) => '$d', cardsLeft: store.cardsLeft, calc: calc);

  test('adlar ve notlar özete girmez, özet küçüktür', () {
    final text = jsonEncode(brief('Doğalgazı ne yapayım?').facts);
    for (final secret in ['Dogalgaz', 'Axess', 'Murat', 'Okul', 'gizli', 'k1"']) {
      expect(text.contains(secret), isFalse, reason: secret);
    }
    expect(text.length, lessThan(14000));
  });

  test('soruda geçen kayıt kodla işaretlenir', () {
    List<String> about(String q) {
      final b = brief(q);
      return [
        for (final c in (b.facts['questionIsAbout'] as List?) ?? const [])
          b.items[c]!.name,
      ];
    }

    expect(about('doğalgazı ertelesem?'), ['Dogalgaz']);
    expect(about('sunum için para lazım'), isEmpty);
    expect(about('suyu ödedim mi'), isEmpty); // "suyu": kısa adda yalnız 1 ek
    expect(about('sigarayı bıraksam'), ['Sigara']);
  });

  test('rakamlar: ana ekranla aynı, bulgudaki her ad tanımlı', () {
    final t = talk();
    final p = store.plan!;
    expect(t.values['account']!.$1, money.format(p.inAccount));
    expect(t.values['free']!.$1, money.formatFloor(p.safeToSpend));
    expect(t.values['today']!.$1,
        money.formatFloor(todayLeft(p, store.data!.spends)));
    for (final f in t.findings) {
      expect(t.fill(f), isNotNull, reason: f);
      // Bulguda çıplak rakam yok: model ancak ad görür.
      expect(
          f.replaceAll(Talk.token, '').replaceAll(RegExp(r'\[\w+\]'), ''),
          isNot(matches(RegExp(r'\d'))),
          reason: f);
    }
    for (final secret in ['Dogalgaz', 'Axess', 'Murat', 'Okul', 'gizli']) {
      expect(jsonEncode(t.toJson()).contains(secret), isFalse, reason: secret);
    }
    // Sigara günde 130: yılda 47.450, yarısı ayda 1.977.
    expect(t.values.values.map((v) => v.$1), contains('₺1.977'));
    expect(t.fill('{yok} var'), isNull);
  });

  test('hesaplar plan motorundan; tarih para sanılmaz', () {
    Map<String, Object?> c(String kind,
            {Object? amount, Object? item, Object? months, Object? date}) =>
        {'kind': kind, 'amount': amount, 'item': item, 'months': months, 'date': date};
    final p = store.plan!;
    final t = talk([
      c('buy', amount: 990000),
      c('onDay', date: '${p.nextPayday}'),
      c('save', amount: 60000, months: 6),
      c('hack', amount: 5),
      c('daily', amount: 100),
    ]);
    expect(t.results, hasLength(4));
    expect(t.results[0], contains('verdict NO'));
    expect(t.results[1], contains('a salary comes'));
    for (final r in t.results) {
      expect(t.fill(r), isNotNull, reason: r);
    }
    expect(t.values['r2_date']!.$1, '${p.nextPayday}');
    expect(talk([c('onDay', date: '2030-01-01')]).results.single,
        contains('too far'));
    expect(talk([c('buy', amount: -5), c('buy'), 'çöp']).results, isEmpty);
  });

  test('iki haftada bir maaş ve tek seferlik maaş doğru anlatılır', () async {
    SharedPreferences.setMockInitialValues({});
    final s = PlanStore(await SharedPreferences.getInstance(),
        today: () => Day(2026, 12, 28));
    await s.saveSetup(
      currency: 'USD',
      balance: 90000,
      paycheck: 200000,
      pay: Recurrence(Repeat.biweekly, Day(2027, 1, 8)),
      bills: [bill('Rent', 180000, Day(2027, 1, 10))],
    );
    final usd = Money('USD', 'en');
    Talk of() {
      final f = s.facts!;
      return talkOf(
          f,
          usd,
          briefOf(f, usd,
              question: 'x', cardsLeft: const {}, livingNames: const {}),
          date: (d) => '$d',
          cardsLeft: const {});
    }

    final t = of();
    // Bir maaş dönemi: 2.000 gelir, 1.800 kira, 200 kalır. Aylık değil.
    expect(t.values['salary']!.$1, r'$2,000');
    expect(t.values['next_bills']!.$1, r'$1,800');
    expect(t.values['next_free']!.$1, r'$200');
    expect(t.values['next_end']!.$1, '2027-01-22');
    await s.setPay(Day(2027, 1, 8), 250000, onward: false);
    expect(of().values['salary']!.$1, r'$2,500');
  });

  test('alışkanlık yalnızca kayıttan çıkar; az kayıtla hüküm verilmez', () {
    final h = brief('x').facts['habits'] as Map;
    expect(h['daysWithRecords'], 1);
    expect([h['weekendPerDay'], h['previous7Days']], [0, 0]);

    Spend s(int ago, int amount, {String? card, bool auto = false}) => Spend(
        id: ago * 10 + (card == null ? 0 : 1),
        day: Day(2026, 12, 26).addDays(-ago), // cumartesi
        amount: amount,
        cat: Cat.food,
        card: card,
        auto: auto);
    final f = store.facts!;
    final x = habitsOf(Facts(
      plan: f.plan,
      cycleStart: f.cycleStart,
      spends: [
        for (var i = 0; i < 14; i++)
          s(i, i % 7 <= 0 || i % 7 == 6 ? 30000 : 10000),
        s(1, 40000, card: 'k1'),
        s(2, 999900, auto: true),
      ],
    ));
    expect(x.daysWithRecords, 14);
    // 14 günde 4 hafta sonu günü (cmt, paz), 10 hafta içi.
    expect(x.weekendPerDay, 30000);
    expect(x.weekdayPerDay, (10 * 10000 + 40000) ~/ 10);
    expect(x.previous7Days, 2 * 30000 + 5 * 10000);
    expect(x.cardShare, 40000 * 100 ~/ 260000);
  });

  test('cevap: kodlar ada döner, yapılamayan öneri atılır', () {
    final b = brief('x');
    String code(String name) =>
        b.items.entries.firstWhere((e) => e.value.name == name).key;
    final gas = code('Dogalgaz');
    expect(b.named('**[$gas]** önce.'), 'Dogalgaz önce.');
    expect(b.named('[B88] yok'), '[B88] yok');
    Map<String, Object?> a(String kind,
            {Object? item, Object? amount, Object? day, Object? name}) =>
        {'kind': kind, 'item': item, 'amount': amount, 'day': day, 'name': name};
    final out = b.commands([
      a('change', item: '[$gas]', amount: 1200.5, day: 5),
      a('change', item: gas, amount: -5),
      a('limit', item: gas, amount: 100),
      a('salary'),
      a('hack', item: gas),
      a('addBill', name: ' Spor ', amount: 900, day: 40),
      a('remove', item: 'dogalgaz'),
      'çöp',
    ], canPay: (_) => true);
    expect([
      for (final c in out)
        '${c.kind.name} ${c.item?.name ?? c.name} ${c.amount} ${c.day}',
    ], [
      'change Dogalgaz 120050 5',
      'open Dogalgaz null null',
      'addBill Spor 90000 null',
      'remove Dogalgaz null null',
    ]);
    expect(b.commands('x', canPay: (_) => true), isEmpty);
    expect(b.commands([a('paid', item: gas)], canPay: (_) => false), isEmpty);
    expect(CommandKind.values, hasLength(15)); // sunucudaki liste ile aynı
  });

  test('sohbetten yönetim: günlük gider, harcama, hedef, borç', () {
    final b = brief('x');
    final smoke = b.items.entries.firstWhere((e) => e.value.name == 'Sigara').key;
    Map<String, Object?> a(String kind,
            {Object? item, Object? amount, Object? name, Object? every}) =>
        {'kind': kind, 'item': item, 'amount': amount, 'day': null, 'name': name,
          'every': every};
    String show(Command c) =>
        '${c.kind.name} ${c.item?.name ?? c.name} ${c.amount} ${c.every?.name}';
    List<String> run(List<Object?> all) =>
        [for (final c in b.commands(all, canPay: (_) => true)) show(c)];
    expect(run([
      a('addLiving', name: 'Yemek', amount: 500, every: 'day'),
      a('spend', name: 'ayakkabı', amount: 2000),
      a('addGoal', name: 'Tatil', amount: 60000),
      a('addDebt', name: 'Abim'),
    ]), [
      'addLiving Yemek 50000 day',
      'spend ayakkabı 200000 null',
      'addGoal Tatil 6000000 null',
      'addDebt Abim null null',
    ]);
    // Var olan gider ikinci kez açılmaz; olmayan şeyi değiştirmek eklemektir.
    expect(run([
      a('addLiving', name: 'sigara', amount: 90, every: 'day'),
      a('change', item: smoke, amount: 600, every: 'week'),
      a('change', item: 'yemek', amount: 500),
    ]), [
      'change Sigara 9000 day',
      'change Sigara 60000 week',
      'addBill yemek 50000 null',
    ]);
    // Kayda gidip aynı döner.
    for (final c in b.commands([
      a('change', item: smoke, amount: 600, every: 'week'),
      a('addGoal', name: 'Tatil', amount: 60000),
    ], canPay: (_) => true)) {
      expect(show(Command.parse(c.toJson())!), show(c));
    }
    expect(Command.parse({'kind': 'hack'}), isNull);
    // Neyle ödendiği taşınır; yalnız ödeme şekli de değişebilir.
    final said = b.commands([
      {...a('spend', name: 'yemek', amount: 1000), 'pay': 'cash'},
      {...a('change', item: smoke), 'pay': 'cash'},
      {...a('spend', name: 'yemek', amount: 1000), 'pay': 'hack'},
    ], canPay: (_) => true);
    expect([for (final c in said) (c.kind, c.amount, c.pay)], [
      (CommandKind.spend, 100000, Living.cash),
      (CommandKind.change, null, Living.cash),
      (CommandKind.spend, 100000, null),
    ]);
    expect(Command.parse(said.first.toJson())!.pay, Living.cash);
  });

  test('yazıyla onay: yalnızca mesajın tamamı onaysa', () {
    for (final (lang, text, want) in [
      ('tr', 'Onaylıyorum', Reply.yes), ('tr', 'evet!', Reply.yes),
      ('tr', 'ok', Reply.yes), ('tr', 'vazgeç', Reply.no),
      ('tr', 'geri al', Reply.undo), ('tr', 'evet ama 300 olsun', null),
      ('tr', 'tamam mı?', null), ('de', 'Bestätigen', Reply.yes),
      ('fr', "d'accord", Reply.yes), ('ja', 'はい', Reply.yes),
      ('ar', 'نعم', Reply.yes), ('ar', 'تأكيد', Reply.yes),
      ('el', 'Ναι', Reply.yes), ('bg', 'да', Reply.yes), ('ko', '네', Reply.yes),
      ('es', 'Sí', Reply.yes), ('tr', '', null),
    ]) {
      expect(readReply(text, lang), want, reason: '$lang $text');
    }
  });
}
