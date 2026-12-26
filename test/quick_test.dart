import 'package:flutter_test/flutter_test.dart';
import 'package:payday_plan/engine/cards.dart';
import 'package:payday_plan/engine/day.dart';
import 'package:payday_plan/engine/ledger.dart';
import 'package:payday_plan/engine/money.dart';
import 'package:payday_plan/engine/quick.dart';
import 'package:payday_plan/engine/recurrence.dart';

void main() {
  CreditCard card(String id, String name) => CreditCard(
        id: id,
        name: name,
        statement: 100,
        statementDue: Day(2027, 1, 20),
        due: Recurrence(Repeat.monthly, Day(2027, 1, 20)),
        asOf: Day(2027, 1, 1),
      );
  final cards = [
    card('b', 'Benim kartım'),
    card('g', 'Göknur kredi kartı'),
    card('o', 'Oğuzhan'),
  ];
  final tl = Money('TRY', 'tr');
  (int?, Cat?, String?, String?) read(String t,
      {Money? m, Map<String, String> learned = const {}}) {
    final q = readSpend(t, money: m ?? tl, cards: cards, learned: learned);
    return (q.amount, q.cat, q.card, q.note);
  }

  test('tutar, tür ve kart ayrılır', () {
    expect(read('migros 450 göknur kartı'),
        (45000, Cat.food, 'g', 'migros göknur kartı'));
    expect(read('450'), (45000, null, null, null));
    expect(read('₺1.250,50 benzin oğuzhan'),
        (125050, Cat.transport, 'o', 'benzin oğuzhan'));
    expect(read('A101 85tl'), (8500, Cat.food, null, 'A101'));
    expect(read('Sigara 90 lira'), (9000, Cat.smoking, null, 'Sigara lira'));
    expect(read("Göknur'un kartıyla 300 zara"),
        (30000, Cat.clothes, 'g', "Göknur'un kartıyla zara"));
    expect(read('İLAÇ 120').$2, Cat.health);
    expect(read('eczane 120').$2, Cat.health);
  });

  test('nakit denince karta yazılmaz', () {
    expect(read('yemek 1000 nakit').$1, 100000);
    expect(read('yemek 1000 nakit').$2, Cat.eatingOut);
    expect(read('yemek 1000 nakit').$3, Living.cash);
    expect(read('coffee 4 cash', m: Money('GBP', 'en')).$3, Living.cash);
    expect(read('bar 40').$3, isNull);
    expect(read('göknur 50').$3, 'g');
  });

  test('tutarsız ya da bozuk yazı uydurma üretmez', () {
    for (final t in ['', '   ', 'migros', 'a101', '-', '0', '-40', '99999999999999']) {
      expect(read(t).$1, isNull, reason: t);
    }
    expect(read('bilmediğim yer 40'), (4000, null, null, 'bilmediğim yer'));
  });

  test('öğrenilen kelime hazır listeden önce gelir', () {
    expect(read('migros 40', learned: {'migros': 'fun'}).$2, Cat.fun);
  });

  test('başka diller', () {
    expect(read('tesco 45.20', m: Money('GBP', 'en')).$1, 4520);
    expect(read('スーパー1200円', m: Money('JPY', 'ja')).$1, 1200);
    expect(read('سوبرماركت ٤٥', m: Money('SAR', 'ar')).$1, 4500);
  });
}
