import 'package:flutter_test/flutter_test.dart';
import 'package:payday_plan/engine/command.dart';
import 'package:payday_plan/engine/ledger.dart';
import 'package:payday_plan/engine/money.dart';
import 'package:payday_plan/engine/quick.dart';

void main() {
  const items = [
    Item(ItemKind.bill, 'b1', 'Telefon'),
    Item(ItemKind.bill, 'b2', 'Doğalgaz'),
    Item(ItemKind.bill, 'b3', 'Kira'),
    Item(ItemKind.card, 'c1', 'Axess kredi kartı'),
    Item(ItemKind.card, 'c2', 'Bonus'),
  ];
  String read(String text, {String lang = 'tr', List<Item> of = items,
      String currency = 'TRY'}) =>
      readCommands(text, money: Money(currency, lang), lang: lang, items: of)
          .map((c) => [
                c.kind.name,
                c.item?.id ?? c.name ?? '-',
                c.amount ?? '-',
                c.day ?? '-',
              ].join(' '))
          .join(', ');

  test('Türkçe cümleler', () {
    expect(read('telefonu sil'), 'remove b1 - -');
    expect(read('doğalgazı ödedim'), 'paid b2 - -');
    expect(read('dogalgaz 1.250 ödendi'), 'paid b2 125000 -');
    expect(read('telefon 600'), 'paid b1 60000 -, change b1 60000 -');
    expect(read('elektrik 900 ayın 20’si'), 'addBill Elektrik 90000 20');
    expect(read("su 400 ayın 5'i"), 'addBill Su 40000 5');
    expect(read('maaşım 85000 oldu'), 'salary - 8500000 -');
    expect(read('ek iş 5000 geldi'), 'income - 500000 -');
    expect(read('hesabımda 32000 var'), 'balance - 3200000 -');
    expect(read('axess limiti 12000'), 'limit c1 1200000 -');
    expect(read('kira'), 'paid b3 - -, open b3 - -');
    expect(read('bonus'), 'open c2 - -');
  });

  test('her gün: fatura değil günlük gider', () {
    List<Command> all(String t, [String lang = 'tr']) => readCommands(t,
        money: Money(lang == 'tr' ? 'TRY' : 'USD', lang),
        lang: lang,
        items: items);
    for (final (t, lang, name) in [
      ('her gün yemek 300', 'tr', 'Yemek'), ('günlük 300 yemek', 'tr', 'Yemek'),
      ('günde 300 kahve ekle', 'tr', 'Kahve'), ('coffee 300 a day', 'en', 'Coffee'),
      ('jeden Tag Kaffee 300', 'de', 'Kaffee'), ('毎日 コーヒー 300', 'ja', 'コーヒー'),
      ('كل يوم قهوة 300', 'ar', 'قهوة'), //
    ]) {
      final c = all(t, lang).single;
      expect((c.kind, c.name, c.amount, c.daily),
          (CommandKind.addBill, name, 30000, true), reason: t);
    }
    expect(all('günde 700 harcarsam maaşa kadar yeter mi'), isEmpty);
  });

  test('harcama harcama olarak kalır', () {
    for (final t in ['migros 450', 'kahve 90', 'a101 120 bonus', '450',
        'market 1.250,50 axess', 'benzin 2000', 'dinner on friday 40', '']) {
      expect(read(t), '', reason: t);
    }
  });

  test('diğer diller', () {
    const phone = [Item(ItemKind.bill, 'b1', 'Phone')];
    expect(read('delete phone', lang: 'en', of: phone, currency: 'USD'),
        'remove b1 - -');
    expect(read('gym 40 on the 20th', lang: 'en', of: phone, currency: 'USD'),
        'addBill Gym 4000 20');
    expect(read('Miete 900 am 20.', lang: 'de', of: phone, currency: 'EUR'),
        'addBill Miete 90000 20');
    expect(read('家賃80000円25日', lang: 'ja', of: phone, currency: 'JPY'),
        'addBill 家賃 80000 25');
    expect(
        read('電話を削除', lang: 'ja', currency: 'JPY',
            of: const [Item(ItemKind.bill, 'x', '電話')]),
        'remove x - -');
    expect(
        read('сметка ток 60 на 15', lang: 'bg', of: phone, currency: 'EUR'),
        'addBill Ток 6000 15');
  });

  test('tür kelimeleri', () {
    Cat? cat(String t, String lang, String cur) =>
        readSpend(t, money: Money(cur, lang)).cat;
    expect(cat('φαρμακείο 12', 'el', 'EUR'), Cat.health);
    expect(cat('スーパー1200円', 'ja', 'JPY'), Cat.food);
    expect(cat('택시 9000', 'ko', 'KRW'), Cat.transport);
    expect(cat('магазин 20', 'bg', 'EUR'), Cat.food);
  });
}
