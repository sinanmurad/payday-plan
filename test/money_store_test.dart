import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:payday_plan/engine/day.dart';
import 'package:payday_plan/engine/money.dart';
import 'package:payday_plan/engine/recurrence.dart';
import 'package:payday_plan/services/plan_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

void main() {
  setUpAll(initializeDateFormatting);

  group('tutar okuma', () {
    final us = Money('USD', 'en');
    final de = Money('EUR', 'de');
    test('gruplama ve ondalık', () {
      for (final (text, value) in [
        ('412', 41200),
        ('1,140', 114000),
        ('1.140', 114000),
        ('1,140.50', 114050),
        ('1.140,50', 114050),
        ('1 140,5', 114050),
        ('12.5', 1250),
        ('0,99', 99),
        ('.5', 50),
        ('1,234,567', 123456700),
        ('-52,40', -5240),
        ('−52', -5200),
        ('٤١٢', 41200),
        ('１２３', 12300),
      ]) {
        expect(us.parse(text), value, reason: text);
        expect(de.parse(text), value, reason: text);
      }
    });
    test('anlaşılmayan ve aşırı büyük', () {
      for (final t in ['', 'abc', '.', '-', '9999999999999']) {
        expect(us.parse(t), isNull, reason: t);
      }
    });
    test('kuruşsuz ve üç haneli para birimleri', () {
      final jp = Money('JPY', 'ja');
      expect(jp.parse('84,000'), 84000);
      expect(jp.parse('84.5'), 84);
      final kw = Money('KWD', 'en');
      expect(kw.parse('1.250'), 1250);
      expect(kw.parse('1,250'), 1250000);
    });
    test('yazılan geri okununca aynı', () {
      for (final c in ['USD', 'EUR', 'JPY', 'KWD', 'TRY']) {
        for (final lang in ['en', 'de', 'tr', 'ja', 'ar', 'bg', 'sv', 'fr']) {
          final m = Money(c, lang);
          for (final v in [0, 1, 99, 100, 12345, 114000, 100000001, -5240]) {
            expect(m.parse(m.toField(v)), v, reason: '$c $lang $v');
          }
        }
      }
    });
    test('gösterim: kuruş yalnızca varsa, serbest aşağı yuvarlanır', () {
      expect(us.format(41200), r'$412');
      expect(us.format(41250), r'$412.50');
      expect(us.formatFloor(14699), r'$146');
      expect(us.formatFloor(-100), r'$0');
    });
    test('Arapçada eksi rakamın solunda, simge yerel', () {
      final ar = Money('SAR', 'ar');
      expect(ar.format(-6800), '\u200E-68\u00A0ر.س');
      expect(ar.formatPlus(114050), '\u200E+1,140.50\u00A0ر.س');
      expect(us.formatPlus(114000), r'+$1,140');
      expect(us.formatMinus(6800), r'-$68');
    });
    test('bölgeden para birimi', () {
      expect(currencyForRegion('US', 'es'), 'USD');
      expect(currencyForRegion('MX', 'es'), 'MXN');
      expect(Money('MXN', 'es').format(129600), r'$1,296');
      expect(Money('MXN', 'es').parse('1,296.50'), 129650);
      expect(Money('EUR', 'es').format(129600), startsWith('1.296'));
      expect(currencyForRegion('BG', 'bg'), 'EUR');
      expect(currencyForRegion('CH', 'de'), 'CHF');
      expect(currencyForRegion('TR', 'tr'), 'TRY');
      expect(currencyForRegion(null, 'ja'), 'JPY');
    });
  });

  group('kayıt', () {
    late Day today;
    late SharedPreferences prefs;
    PlanStore open() => PlanStore(prefs, today: () => today);

    Future<PlanStore> ready() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      today = sampleToday;
      final s = open();
      await s.saveSetup(
        currency: 'USD',
        balance: 41200,
        paycheck: 114000,
        pay: Recurrence(Repeat.biweekly, Day(2027, 1, 15)),
        essentialsPerWeek: 0,
        bills: sampleBills(),
      );
      return s;
    }

    test('kapanıp açılınca aynı', () async {
      final s = await ready();
      await s.hold(Day(2027, 1, 29));
      await s.setReminders(true);
      final again = open();
      expect(again.data!.toJson(), s.data!.toJson());
      expect(again.remindersOn, isTrue);
    });

    test('bozuk kayıt çökertmez, yanlış rakam göstermez', () {
      for (final t in [
        'x', '[]', '{}', '{"currency":"USD"}', //
        '{"currency":"USD","balance":1.5,"asOf":"2027-01-01"}',
      ]) {
        expect(PlanData.tryParse(t), isNull, reason: t);
      }
    });

    test('ödendi işareti serbesti değiştirmez, iki kez düşmez', () async {
      final s = await ready();
      final safe = s.plan!.safeToSpend;
      final due = s.plan!.upcomingBills.first;
      await s.markPaid(due);
      await s.markPaid(due);
      expect(s.plan!.safeToSpend, safe);
      expect(s.plan!.accountNow, 41200 - 6800);
      today = Day(2027, 1, 14);
      expect(s.plan!.accountNow, 41200 - 6800);
    });

    test('bakiye yazılırken "çoktan çıktı" seçilen tekrar düşülmez',
        () async {
      final s = await ready();
      final phone = s.plan!.upcomingBills.first;
      await s.setBalance(34400, alreadyPaid: {phone.key});
      expect(s.plan!.safeToSpend, 34400 - 14600);
    });

    test('harcama ve geri alma', () async {
      final s = await ready();
      final before = s.data!;
      await s.spend(5000, essentials: false);
      expect(s.plan!.safeToSpend, 19800 - 5000);
      await s.restore(before);
      expect(s.plan!.safeToSpend, 19800);
    });

    test('maaş onayı yeni dönemi açar; ayrılan para bakiyenin içinde',
        () async {
      final s = await ready();
      await s.hold(Day(2027, 1, 29));
      today = Day(2027, 1, 15);
      expect(s.plan!.paydayDue, isTrue);
      await s.confirmPayday(s.plan!.estimatedBalance);
      expect(s.data!.balance, 19800 + 114000);
      expect(s.plan!.nextPayday, Day(2027, 1, 29));
      expect(s.plan!.current.held, 28000);
      expect(s.plan!.safeToSpend, 19800 + 114000 - 58600 - 28000);

      today = Day(2027, 1, 29);
      await s.confirmPayday(s.plan!.estimatedBalance);
      expect(s.data!.accepted, isEmpty);
      expect(s.plan!.openGaps.where((p) => p.index == 0), isEmpty);
    });

    test('birkaç maaş kaçırılınca tek onay yeter', () async {
      final s = await ready();
      today = Day(2027, 3, 1);
      await s.confirmPayday(100000);
      expect(s.plan!.nextPayday, Day(2027, 3, 12));
      expect(s.plan!.paydayDue, isFalse);
    });

    test('geç maaş, sonra onay: takvim bozulmaz', () async {
      final s = await ready();
      today = Day(2027, 1, 15);
      await s.payIsLate();
      expect(s.plan!.paydayDue, isFalse);
      today = Day(2027, 1, 16);
      expect(s.plan!.paydayDue, isTrue);
      await s.confirmPayday(130000);
      expect(s.plan!.nextPayday, Day(2027, 1, 29));
    });

    test('yalnızca fatura değişince bakiye sayımı korunur', () async {
      final s = await ready();
      await s.spend(1000, essentials: false);
      today = Day(2027, 1, 14);
      final d = s.data!;
      await s.saveSetup(
        currency: 'USD',
        balance: s.plan!.accountNow,
        paycheck: 114000,
        pay: d.pay,
        essentialsPerWeek: 0,
        bills: d.bills.skip(1).toList(),
      );
      // Dün ödenen telefon faturası silindi diye para geri gelmez.
      expect(s.plan!.accountNow, 41200 - 1000 - 6800);
      expect(s.plan!.safeToSpend, 41200 - 1000 - 6800 - 14600);
      expect(s.data!.asOf, sampleToday);
      expect(s.data!.spentOther, 1000);
    });

    test('maaş takvimden önce yattı: kira ayrılmış yeni dönem açılır',
        () async {
      final s = await ready();
      today = Day(2027, 1, 13);
      await s.confirmPayday(41200 + 114000 - 6800,
          alreadyPaid: {'Phone|2027-01-13'});
      expect(s.plan!.nextPayday, Day(2027, 1, 29));
      expect(s.plan!.paydayDue, isFalse);
      expect(s.plan!.safeToSpend, 148400 - 14600 - 58600);
    });

    test('ayda iki maaş: ikinci günde fatura düzenlenince takvim aynı',
        () async {
      final s = await ready();
      await s.saveSetup(
        currency: 'USD',
        balance: 41200,
        paycheck: 114000,
        pay: Recurrence(Repeat.semimonthly, Day(2027, 1, 15), secondDay: 31),
        essentialsPerWeek: 0,
        bills: const [],
      );
      today = Day(2027, 1, 15);
      await s.confirmPayday(100000);
      expect(s.plan!.nextPayday, Day(2027, 1, 31));
      final d = s.data!;
      await s.saveSetup(
        currency: 'USD',
        balance: 100000,
        paycheck: 120000,
        pay: d.pay,
        essentialsPerWeek: 0,
        bills: sampleBills(),
      );
      expect(s.plan!.periods.map((p) => '${p.end}').take(3),
          ['2027-01-31', '2027-02-15', '2027-02-28']);
    });

    test('gecikme sırasında düzenleme gecikmeyi ve takvimi bozmaz', () async {
      final s = await ready();
      today = Day(2027, 1, 15);
      await s.payIsLate();
      final d = s.data!;
      await s.saveSetup(
        currency: 'USD',
        balance: 30000,
        paycheck: 114000,
        pay: d.pay,
        essentialsPerWeek: 0,
        bills: d.bills,
      );
      expect(s.plan!.nextPayday, Day(2027, 1, 16));
      expect(s.plan!.periods[1].end, Day(2027, 1, 29));
    });

    test('200 kullanıcı, 120 gün: gerçek banka hesabı uyarısız eksiye düşmez',
        () async {
      final rnd = Random(11);
      var warned = 0;
      var periods = 0;
      for (var u = 0; u < 200; u++) {
        SharedPreferences.setMockInitialValues({});
        prefs = await SharedPreferences.getInstance();
        final start = Day(2027, 1, 1).addDays(rnd.nextInt(300));
        today = start;
        final s = open();
        final pay = Recurrence(
          Repeat.values[1 + rnd.nextInt(4)],
          start.addDays(1 + rnd.nextInt(14)),
          secondDay: 1 + rnd.nextInt(31),
        );
        final perWeek = rnd.nextInt(150) * 100;
        final check = 80000 + rnd.nextInt(150000);
        final bills = [
          for (var i = 0; i < 5; i++)
            bill(
                'b$i',
                500 + rnd.nextInt(40000),
                start.addDays(rnd.nextInt(30)),
                Repeat.values[rnd.nextInt(Repeat.values.length)]),
        ];
        var bank = rnd.nextInt(100000);
        await s.saveSetup(
          currency: 'USD',
          balance: bank,
          paycheck: check,
          pay: pay,
          essentialsPerWeek: perWeek,
          bills: bills,
        );
        var wasWarned = false;
        var budget = 0;
        void newPeriod() {
          periods++;
          final p = s.plan!;
          wasWarned = p.current.openGap > 0;
          if (wasWarned) warned++;
          budget = p.current.essentials;
        }

        newPeriod();
        for (var n = 0; n < 120; n++) {
          today = start.addDays(n);
          // Sabah: maaş yatar.
          if (n > 0 && s.plan!.paydayDue) {
            bank += check;
            await s.confirmPayday(bank);
            newPeriod();
          }
          // Kabul edilebilen açığı kabul eder.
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
          if (!wasWarned) {
            expect(bank, greaterThanOrEqualTo(0), reason: 'u=$u $today');
          }
          expect(open().data!.toJson(), s.data!.toJson());
        }
      }
      expect(periods, greaterThan(1000));
      expect(warned, lessThan(periods));
    });

    test('hepsini sil', () async {
      final s = await ready();
      await s.eraseAll();
      expect(s.data, isNull);
      expect(prefs.getKeys(), isEmpty);
    });
  });
}
