import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:payday_plan/engine/brief.dart';
import 'package:payday_plan/engine/command.dart';
import 'package:payday_plan/engine/day.dart';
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
  Brief brief(String q, {int? asked}) => briefOf(store.facts!, money,
      question: q,
      cardsLeft: store.cardsLeft,
      livingNames: const {'sigara': 'Sigara'},
      asked: asked);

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

  test('ödeme sırası: tarih sırası, kod ve paranın hazır olması', () {
    final b = brief('x');
    final list = (b.facts['nextPayments'] as List).cast<Map>();
    expect(list, isNotEmpty);
    final dates = [for (final p in list) p['date'] as String];
    expect(dates, [...dates]..sort());
    for (final p in list) {
      expect(b.items.containsKey(p['id']), isTrue);
      expect(p['moneyIsReady'], isA<bool>());
    }
    final ideas = (b.facts['savingIdeas'] as List).cast<Map>();
    // Sigara günde 130: yılda 47.450, yarısı ayda 1.977.
    expect(
        ideas.map((i) => (b.items[i['id']]!.name, i['halvingItSavesPerMonth'])),
        contains(('Sigara', 1977)));
  });

  test('tutar sorulunca hüküm uygulamadan gelir', () {
    expect(brief('x').facts.containsKey('check'), isFalse);
    final check = brief('x', asked: 99000000).facts['check'] as Map;
    expect(check['ifSpentTodayFromAccount'], 990000);
    expect(check['verdict'], 'no');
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
    expect(CommandKind.values, hasLength(9)); // sunucudaki liste ile aynı
  });
}
