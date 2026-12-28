import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:payday_plan/app_scope.dart';
import 'package:payday_plan/engine/day.dart';
import 'package:payday_plan/engine/money.dart';
import 'package:payday_plan/engine/cards.dart';
import 'package:payday_plan/engine/chats.dart';
import 'package:payday_plan/engine/ledger.dart';
import 'package:payday_plan/engine/recurrence.dart';
import 'package:payday_plan/l10n/app_localizations.dart';
import 'package:payday_plan/main.dart';
import 'package:payday_plan/screens/analysis_screen.dart';
import 'package:payday_plan/screens/buy_screen.dart';
import 'package:payday_plan/screens/calendar_screen.dart';
import 'package:payday_plan/screens/fix_screen.dart';
import 'package:payday_plan/engine/flow.dart';
import 'package:payday_plan/screens/flow_screen.dart';
import 'package:payday_plan/screens/cards_screen.dart';
import 'package:payday_plan/screens/plan_screen.dart';
import 'package:payday_plan/screens/settings_screen.dart';
import 'package:payday_plan/screens/setup_screen.dart';
import 'package:payday_plan/screens/subscribe_screen.dart';
import 'package:payday_plan/widgets/horizon.dart';
import 'package:payday_plan/widgets/scene.dart';
import 'package:payday_plan/screens/ask_screen.dart';
import 'package:payday_plan/screens/chats_screen.dart';
import 'package:payday_plan/widgets/command_rows.dart';
import 'package:payday_plan/widgets/common.dart';
import 'package:payday_plan/widgets/economist_card.dart';
import 'package:payday_plan/widgets/forms.dart';
import 'package:payday_plan/widgets/free_math.dart';
import 'package:payday_plan/widgets/spend_sheet.dart';
import 'package:payday_plan/services/backup_files.dart';
import 'package:payday_plan/services/economist_service.dart';
import 'package:payday_plan/services/plan_store.dart';
import 'package:payday_plan/services/subscription_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

/// 'en_GB' gibi bölgeli diller de sınanır.
Locale _locale(String lang) => switch (lang.split('_')) {
      [final l, final c] => Locale(l, c),
      _ => Locale(lang),
    };

const _currency = {
  'en_GB': 'GBP',
  'en': 'USD', 'es': 'MXN', 'pt': 'BRL', 'fr': 'CAD', 'de': 'CHF', //
  'it': 'EUR', 'nl': 'EUR', 'sv': 'SEK', 'hr': 'EUR', 'el': 'EUR',
  'bg': 'EUR', 'tr': 'TRY', 'ja': 'JPY', 'ko': 'KRW', 'ar': 'SAR',
};

/// Ekran görüntüsü alınan diller; kalanlarda yalnızca taşma denetlenir.
const _shots = {'en', 'tr', 'de', 'ar', 'ja', 'el'};

var _fallback = <String>[];

Future<void> _loadFonts() async {
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json'))
      as List<dynamic>;
  for (final f in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(f['family'] as String);
    for (final a in (f['fonts'] as List).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(a['asset'] as String));
    }
    await loader.load();
  }
  // CI'da kurulan Noto yazı tipleri (Yunanca, Bulgarca, Japonca, Arapça…).
  final dir = Directory('build/test_fonts');
  if (!dir.existsSync()) return;
  final files = dir.listSync().whereType<File>().toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final (i, file) in files.indexed) {
    final bytes = file.readAsBytesSync();
    final loader = FontLoader('Fallback$i')
      ..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
    _fallback.add('Fallback$i');
  }
}

class _Files implements BackupFiles {
  String? name;
  String? text;

  @override
  Future<void> save(String name, String text, Rect origin) async {
    this.name = name;
    this.text = text;
  }

  @override
  Future<void> shareText(String text, Rect origin) async => this.text = text;

  @override
  Future<String?> pick() async => text;
}

class _App {
  _App(this.store, this.subscription, this.reminders);
  final economist = FakeEconomist();
  final PlanStore store;
  final FakeSubscription subscription;
  final FakeReminders reminders;
}

Future<_App> _pump(
  WidgetTester tester, {
  String lang = 'en',
  bool pro = true,
  bool withPlan = true,
  Day? today,
  int balance = 412,
  int paycheck = 1140,
  String? price = r'$5.99',
  bool askReminders = false,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  var now = sampleToday;
  final store = PlanStore(prefs, today: () => now);
  final currency = _currency[lang]!;
  // JPY/KRW'de kuruş yok; gerçekçi görünsün diye yüzle çarpılı kalır.
  if (withPlan) {
    final l = await AppLocalizations.delegate.load(_locale(lang));
    await store.saveSetup(
      currency: currency,
      balance: balance * 100,
      paycheck: paycheck * 100,
      pay: Recurrence(Repeat.biweekly, Day(2027, 1, 15)),
      essentialsPerWeek: 12000,
      bills: sampleBills({
        'Phone': l.billPhone,
        'Insurance': l.billInsurance,
        'Electricity': l.billElectric,
        'Loan': l.billLoan,
        'Internet': l.billInternet,
        'Rent': l.billRent,
      }),
    );
    if (!askReminders) await store.setReminders(false);
  }
  now = today ?? now;
  final app = _App(
    store,
    FakeSubscription(pro: pro, price: price),
    FakeReminders(),
  );
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('shot'),
      child: PaydayApp(
        store: store,
        subscription: app.subscription,
        reminders: app.reminders,
        economist: app.economist,
        locale: _locale(lang),
        fontFallback: _fallback,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return app;
}

void _size(WidgetTester tester, Size size, [double textScale = 1]) {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = size * 2;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
}

Future<void> _open(WidgetTester tester, Widget screen) async {
  tester
      .state<NavigatorState>(find.byType(Navigator).first)
      .push(MaterialPageRoute<void>(builder: (_) => screen));
  await tester.pumpAndSettle();
}

/// Borçlu, birikimli, geçmişi olan kullanıcı.
Future<_App> _rich(WidgetTester t, String lang,
    {bool pro = true, int paycheck = 2600}) async {
  final app = await _pump(t, lang: lang, pro: pro, paycheck: paycheck);
  final s = app.store;
  final l = await AppLocalizations.delegate.load(_locale(lang));
  await s.saveDebt(Debt(
    id: 'card',
    name: l.debtCard,
    owed: 184000,
    asOf: s.today,
    payment: 12000,
    due: Recurrence(Repeat.monthly, Day(2027, 1, 25)),
    rateBps: 2490,
  ));
  await s.saveGoal(Goal(
      id: Goal.cushionId, name: '', target: 200000, saved: 9000, perPay: 8000));
  await s.saveGoal(
      Goal(id: 'g', name: l.goalHint, target: 90000, perPay: 3000));
  await s.spend(1840, essentials: false, cat: Cat.fun);
  await s.spend(960, essentials: false, cat: Cat.eatingOut);
  await s.spend(2210, essentials: true, cat: Cat.food);
  await t.pumpAndSettle();
  return app;
}

/// smd'nin denemesindeki gerçek rakamlar: 25 Aralık 2026, maaş 80.000.
Future<_App> _smd(WidgetTester t, String lang, {String? pay}) async {
  final app = await _pump(t, lang: lang);
  final s = app.store;
  final l = await AppLocalizations.delegate.load(_locale(lang));
  await saveSmd(s, currency: _currency[lang]!, card: l.debtCard, pay: pay);
  await t.pumpAndSettle();
  return app;
}

Future<void> _shot(WidgetTester tester, String name) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('shot')),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1.5);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/screens/$name.png')..createSync(recursive: true);
    file.writeAsBytesSync(data!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(_loadFonts);
  sceneHour = () => 19;
  setUp(() => backupFiles = _Files());

  final gap = Day(2027, 1, 29);
  final screens = <String, Future<void> Function(WidgetTester, String)>{
    '1_setup_bos': (t, l) => _pump(t, lang: l, pro: false, withPlan: false),
    '46_soru2': (t, l) async {
      await _pump(t, lang: l, pro: false, withPlan: false);
      final loc = await AppLocalizations.delegate.load(_locale(l));
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await t.enterText(find.byType(TextField), '40000');
      await tap(find.text(loc.pickDate).first);
      await t.tap(find
          .descendant(
              of: find.byType(DatePickerDialog),
              matching: find.byType(TextButton))
          .last);
      await t.pumpAndSettle();
      await tap(find.text(loc.goOn));
      await t.enterText(find.byType(TextField), '12500');
      await t.pump();
      await tap(find.text(loc.goOn));
      expect(find.text(loc.askBills), findsOneWidget);
    },
    '2_found': (t, l) => _pump(t, lang: l, pro: false),
    '3_found_ok': (t, l) => _pump(t, lang: l, pro: false, paycheck: 2400),
    '4_subscribe': (t, l) async {
      await _pump(t, lang: l, pro: false);
      await _open(t, const SubscribeScreen());
    },
    '5_home': (t, l) => _pump(t, lang: l, askReminders: true),
    '6_home_eksik': (t, l) => _pump(t, lang: l, balance: 100),
    '7_plan': (t, l) async {
      await _pump(t, lang: l);
      await _open(t, const PlanScreen());
    },
    '8_fix': (t, l) async {
      await _pump(t, lang: l);
      await _open(t, FixScreen(target: gap));
    },
    '9_fix_kabul': (t, l) async {
      final app = await _pump(t, lang: l);
      await app.store.hold(gap);
      await _open(t, FixScreen(target: gap));
    },
    '10_payday': (t, l) => _pump(t, lang: l, today: Day(2027, 1, 18)),
    '11_setup_dolu': (t, l) async {
      await _pump(t, lang: l);
      await _open(t, const SetupScreen(editing: true));
    },
    '13_yol': (t, l) async {
      await _rich(t, l);
      await _open(t, const CardsScreen());
    },
    '14_yol_acik': (t, l) async {
      await _pump(t, lang: l);
      await _open(t, const CardsScreen());
    },
    '15_gecmis': (t, l) async {
      final app = await _rich(t, l);
      await app.store.setBalance(26000);
      await _open(t, const FlowScreen());
    },
    '16_al_evet': (t, l) async {
      await _rich(t, l);
      await _open(t, const BuyScreen(initial: 1500));
    },
    '17_al_hayir': (t, l) async {
      await _pump(t, lang: l);
      await _open(t, const BuyScreen(initial: 60000, parts: 3));
    },
    '18_bugun_dolu': (t, l) => _rich(t, l),
    '19_plan_dolu': (t, l) async {
      await _rich(t, l);
      await _open(t, const PlanScreen(tab: true));
    },
    '20_soru': (t, l) => _smd(t, l),
    '28_gun': (t, l) async {
      final app = await _smd(t, l, pay: 'k1');
      await app.store.spend(52000, essentials: true, cat: Cat.eatingOut, card: 'k1');
      await app.store.spend(180000, essentials: false, cat: Cat.clothes);
      await _open(t, const FlowScreen(unit: FlowUnit.day));
    },
    '29_hafta': (t, l) async {
      final app = await _rich(t, l);
      await app.store.setBalance(26000);
      await _open(t, const FlowScreen());
    },
    '30_ay': (t, l) async {
      await _smd(t, l, pay: 'k1');
      await _open(t, const FlowScreen(unit: FlowUnit.month));
      // İkinci satır günlük gider: tahminin neyden oluştuğu yazmalı.
      final more = find.byIcon(Icons.expand_more_rounded).at(1);
      await t.ensureVisible(more);
      await t.pumpAndSettle();
      await t.tap(more);
      await t.pumpAndSettle();
    },
    '29b_hafta_acik': (t, l) async {
      final app = await _rich(t, l);
      await app.store.setBalance(26000);
      await _open(t, const FlowScreen());
      final more = find.byIcon(Icons.expand_more_rounded).at(1);
      await t.ensureVisible(more);
      await t.pumpAndSettle();
      await t.tap(more);
      await t.pumpAndSettle();
    },
    '31_ay_kapali': (t, l) async {
      await _smd(t, l, pay: 'k1');
      await _open(t, const FlowScreen(unit: FlowUnit.month));
    },
    '21_kartli': (t, l) => _smd(t, l, pay: 'k1'),
    '22_analiz_acik': (t, l) async {
      await _smd(t, l, pay: Living.cash);
      await _open(t, const AnalysisScreen());
    },
    '23_analiz_kart': (t, l) async {
      await _smd(t, l, pay: 'k1');
      await _open(t, const AnalysisScreen());
    },
    '24_analiz_iyi': (t, l) async {
      await _rich(t, l);
      await _open(t, const AnalysisScreen());
    },
    '25_kurulum_kart': (t, l) async {
      await _smd(t, l, pay: 'k1');
      await _open(t, const SetupScreen(editing: true));
      await t.drag(find.byType(Scrollable).first, const Offset(0, -900));
      await t.pumpAndSettle();
    },
    '26_kart_formu': (t, l) async {
      final app = await _smd(t, l, pay: 'k1');
      final c = app.store.data!.cards.first;
      await app.store.saveCard(CreditCard(
          id: c.id, name: c.name, statement: 6000000,
          statementDue: c.statementDue, due: c.due, asOf: c.asOf, //
          part: 1500000, rateBps: 4800));
      await _open(t, const CardsScreen());
      final row = find.textContaining(c.name).last;
      await t.scrollUntilVisible(row, 300,
          scrollable: find.byType(Scrollable).first);
      await t.pumpAndSettle();
      await t.tap(row);
      await t.pumpAndSettle();
    },
    '27_harcama_kart': (t, l) async {
      await _smd(t, l, pay: 'k1');
      final loc = await AppLocalizations.delegate.load(_locale(l));
      await t.tap(find.byTooltip(loc.spentSomething));
      await t.pumpAndSettle();
    },
    '32_fatura_ode': (t, l) async {
      final app = await _smd(t, l, pay: 'k1');
      final c = app.store.data!.cards.last;
      await app.store.saveCard(CreditCard(
          id: c.id, name: c.name, statement: c.statement,
          statementDue: c.statementDue, due: c.due, asOf: c.asOf, //
          limit: 5000000, free: 3000000));
      await t.pumpAndSettle();
      final loc = await AppLocalizations.delegate.load(_locale(l));
      final all = find.text(loc.seeAll).first;
      if (all.evaluate().isNotEmpty) {
        await t.ensureVisible(all);
        await t.pumpAndSettle();
        await t.tap(all);
        await t.pumpAndSettle();
      }
      final row = find.text('Telefon');
      await t.scrollUntilVisible(row, 200,
          scrollable: find.byType(Scrollable).first);
      await t.pumpAndSettle();
      await t.tap(row);
      await t.pumpAndSettle();
    },
    '33_maas': (t, l) async {
      await _smd(t, l, pay: 'k1');
      await _open(t, const PlanScreen());
      final edit = find.byIcon(Icons.edit_outlined).first;
      await t.scrollUntilVisible(edit, 200,
          scrollable: find.byType(Scrollable).first);
      await t.pumpAndSettle();
      await t.tap(edit);
      await t.pumpAndSettle();
    },
    '34_gelirler': (t, l) async {
      final app = await _smd(t, l, pay: 'k1');
      final s = app.store;
      final loc = await AppLocalizations.delegate.load(_locale(l));
      final d = s.data!;
      await s.saveSetup(
        currency: d.currency,
        balance: d.balance,
        paycheck: d.paycheck,
        pay: Recurrence(Repeat.monthly, d.pay.anchor,
            usualDay: 31, weekend: Weekend.before),
        living: d.living,
        bills: d.bills,
        cards: d.cards,
        incomes: [
          bill(loc.incomePartner, 4500000, s.today),
          bill(loc.incomeBonus, 6000000, s.today.addDays(9), Repeat.yearly),
        ],
      );
      await _open(t, const SetupScreen(editing: true));
      await t.drag(find.byType(Scrollable).first, const Offset(0, -420));
      await t.pumpAndSettle();
    },
    '35_gelir_geldi': (t, l) async {
      final app = await _smd(t, l, pay: 'k1');
      final s = app.store;
      final loc = await AppLocalizations.delegate.load(_locale(l));
      final d = s.data!;
      await s.saveSetup(
        currency: d.currency,
        balance: d.balance,
        paycheck: d.paycheck,
        pay: d.pay,
        living: d.living,
        bills: d.bills,
        cards: d.cards,
        incomes: [
          bill(loc.incomePartner, 4500000, s.today),
          bill(loc.incomeSide, 900000, s.today.addDays(6)),
        ],
      );
      await t.pumpAndSettle();
    },
    '36_plan_gelirli': (t, l) async {
      final app = await _pump(t, lang: l, paycheck: 2600);
      final s = app.store;
      final loc = await AppLocalizations.delegate.load(_locale(l));
      final d = s.data!;
      await s.saveSetup(
        currency: d.currency,
        balance: d.balance,
        paycheck: d.paycheck,
        pay: d.pay,
        living: d.living,
        bills: d.bills,
        incomes: [bill(loc.incomePartner, 120000, Day(2027, 1, 20))],
      );
      await _open(t, const PlanScreen());
    },
    '37_yillik': (t, l) async {
      final app = await _pump(t, lang: l, pro: false);
      app.subscription.yearly = r'$39.99';
      await _open(t, const SubscribeScreen());
    },
    '41_bugun_alt': (t, l) async {
      final app = await _smd(t, l, pay: 'k1');
      for (final (i, x) in [90000, 45000, 210000, 30000].indexed) {
        await app.store.spend(x + i, essentials: false, cat: Cat.values[i]);
      }
      await t.pumpAndSettle();
      await t.drag(find.byType(Scrollable).first, const Offset(0, -640));
      await t.pumpAndSettle();
    },
    '42_kartlar': (t, l) async {
      await _rich(t, l);
      final loc = await AppLocalizations.delegate.load(_locale(l));
      await t.tap(find.text(loc.tabCards));
      await t.pumpAndSettle();
    },
    '47_limit_eksi': (t, l) async {
      final app = await _smd(t, l, pay: 'k1');
      final c = app.store.data!.cards.last;
      await app.store.saveCard(CreditCard(
          id: c.id, name: c.name, statement: c.statement,
          statementDue: c.statementDue, due: c.due, asOf: c.asOf, //
          limit: 5000000, free: -800000));
      await t.pumpAndSettle();
      await t.drag(find.byType(Scrollable).first, const Offset(0, -330));
      await t.pumpAndSettle();
    },
    '48_kartlar': (t, l) async {
      final app = await _smd(t, l, pay: 'k1');
      for (final (i, c) in app.store.data!.cards.indexed) {
        await app.store.saveCard(CreditCard(
            id: c.id, name: c.name, statement: c.statement,
            statementDue: c.statementDue, due: c.due, asOf: c.asOf, //
            limit: 5000000, free: i == 0 ? 3000000 : 900000));
      }
      final loc = await AppLocalizations.delegate.load(_locale(l));
      await t.tap(find.text(loc.tabCards));
      await t.pumpAndSettle();
    },
    '49_gelir': (t, l) async {
      await _smd(t, l, pay: 'k1');
      final loc = await AppLocalizations.delegate.load(_locale(l));
      await t.tap(find.widgetWithIcon(TextButton, Icons.add_rounded).first);
      await t.pumpAndSettle();
      expect(find.text(loc.incomeHintTalk), findsWidgets);
      if (_shots.contains(l)) await _shot(t, '${l}_50_gelir_bos');
      await t.enterText(find.byType(TextField), '5000');
      await t.pumpAndSettle();
    },
    '51_gider': (t, l) async {
      await _smd(t, l, pay: 'k1');
      final loc = await AppLocalizations.delegate.load(_locale(l));
      await t.tap(find.byTooltip(loc.spentSomething));
      await t.pumpAndSettle();
    },
    '52_komut': (t, l) async {
      await _smd(t, l, pay: 'k1');
      final loc = await AppLocalizations.delegate.load(_locale(l));
      await t.tap(find.byTooltip(loc.spentSomething));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'telefon 600');
      await t.pumpAndSettle();
      expect(find.text(loc.cmdPaid('Telefon')), findsOneWidget);
    },
    '43_analiz': (t, l) async {
      await _smd(t, l, pay: 'k1');
      final loc = await AppLocalizations.delegate.load(_locale(l));
      await t.tap(find.text(loc.tabHistory));
      await t.pumpAndSettle();
    },
    '44_takvim': (t, l) async {
      await _rich(t, l);
      final loc = await AppLocalizations.delegate.load(_locale(l));
      await t.tap(find.text(loc.tabCalendar));
      await t.pumpAndSettle();
    },
    '45_tuslar': (t, l) async {
      await _smd(t, l, pay: 'k1');
      final loc = await AppLocalizations.delegate.load(_locale(l));
      await t.tap(find.byTooltip(loc.spentSomething));
      await t.pumpAndSettle();
      for (final k in ['4', '5', '0']) {
        await t.ensureVisible(find.text(k).last);
        await t.tap(find.text(k).last);
        await t.pumpAndSettle();
      }
    },
    '38_takvim': (t, l) async {
      await _smd(t, l, pay: 'k1');
      await _open(t, const CalendarScreen());
    },
    '39_takvim_eksik': (t, l) async {
      await _pump(t, lang: l, balance: 100);
      await _open(t, const CalendarScreen());
    },
    '40_yaz': (t, l) async {
      await _smd(t, l, pay: 'k1');
      final loc = await AppLocalizations.delegate.load(_locale(l));
      await t.tap(find.byTooltip(loc.spentSomething));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'migros 450');
      await t.pumpAndSettle();
    },
    '12_settings': (t, l) async {
      await _pump(t, lang: l);
      await _open(t, const SettingsScreen());
    },
  };

  for (final lang in _currency.keys) {
    testWidgets('$lang: bütün ekranlar taşmadan açılır', (tester) async {
      debugDisableShadows = false;
      _size(tester, const Size(390, 844));
      for (final e in screens.entries) {
        await e.value(tester, lang);
        expect(tester.takeException(), isNull, reason: '$lang ${e.key}');
        if (_shots.contains(lang)) await _shot(tester, '${lang}_${e.key}');
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      }
      debugDisableShadows = true;
    });
    testWidgets('$lang: küçük telefon ve büyük yazı', (tester) async {
      _size(tester, const Size(320, 568), 1.4);
      for (final e in screens.entries) {
        await e.value(tester, lang);
        expect(tester.takeException(), isNull, reason: '$lang ${e.key}');
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      }
    });
  }

  testWidgets('tek seferlik harcama: ekle, ana ekrandan bul, düzelt, sil',
      (t) async {
    final app = await _smd(t, 'tr', pay: 'k1');
    final l = await AppLocalizations.delegate.load(const Locale('tr'));
    PlanData d() => app.store.data!;
    final costs = d().living.length;
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    // "+ → Gider ekle": baştan tek sefer seçili, her güne yazılmaz.
    await tap(find.byTooltip(l.spentSomething));
    await tap(find.descendant(
        of: find.byType(SpendSheet), matching: find.text(l.addCost)));
    expect(find.text(l.onceHint), findsOneWidget);
    await t.enterText(
        find.descendant(
            of: find.byType(LivingSheet), matching: find.byType(TextField)).first,
        '150');
    await t.enterText(
        find.descendant(
            of: find.byType(LivingSheet), matching: find.byType(TextField)).last,
        'Kahve');
    await _shot(t, 'tr_80_tek_sefer');
    await tap(find.text(l.save));
    expect(d().living, hasLength(costs));
    expect(d().spends.last.note, 'Kahve');
    expect(d().spends.last.amount, 15000);
    expect(d().spends.last.cat, Cat.eatingOut); // addan anlaşıldı
    final id = d().spends.last.id;

    // Ana ekranda görünür; dokununca açılır, tutar düzelir.
    await t.pump(const Duration(seconds: 8));
    await t.pumpAndSettle();
    expect(find.text(l.recentSpends), findsOneWidget);
    await t.ensureVisible(find.text(l.regularCosts));
    await t.pumpAndSettle();
    await _shot(t, 'tr_81_son_harcamalar');
    await tap(find.text('Kahve'));
    await t.enterText(
        find.descendant(
            of: find.byType(LivingSheet), matching: find.byType(TextField)).first,
        '90');
    await tap(find.text(l.payCash));
    final other = d().spentOther + d().spentEssentials;
    await tap(find.text(l.save));
    expect(d().spends.last.id, id);
    expect(d().spends.last.amount, 9000);
    expect(d().spends.last.card, isNull);
    expect(d().spentOther + d().spentEssentials, other + 9000);

    // Silinince para geri gelir.
    await t.pump(const Duration(seconds: 8));
    await t.pumpAndSettle();
    await tap(find.text('Kahve'));
    await tap(find.text(l.delete));
    expect(d().spends.where((x) => x.id == id), isEmpty);
    expect(d().spentOther + d().spentEssentials, other);

    // Yanlışlıkla her güne yazılan gider tek sefere çevrilir.
    await t.pump(const Duration(seconds: 8));
    await t.pumpAndSettle();
    await app.store.saveLiving(const Living(
        id: 'kahve', name: 'Kahve', cat: Cat.eatingOut, amount: 15000,
        every: Every.day, pay: 'k1'));
    await t.pumpAndSettle();
    // Sırası: harcamalar, ödemeler, düzenli giderler.
    await tap(find.text(l.seeAll).last);
    await tap(find.text('Kahve'));
    await tap(find.text(l.everyOnce));
    await tap(find.text(l.save));
    expect(d().living, hasLength(costs));
    expect(d().spends.last.note, 'Kahve');
    expect(d().spends.last.card, 'k1');
  });

  test('telefonun dili: İngiltere İngilizcesi, ABD İngilizcesi ve diğerleri', () {
    Locale pick(List<Locale> wanted) =>
        pickLocale(wanted, AppLocalizations.supportedLocales);
    expect(pick(const [Locale('en', 'GB')]), const Locale('en', 'GB'));
    expect(pick(const [Locale('en', 'AU')]), const Locale('en', 'GB'));
    expect(pick(const [Locale('en', 'US')]), const Locale('en'));
    expect(pick(const [Locale('en', 'CA')]), const Locale('en'));
    expect(pick(const [Locale('en')]), const Locale('en'));
    expect(pick(const [Locale('tr', 'TR'), Locale('en', 'GB')]),
        const Locale('tr'));
    expect(pick(const [Locale('fi'), Locale('en', 'GB')]),
        const Locale('en', 'GB'));
    expect(pick(const []), const Locale('en'));
  });

  test('İngiltere: paund, gün-ay sırası ve Amerikan kelimesi yok', () async {
    final l =
        await AppLocalizations.delegate.load(const Locale('en', 'GB'));
    await initializeDateFormatting();
    expect(l.tabPlan, 'Paydays');
    expect(l.cancel, 'Cancel');
    expect(Money('GBP', 'en-GB').format(129650), '£1,296.50');
    expect(Dates('en-GB').short(Day(2027, 1, 15)), '15 Jan');
    final texts = File('lib/l10n/app_en_GB.arb').readAsStringSync();
    for (final e in (jsonDecode(texts) as Map<String, dynamic>).entries) {
      expect('${e.value}'.toLowerCase(), isNot(contains('paycheck')),
          reason: e.key);
    }
  });

  testWidgets('baştan sona: kurulum → açık → abonelik → plan → ayırma',
      (tester) async {
    _size(tester, const Size(390, 844));
    final app = await _pump(tester, pro: false, withPlan: false);
    expect(app.store.data, isNull);

    // Boş geçilemez.
    Future<void> on() async {
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
    }

    await on();
    expect(find.text('Enter an amount'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '1,140');
    await tester.ensureVisible(find.text('Pick a date').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pick a date').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('15'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Friday, January 15'), findsOneWidget);
    await on();
    await on();
    expect(find.text('Enter an amount'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '412');
    await tester.pump();
    await on();
    expect(app.store.data, isNull);

    // Kira ekle: 1.900, 20 Ocak.
    await tester.ensureVisible(find.widgetWithText(ActionChip, 'Rent'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, 'Rent'));
    await tester.pumpAndSettle();
    final sheetFields = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(TextField),
    );
    await tester.enterText(sheetFields.at(1), '1900');
    await tester.tap(find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text('Pick a date'),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('20'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text('Save'),
    ));
    await tester.pumpAndSettle();
    await _shot(tester, 'akis_1_kurulum');
    await tester.tap(find.text('Check my next paydays'));
    await tester.pumpAndSettle();

    expect(find.text(r'Rent: $760 short'), findsOneWidget);
    await tester.tap(find.text('See how to fix it'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('There is no free trial'),
      findsOneWidget,
    );
    await tester.tap(find.text(r'Subscribe for $5.99 a month'));
    await tester.pumpAndSettle();
    expect(app.subscription.purchases, 1);
    await tester.ensureVisible(find.text('How we got there'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('How we got there'));
    await tester.pumpAndSettle();
    expect(find.text(r'$412'), findsWidgets);

    expect(find.text(r'Rent is $760 short on Jan 20'), findsOneWidget);
    await tester.ensureVisible(find.text('See how to fix it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('See how to fix it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(r'Hold $412'));
    await tester.pumpAndSettle();
    expect(app.store.plan!.safeToSpend, 0);
    await _shot(tester, 'akis_2_ayrildi');
  });

  testWidgets('abonelik yoksa plan ekranı açılmaz; bitince kapanır',
      (tester) async {
    _size(tester, const Size(390, 844));
    final app = await _pump(tester, pro: false);
    expect(find.byTooltip('I spent something'), findsNothing);
    app.subscription.isPro.value = true;
    await tester.pumpAndSettle();
    expect(find.byTooltip('I spent something'), findsOneWidget);
    await _open(tester, const PlanScreen());
    app.subscription.isPro.value = false;
    await tester.pumpAndSettle();
    expect(find.text('Your next paychecks'), findsNothing);
    expect(find.byTooltip('I spent something'), findsNothing);
  });

  testWidgets('iptal, bekleyen ödeme ve kapalı mağaza', (tester) async {
    _size(tester, const Size(390, 844));
    final app = await _pump(tester, pro: false);
    await _open(tester, const SubscribeScreen());
    for (final (outcome, text) in [
      (PurchaseOutcome.cancelled, null),
      (PurchaseOutcome.pending, 'waiting for approval'),
      (PurchaseOutcome.failed, "didn't go through"),
    ]) {
      app.subscription.outcome = outcome;
      await tester.tap(find.text(r'Subscribe for $5.99 a month'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(app.subscription.isPro.value, isFalse);
      if (text != null) expect(find.textContaining(text), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await _pump(tester, pro: false, price: null);
    await _open(tester, const SubscribeScreen());
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('harcama girişi, geri alma ve veri silme', (tester) async {
    _size(tester, const Size(390, 844));
    final app = await _pump(tester);
    final before = app.store.plan!.safeToSpend;
    await tester.tap(find.byTooltip('I spent something'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '20');
    await tester.pumpAndSettle();
    await _shot(tester, 'akis_3_harcama');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(app.store.plan!.safeToSpend, before - 2000);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(app.store.plan!.safeToSpend, before);

    await _open(tester, const SettingsScreen());
    await tester.ensureVisible(find.text('Delete all my data'));
    await tester.tap(find.text('Delete all my data'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(app.store.data, isNull);
    expect(app.reminders.cancelled, greaterThan(0));
    expect(find.text('When do you get paid?'), findsOneWidget);
  });

  testWidgets('hatırlatma: izin verilince kurulur, reddedilince kapalı',
      (tester) async {
    _size(tester, const Size(390, 844));
    final app = await _pump(tester, askReminders: true);
    await tester.ensureVisible(find.text('Turn on reminders'));
    await tester.tap(find.text('Turn on reminders'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(app.store.remindersOn, isTrue);
    expect(app.reminders.scheduled, 1);
  });

  testWidgets('ayda iki maaşta ikinci günde düzenleme kaydedilebilir',
      (tester) async {
    _size(tester, const Size(390, 844));
    final app = await _pump(tester);
    await app.store.saveSetup(
      currency: 'USD',
      balance: 41200,
      paycheck: 114000,
      pay: Recurrence(Repeat.semimonthly, Day(2027, 1, 15), secondDay: 31),
      essentialsPerWeek: 0,
      bills: const [],
    );
    await app.store.confirmPayday(100000);
    expect(app.store.plan!.nextPayday, Day(2027, 1, 31));
    await _open(tester, const SetupScreen(editing: true));
    await tester.enterText(find.byType(TextField).at(1), '1300');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(app.store.data!.paycheck, 130000);
    expect(app.store.plan!.nextPayday, Day(2027, 1, 31));
  });

  testWidgets('ayırma ekranında kalan para doğru, kabulden sonra da aynı',
      (tester) async {
    _size(tester, const Size(390, 844));
    final app = await _pump(tester, paycheck: 1260);
    // 15 Ocak maaşı: 1260 − 132 − 389 − 65 − 240 = 434; açık 400.
    await _open(tester, FixScreen(target: Day(2027, 1, 29)));
    for (var i = 0; i < 2; i++) {
      expect(find.text(r'$434'), findsOneWidget);
      expect(find.text(r'-$400'), findsOneWidget);
      expect(find.text(r'$34'), findsOneWidget);
      if (i == 0) {
        await tester.tap(find.text(r'Hold $400'));
        await tester.pumpAndSettle();
      }
    }
    expect(app.store.plan!.periods[1].free, 3400);
  });

  testWidgets('sekmeler, bakiye kontrolü, borç ve birikim girişi',
      (tester) async {
    _size(tester, const Size(390, 1400));
    final app = await _pump(tester, paycheck: 2600);
    Future<void> save() async {
      await tester.tap(find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Save'),
      ));
      await tester.pumpAndSettle();
    }

    await tester.ensureVisible(find.text('Check my balance').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check my balance').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '400');
    await tester.pump();
    await save();
    expect(find.text(r'You spent $12 more than planned. Your plan is adjusted.'),
        findsOneWidget);
    expect(app.store.data!.spends.single.amount, 1200);

    Future<void> go(String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.pumpAndSettle();
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    await go('Cards');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add a debt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add a debt'));
    await tester.pumpAndSettle();
    final f = find.byType(TextField);
    await tester.enterText(f.at(0), 'Visa');
    await tester.enterText(f.at(1), '1200');
    await tester.enterText(f.at(2), '100');
    await tester.enterText(f.at(3), '24.9');
    await tester.pump();
    await tester.tap(find.text('Pick a date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('25'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await save();
    expect(app.store.data!.debts.single.rateBps, 2490);

    await tester.ensureVisible(find.text('Add a goal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add a goal'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Trip');
    await tester.enterText(find.byType(TextField).at(1), '900');
    await tester.pump();
    await save();
    expect(app.store.data!.goals.single.target, 90000);

    await go('Analysis');
    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    expect(find.text('Between balance checks'), findsOneWidget);
    for (final t in ['Day', 'Month', 'Week']) {
      await tester.tap(find.text(t));
      await tester.pumpAndSettle();
      expect(find.text('Going out'), findsOneWidget);
    }
    await tester.tap(find.byTooltip('Later'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Earlier'));
    await tester.pumpAndSettle();
    await go('Today');
    await go('Paychecks');
    expect(find.text('Your next paychecks'), findsOneWidget);
    expect(find.textContaining('Visa'), findsWidgets);
  });

  testWidgets('neyle ödüyorsun: iki dokunuşta çift sayım kalkar',
      (tester) async {
    _size(tester, const Size(390, 1400));
    final app = await _smd(tester, 'en');
    expect(find.text('How do you pay for everyday costs?'), findsOneWidget);
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Credit card'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Credit card'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Credit card').last);
    await tester.pumpAndSettle();
    expect(app.store.data!.cards.length, 2);
    expect(app.store.data!.living.every((x) => x.pay == 'k1'), isTrue);
    expect(app.store.plan!.current.essentials, 0);
    expect(app.store.plan!.safeToSpend, 3000000);
    // Kartla harcama bugünkü rakamı değiştirmez.
    await tester.tap(find.byTooltip('I spent something'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '500');
    await tester.pump();
    await tester.tap(find.descendant(
        of: find.byType(BottomSheet), matching: find.text('Credit card')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(app.store.data!.spends.single.card, 'k1');
    expect(app.store.plan!.safeToSpend, 3000000);
  });

  testWidgets('kurulum: neyle ödediği sorulmadan kaydedilmez',
      (tester) async {
    _size(tester, const Size(390, 2400));
    final app = await _smd(tester, 'en');
    await _open(tester, const SetupScreen(editing: true));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.byType(SetupScreen), findsOneWidget);
    await tester.tap(find.text('Cash or debit card').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(app.store.data!.living.every((x) => x.pay == Living.cash), isTrue);
  });

  testWidgets('fatura ödendi: kart seçilir, limit düşer, geri alınır',
      (tester) async {
    _size(tester, const Size(390, 2400));
    final app = await _smd(tester, 'en', pay: 'k1');
    final account = app.store.plan!.accountNow;
    await tester.tap(find.text('See all').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Telefon'));
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    Finder inSheet(Finder f) => find.descendant(of: sheet, matching: f);
    await tester.enterText(inSheet(find.byType(TextField)), '2000');
    await tester.pump();
    await tester.tap(inSheet(find.text('Credit card 2')));
    await tester.pumpAndSettle();
    await tester.tap(inSheet(find.byType(FilledButton)));
    await tester.pumpAndSettle();
    final s = app.store.data!.spends.single;
    expect((s.card, s.amount), ('k2', 200000));
    expect(app.store.plan!.accountNow, account);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(app.store.data!.spends, isEmpty);
  });

  testWidgets('tek kapı: yazarak sil, ekle, maaş; üstten gelir', (tester) async {
    _size(tester, const Size(390, 1600));
    final app = await _smd(tester, 'en', pay: 'k1');
    Future<void> write(String text) async {
      await tester.tap(find.byTooltip('I spent something'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), text);
      await tester.pumpAndSettle();
    }

    Future<void> tap(String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.pumpAndSettle();
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    await write('delete telefon');
    await tap('Delete Telefon');
    expect(app.store.data!.bills.any((b) => b.name == 'Telefon'), isFalse);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(app.store.data!.bills.any((b) => b.name == 'Telefon'), isTrue);

    await write('gym 40 on the 20th');
    await tap('Add bill: Gym');
    final gym = app.store.data!.bills.firstWhere((b) => b.name == 'Gym');
    expect((gym.amount, gym.due.anchor), (4000, Day(2027, 1, 20)));

    await write('salary 90000');
    await tap('My salary is now this');
    expect(app.store.data!.paycheck, 9000000);

    // Öneri çıksa da harcama olarak yazılabilir.
    await write('internet 25');
    await tap('Save as spending');
    await tap('Save');
    expect(app.store.data!.spends.last.amount, 2500);

    final account = app.store.plan!.accountNow;
    await tester.tap(find.widgetWithIcon(TextButton, Icons.add_rounded).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '500');
    await tester.pumpAndSettle();
    await tap('It reached my account today');
    expect(app.store.plan!.accountNow, account + 50000);

    // Kapıdan form açılır, kaydedince listede görünür.
    await tester.tap(find.byTooltip('I spent something'));
    await tester.pumpAndSettle();
    await tap('Add a bill');
    expect(find.byType(BillSheet), findsOneWidget);
  });

  for (final lang in ['tr', 'ar', 'de']) {
    testWidgets('ödeme formunda "her gün" günlük gidere geçer ($lang)',
        (t) async {
      _size(t, const Size(390, 1200));
      final app = await _smd(t, lang, pay: 'k1');
      final l = await AppLocalizations.delegate.load(_locale(lang));
      final bills = app.store.data!.bills.length;
      final living = app.store.data!.living.length;
      await t.tap(find.byTooltip(l.spentSomething));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text(l.addBill));
      await t.tap(find.text(l.addBill));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).at(0), 'Yemek');
      await t.enterText(find.byType(TextField).at(1), '300');
      await t.pump();
      await t.tap(find.text(l.repeatMonthly));
      await t.pumpAndSettle();
      await _shot(t, '${lang}_70_her_gun');
      await t.tap(find.text(l.repeatDaily));
      await t.pumpAndSettle();
      expect(find.byType(LivingSheet), findsOneWidget);
      await _shot(t, '${lang}_71_gunluk');
      await t.ensureVisible(find.text(l.save));
      await t.tap(find.text(l.save));
      await t.pumpAndSettle();
      final d = app.store.data!;
      expect(d.bills, hasLength(bills));
      expect(d.living, hasLength(living + 1));
      expect((d.living.last.name, d.living.last.every), ('Yemek', Every.day));
    });
  }

  for (final lang in ['tr', 'de', 'ar']) {
    testWidgets('rakamın hesabı: sohbette kart, ana ekranda dokununca ($lang)',
        (t) async {
      _size(t, const Size(390, 844));
      final app = await _smd(t, lang, pay: '');
      final l = await AppLocalizations.delegate.load(_locale(lang));
      final parts = app.store.plan!.freeParts;
      expect(parts, isNotEmpty);
      await t.tap(find.byKey(const ValueKey('number')));
      await t.pumpAndSettle();
      expect(find.byType(FreeMath), findsOneWidget);
      await _shot(t, '${lang}_80_nasil_hesaplandi');
      await t.tap(find.textContaining(l.essentialsRow).last);
      await t.pumpAndSettle();
      expect(find.text(l.regularCosts), findsWidgets);
      await _shot(t, '${lang}_82_giderler');
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      await t.pumpAndSettle();
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      await t.pumpAndSettle();

      app.economist.answer = const Answer(
          'Paranın çoğu günlük giderlere gidiyor. Hangi satır yanlış?',
          <Object?>[],
          true);
      await app.store.setEconomist(true);
      await t.pumpAndSettle();
      await _open(t, const AskScreen());
      await t.enterText(find.byType(TextField), '???');
      await t.testTextInput.receiveAction(TextInputAction.send);
      await t.pumpAndSettle();
      expect((app.economist.told['values']! as Map)['free'],
          isNotNull);
      expect(find.textContaining(l.essentialsRow), findsOneWidget);
      expect(find.text(l.safeRow), findsOneWidget);
      await _shot(t, '${lang}_81_sohbette_hesap');
      // Sohbet kapanıp açılınca hesap yerinde durur.
      final saved = ChatTurn.parse(app.store.chats.last.turns.last.toJson())!;
      expect(saved.math, hasLength(parts.length + 3));
    });
  }

  for (final lang in ['tr', 'de', 'ar']) {
    testWidgets('yalnızca maaş yazılıyken kartlar ve ana ekran ($lang)',
        (t) async {
      _size(t, const Size(390, 844));
      final app = await _pump(t, lang: lang, withPlan: false);
      final l = await AppLocalizations.delegate.load(_locale(lang));
      final s = app.store;
      await s.saveSetup(
        currency: 'TRY',
        balance: 3000000,
        paycheck: 8000000,
        pay: Recurrence(Repeat.monthly, s.today.addDays(21)),
        bills: const [],
      );
      await t.pumpAndSettle();
      expect(find.text(l.allGoodTitle), findsNothing);
      expect(find.text(l.livingHint), findsOneWidget);
      await _shot(t, '${lang}_85_gidersiz_ana');
      // Eski sürümün 0,01'lik hedefi de düzelir.
      await s.saveGoal(Goal.tryParse({
        'id': Goal.cushionId, 'name': '', 'target': 1, 'perPay': 100000,
      })!);
      await _open(t, const CardsScreen());
      expect(find.textContaining('0,01'), findsNothing);
      final panel = t.getBottomLeft(find.byType(Panel).first).dy;
      final head = t.getTopLeft(find.text(l.cardsTitle)).dy;
      expect(head, greaterThan(panel));
      await _shot(t, '${lang}_86_gidersiz_kartlar');
      await s.saveLiving(const Living(
          id: 'y', name: '', cat: Cat.food, amount: 50000, every: Every.day,
          pay: Living.cash));
      await t.pumpAndSettle();
      expect(s.data!.goals.single.target, greaterThan(1400000));
      await _shot(t, '${lang}_87_giderli_kartlar');
    });
  }

  testWidgets('klavye açılınca son mesaj görünür kalır', (t) async {
    _size(t, const Size(390, 844));
    final app = await _smd(t, 'tr', pay: 'k1');
    app.economist.answer = Answer('Uzun cevap. ' * 25);
    await app.store.setEconomist(true);
    await t.pumpAndSettle();
    await _open(t, const AskScreen());
    for (final q in ['bir', 'iki', 'üç']) {
      await t.enterText(find.byType(TextField), q);
      await t.testTextInput.receiveAction(TextInputAction.send);
      await t.pumpAndSettle();
    }
    await t.tap(find.byType(TextField));
    await t.pump();
    // Klavye iPhone'daki gibi adım adım yükselir.
    for (final h in [200.0, 400.0, 660.0]) {
      t.view.viewInsets = FakeViewPadding(bottom: h);
      await t.pump(const Duration(milliseconds: 50));
    }
    await t.pumpAndSettle();
    final box = t.getTopLeft(find.byType(TextField)).dy;
    final last = t.getBottomLeft(find.byType(SelectableText).last).dy;
    expect(last, lessThan(box));
    // Altında yalnızca kopyala / paylaş satırı var.
    expect(last, greaterThan(box - 130));
    expect(t.state<EditableTextState>(find.byType(EditableText).last)
        .widget.focusNode.hasFocus, isTrue);
    await _shot(t, 'tr_73_klavye_sohbet');
  });

  for (final lang in ['tr', 'ar', 'de']) {
    testWidgets('sohbetten kaydetme: yazarak onay, düğme, geri al ($lang)',
        (t) async {
      _size(t, const Size(390, 844));
      final app = await _smd(t, lang, pay: 'k1');
      final l = await AppLocalizations.delegate.load(_locale(lang));
      app.economist.answer = const Answer('Onaylarsan yemek yazılacak.', [
        {'kind': 'addLiving', 'item': null, 'amount': 500, 'day': null,
          'name': 'yemek', 'every': 'day'},
      ]);
      await app.store.setEconomist(true);
      await t.pumpAndSettle();
      await _open(t, const AskScreen());
      Future<void> say(String q) async {
        await t.enterText(find.byType(TextField), q);
        await t.testTextInput.receiveAction(TextInputAction.send);
        await t.pumpAndSettle();
      }

      final before = app.store.data!.living.length;
      await say('yemek + 500');
      expect(app.store.data!.living, hasLength(before));
      await _shot(t, '${lang}_74_onay_bekler');
      final asked = app.economist.asked.length;
      // Kapanıp açılınca öneri durur.
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      await t.pumpAndSettle();
      await _open(t, const AskScreen());
      await say(lang == 'tr' ? 'onaylıyorum' : 'ok');
      // Yapay zekaya sorulmadan gerçekten kaydedildi.
      expect(app.economist.asked, hasLength(asked));
      final food = app.store.data!.living.last;
      expect((food.name, food.amount, food.pay), ('Yemek', 50000, 'k1'));
      expect(find.textContaining(l.ecoSaved), findsOneWidget);
      expect(find.textContaining(l.ecoByCard), findsOneWidget);
      expect(find.text(l.ecoConfirm), findsNothing);
      await _shot(t, '${lang}_75_kaydedildi');
      await t.tap(find.text(l.undo));
      await t.pumpAndSettle();
      expect(app.store.data!.living, hasLength(before));
      expect(find.text(l.ecoUndone), findsOneWidget);

      // "yemek 1000 nakit": tek seferlik, karttan değil hesaptan.
      app.economist.answer = const Answer('Bugünkü harcaman işlenir.', [
        {'kind': 'spend', 'item': null, 'amount': 100, 'day': null,
          'name': 'yemek', 'every': null, 'pay': 'cash'},
      ]);
      final money = app.store.data!.spentOther;
      final costs = app.store.data!.living.length;
      await say('yemek 100 nakit');
      expect(find.textContaining(l.payCash), findsWidgets);
      await _shot(t, '${lang}_76_nakit_harcama');
      await t.tap(find.text(l.ecoConfirm));
      await t.pumpAndSettle();
      expect(app.store.data!.spentOther, money + 10000);
      expect(app.store.data!.living, hasLength(costs));
      expect(app.store.data!.spends.last.card, isNull);

      // Karta yazılan harcama nakde çevrilir: ikinci kayıt açılmaz.
      app.economist.answer = const Answer('Kartla işlenir.', [
        {'kind': 'spend', 'item': null, 'amount': 70, 'day': null,
          'name': 'yemek', 'every': null, 'pay': 'C1'},
      ]);
      final count = app.store.data!.spends.length;
      final other = app.store.data!.spentOther;
      await say('yemek 70 kartla');
      await t.tap(find.text(l.ecoConfirm));
      await t.pumpAndSettle();
      expect(app.store.data!.spends.last.card, isNotNull);
      app.economist.answer = const Answer('[S1] nakit olacak.', [
        {'kind': 'change', 'item': 'S1', 'amount': null, 'day': null,
          'name': null, 'every': null, 'pay': 'cash'},
      ]);
      await say('geri al nakite çevir');
      await _shot(t, '${lang}_77_nakde_cevir');
      await t.tap(find.text(l.ecoConfirm));
      await t.pumpAndSettle();
      expect(app.store.data!.spends, hasLength(count + 1));
      expect(app.store.data!.spends.last.card, isNull);
      expect(app.store.data!.spentOther, other + 7000);
      app.economist.answer = const Answer('[S1] silinecek.', [
        {'kind': 'remove', 'item': 'S1', 'amount': null, 'day': null,
          'name': null, 'every': null, 'pay': null},
      ]);
      await say('onu sil');
      await t.tap(find.text(l.ecoConfirm));
      await t.pumpAndSettle();
      expect(app.store.data!.spends, hasLength(count));
      expect(app.store.data!.spentOther, other);

      // Günlük giderin ödeme şekli de sohbetten değişir.
      List<int> amounts() =>
          [for (final x in app.store.data!.living) x.amount];
      final daily = amounts();
      expect(app.store.data!.living.every((x) => x.pay != Living.cash), isTrue);
      app.economist.answer = const Answer('Nakit olacak.', [
        {'kind': 'change', 'item': 'L1', 'amount': null, 'day': null,
          'name': null, 'every': null, 'pay': 'cash'},
      ]);
      await say('bunu nakit yap');
      await t.tap(find.text(l.ecoConfirm));
      await t.pumpAndSettle();
      expect(app.store.data!.living.where((x) => x.pay == Living.cash),
          hasLength(1));
      expect(amounts(), daily);

      // Düğmeyle: hesaptan ödenen harcama bugünkü rakamı değiştirir.
      app.economist.answer = const Answer('Hesapta 9.000 olacak.', [
        {'kind': 'balance', 'item': null, 'amount': 9000, 'day': null,
          'name': null, 'every': null},
      ]);
      await say('hesapta 9000 var');
      await t.tap(find.text(l.ecoConfirm));
      await t.pumpAndSettle();
      expect(app.store.data!.balance, 900000);
      // Sonraki soru sonucu bilir; ad sunucuya gitmez.
      app.economist.answer = const Answer('Tamam.');
      await say('peki şimdi');
      final past = app.economist.asked.last.$3;
      expect(past.any((s) => s.text.startsWith('SAVED')), isTrue);
      expect(
          app.economist.asked
              .any((x) => x.$3.any((s) => s.text.startsWith('UNDONE'))),
          isTrue);
      expect(past.every((s) => s.text.isNotEmpty), isTrue);
      expect(t.takeException(), isNull);

      // Vazgeçilen öneri bir daha sorulmaz.
      app.economist.answer = const Answer('Silinsin mi?', [
        {'kind': 'remove', 'item': 'L1', 'amount': null, 'day': null, 'name': null},
      ]);
      await say('sigarayı sil');
      await say(lang == 'de' ? 'nein' : lang == 'ar' ? 'لا' : 'vazgeç');
      expect(find.text(l.ecoCancelled), findsOneWidget);
      expect(find.text(l.ecoConfirm), findsNothing);
      expect(app.store.data!.living, hasLength(before));
    });
  }

  testWidgets('mesaj gönderince sohbet zıplamaz, eski öneri kalkar', (t) async {
    _size(t, const Size(390, 844));
    final app = await _smd(t, 'tr', pay: 'k1');
    await app.store.setEconomist(true);
    await t.pumpAndSettle();
    await _open(t, const AskScreen());
    app.economist.answer = Answer('Uzun cevap. ' * 20);
    Future<List<double>> say(String q) async {
      await t.tap(find.byType(TextField));
      t.view.viewInsets = const FakeViewPadding(bottom: 660);
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), q);
      await t.testTextInput.receiveAction(TextInputAction.send);
      final at = <double>[];
      for (final h in [500.0, 250.0, 0.0, 0.0, 0.0, 0.0]) {
        t.view.viewInsets = FakeViewPadding(bottom: h);
        await t.pump(const Duration(milliseconds: 60));
        at.add(t
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position
            .pixels);
      }
      await t.pumpAndSettle();
      return at;
    }

    for (final q in ['bir', 'iki', 'üç', 'dört']) {
      expect(await say(q), everyElement(0), reason: q);
    }
    expect(t.getBottomLeft(find.byType(SelectableText).last).dy,
        lessThan(t.getTopLeft(find.byType(TextField)).dy));
    app.economist.answer = const Answer('Onaylarsan eklenir.', [
      {'kind': 'addBill', 'item': null, 'amount': 9500, 'day': null,
        'name': 'aidat', 'every': null},
    ]);
    await say('aidat 9500 her ay');
    await say('fatura bu');
    expect(find.byType(CommandRow), findsOneWidget);
    expect(app.store.chats.single.turns.where((x) => x.commands.isNotEmpty),
        hasLength(1));
    await _shot(t, 'tr_76_tek_oneri');
  });

  testWidgets('ana ekran: söz iki satır, dokununca açılır; saat okunur',
      (t) async {
    _size(t, const Size(390, 844));
    t.view.padding = const FakeViewPadding(top: 94);
    t.view.viewPadding = const FakeViewPadding(top: 94);
    final app = await _smd(t, 'tr', pay: 'k1');
    app.economist.answer = Answer('Kartlarından ayda çok para gidiyor. ' * 8);
    await app.store.setEconomist(true);
    await t.pumpAndSettle();
    final small = t.getSize(find.byType(EconomistCard)).height;
    expect(small, lessThan(125));
    await _shot(t, 'tr_77_kart_kisa');
    await t.tap(find.byIcon(Icons.expand_more_rounded).first);
    await t.pumpAndSettle();
    expect(t.getSize(find.byType(EconomistCard)).height, greaterThan(small));
    await t.drag(find.byType(EconomistCard), const Offset(0, -160));
    await t.pumpAndSettle();
    await _shot(t, 'tr_78_saat');
  });

  testWidgets('anlaşılmayan değişiklik için "yazıldı" denmez', (t) async {
    _size(t, const Size(390, 844));
    final app = await _smd(t, 'tr', pay: 'k1');
    app.economist.answer = const Answer('Onaylarsan silinecek.', [
      {'kind': 'remove', 'item': 'B99', 'amount': null, 'day': null, 'name': null},
    ]);
    await app.store.setEconomist(true);
    await t.pumpAndSettle();
    await _open(t, const AskScreen(initial: 'şunu sil'));
    expect(find.text('Onaylarsan silinecek.'), findsNothing);
    expect(find.textContaining('anlayamadım'), findsOneWidget);
  });

  testWidgets('plan değişince ana ekrandaki söz yenilenir', (t) async {
    _size(t, const Size(390, 844));
    final app = await _smd(t, 'tr', pay: 'k1');
    app.economist.answer = const Answer('Birinci söz.');
    await app.store.setEconomist(true);
    await t.pumpAndSettle();
    app.economist.answer = const Answer('İkinci söz.');
    final x = app.store.data!.living.first;
    for (var i = 1; i <= 6; i++) {
      await app.store.saveLiving(x.copyWith(amount: x.amount + i * 100));
      await t.pumpAndSettle();
    }
    // Günde en çok dört; sonrasında eski söz değil, hiç söz gösterilir.
    expect(app.economist.asked, hasLength(4));
    expect(find.text('Birinci söz.'), findsNothing);
    expect(find.text('İkinci söz.'), findsNothing);
  });

  testWidgets('yapay zekanın sözündeki rakam canlıdır, kendi rakamı gösterilmez',
      (t) async {
    _size(t, const Size(390, 844));
    final app = await _smd(t, 'tr', pay: '');
    final l = await AppLocalizations.delegate.load(_locale('tr'));
    final m = Money('TRY', 'tr');
    app.economist.answer = const Answer('Maaşa kadar {free} serbest.');
    await app.store.setEconomist(true);
    await t.pumpAndSettle();
    String said() =>
        'Maaşa kadar ${m.formatFloor(app.store.plan!.safeToSpend)} serbest.';
    final first = said();
    expect(find.text(first), findsOneWidget);
    final asked = app.economist.asked.length;
    await app.store.spend(100000, essentials: false, cat: Cat.eatingOut);
    await t.pumpAndSettle();
    expect(said(), isNot(first));
    expect(find.text(said()), findsOneWidget);
    expect(app.economist.asked, hasLength(asked));
    await _shot(t, 'tr_83_canli_soz');

    await _open(t, const AskScreen());
    Future<void> say(String q) async {
      await t.enterText(find.byType(TextField), q);
      await t.testTextInput.receiveAction(TextInputAction.send);
      await t.pumpAndSettle();
    }

    // Kendi yazdığı rakam ya da uydurduğu ad: uygulamanın hesabı görünür.
    for (final bad in ['Elinde 9.999 var.', 'Elinde {uydurma} var.']) {
      app.economist.answer = Answer(bad);
      await say('ne kadar');
      expect(find.textContaining('9.999'), findsNothing);
    }
    expect(find.text(l.ecoMathOnly), findsNWidgets(2));
    await _shot(t, 'tr_84_kendi_hesabi');
    // Sorulan hesap telefonda, plan motoruyla yapılır.
    app.economist
      ..calc = const [
        {'kind': 'buy', 'item': null, 'amount': 500, 'months': null, 'date': null},
      ]
      ..answer = const Answer('Olur, {r1_rest} kalır.');
    final rest = app.store.plan!.safeToSpend - 50000;
    await say('500 harcasam');
    expect(find.text('Olur, ${m.formatFloor(rest)} kalır.'), findsOneWidget);  });

  testWidgets('limiti yetmeyen kartla kaydedilmez, limit düzeltilince olur',
      (tester) async {
    _size(tester, const Size(390, 2400));
    final app = await _smd(tester, 'en', pay: 'k1');
    final c = app.store.data!.cards.last;
    await app.store.saveCard(CreditCard(
        id: c.id, name: c.name, statement: c.statement,
        statementDue: c.statementDue, due: c.due, asOf: c.asOf, //
        limit: 5000000, free: 10000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('See all').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Telefon'));
    await tester.pumpAndSettle();
    Finder last(Finder f) =>
        find.descendant(of: find.byType(BottomSheet).last, matching: f);
    await tester.tap(last(find.text(c.name)));
    await tester.pumpAndSettle();
    await tester.tap(last(find.byType(FilledButton)));
    await tester.pumpAndSettle();
    expect(app.store.data!.spends, isEmpty);
    expect(app.store.cardsLeft['k2'], 10000);
    await _shot(tester, 'akis_4_limit');
    await tester.tap(find.text('Correct the limit').last);
    await tester.pumpAndSettle();
    await tester.enterText(last(find.byType(TextField)), '20000');
    await tester.pump();
    await tester.tap(last(find.text('Save')));
    await tester.pumpAndSettle();
    expect(app.store.cardsLeft['k2'], 2000000);
    await tester.tap(last(find.byType(FilledButton)));
    await tester.pumpAndSettle();
    expect(app.store.data!.spends.single.card, 'k2');
    expect(app.store.cardsLeft['k2'], lessThan(2000000));
  });

  testWidgets('yazıyla harcama: tür ve kart anlaşılır, seçim öğrenilir',
      (tester) async {
    _size(tester, const Size(390, 1400));
    final app = await _smd(tester, 'en', pay: 'k1');
    Future<void> type(String text, [String? pick]) async {
      await tester.tap(find.byTooltip('I spent something'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), text);
      await tester.pumpAndSettle();
      if (pick != null) {
        await tester.ensureVisible(find.text(pick));
        await tester.pumpAndSettle();
        await tester.tap(find.text(pick));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }

    await type('migros 450');
    var s = app.store.data!.spends.last;
    expect((s.amount, s.cat, s.note), (45000, Cat.food, 'migros'));
    await type('hazal 80', 'Fun');
    await type('hazal 90');
    s = app.store.data!.spends.last;
    expect((s.amount, s.cat, s.note), (9000, Cat.fun, 'hazal'));
  });

  testWidgets('takvimden fatura ödenir ve maaş değiştirilir', (tester) async {
    _size(tester, const Size(390, 2400));
    final app = await _smd(tester, 'en', pay: 'k1');
    await _open(tester, const CalendarScreen());
    final day = app.store.plan!.nextPayday;
    if (find.byKey(ValueKey(day)).evaluate().isEmpty) {
      await tester.tap(find.byTooltip('Later'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(ValueKey(day)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Payday').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '90000');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(app.store.plan!.periods[1].income, 9000000);
  });

  testWidgets('maaş ekranında zam yazılır', (tester) async {
    _size(tester, const Size(390, 1400));
    final app = await _smd(tester, 'en', pay: 'k1');
    await _open(tester, const PlanScreen());
    await tester.tap(find.byIcon(Icons.edit_outlined).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '90000');
    await tester.pump();
    await tester.tap(find.text('From now on'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(app.store.plan!.periods.skip(1).map((p) => p.income).toSet(),
        {9000000});
  });

  testWidgets('eş maaşı eklenir, geldiğinde onaylanır', (tester) async {
    _size(tester, const Size(390, 2400));
    final app = await _smd(tester, 'en', pay: 'k1');
    await _open(tester, const SetupScreen(editing: true));
    await tester.tap(find.widgetWithText(ActionChip, "Partner's pay"));
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    Finder inSheet(Finder f) => find.descendant(of: sheet, matching: f);
    await tester.enterText(inSheet(find.byType(TextField)).at(1), '45000');
    await tester.tap(inSheet(find.text('Pick a date')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(inSheet(find.text('Save')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(app.store.data!.incomes.single.amount, 4500000);
    final account = app.store.plan!.accountNow;
    await tester.tap(find.text('Yes, it arrived').first);
    await tester.pumpAndSettle();
    await tester.tap(inSheet(find.text('Yes, it arrived')));
    await tester.pumpAndSettle();
    expect(app.store.plan!.accountNow, account + 4500000);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(app.store.plan!.accountNow, account);
  });

  testWidgets('yedek al, sil, ilk ekrandan geri yükle', (tester) async {
    _size(tester, const Size(390, 2400));
    final files = _Files();
    backupFiles = files;
    final app = await _pump(tester);
    final before = jsonEncode(app.store.data!.toJson());
    await _open(tester, const SettingsScreen());
    await tester.tap(find.text('Save a backup file'));
    await tester.pumpAndSettle();
    expect(files.name, 'Saldovero-2027-01-12.json');
    await app.store.eraseAll();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    final again = await _pump(tester, withPlan: false);
    final text = files.text;
    files.text = 'x';
    await tester.tap(find.text('Restore from a backup'));
    await tester.pumpAndSettle();
    expect(again.store.data, isNull);
    files.text = text;
    await tester.tap(find.text('Restore from a backup'));
    await tester.pumpAndSettle();
    expect(jsonEncode(again.store.data!.toJson()), before);
    expect(find.byTooltip('I spent something'), findsOneWidget);
  });

  testWidgets('yıllık seçenek yalnızca mağazada varsa çıkar', (tester) async {
    _size(tester, const Size(390, 2000));
    final app = await _pump(tester, pro: false);
    await _open(tester, const SubscribeScreen());
    expect(find.textContaining('Yearly'), findsNothing);
    app.subscription.yearly = r'$39.99';
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    await _open(tester, const SubscribeScreen());
    await tester.tap(find.text(r'Yearly $39.99'));
    await tester.pumpAndSettle();
    expect(find.textContaining('renews every year'), findsOneWidget);
    await tester.tap(find.text(r'Subscribe for $39.99 a year'));
    await tester.pumpAndSettle();
    expect(app.subscription.boughtYearly, isTrue);
  });

  testWidgets('abone olmayan da ayarlara ulaşır', (tester) async {
    _size(tester, const Size(390, 844));
    await _pump(tester, pro: false);
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Delete all my data'), findsOneWidget);
    expect(find.text('Reminders'), findsNothing);
  });

  for (final (seed, lang, pro) in [
    (1, 'en', true), (2, 'ar', true), (3, 'tr', false), (4, 'ja', true), //
    (5, 'de', true), (6, 'en', false),
  ]) {
    testWidgets('maymun testi $lang/$seed: rastgele 400 dokunuş',
        (tester) async {
      _size(tester, const Size(390, 844));
      final app = await _pump(tester, lang: lang, pro: pro);
      final rnd = Random(seed);
      const texts = ['', '0', '12,5', '-40', '1.140', '999999999', '٤٠', 'x'];
      for (var i = 0; i < 400; i++) {
        final fields = find.byType(TextField).hitTestable();
        if (fields.evaluate().isNotEmpty && rnd.nextInt(3) == 0) {
          await tester.enterText(
            fields.at(rnd.nextInt(fields.evaluate().length)),
            texts[rnd.nextInt(texts.length)],
          );
        } else {
          final targets = find
              .byWidgetPredicate((w) =>
                  (w is InkResponse && w.onTap != null) ||
                  (w is Checkbox && w.onChanged != null))
              .hitTestable();
          final n = targets.evaluate().length;
          if (n == 0) {
            await tester.tapAt(const Offset(195, 20));
          } else {
            await tester.tap(targets.at(rnd.nextInt(n)), warnIfMissed: false);
          }
        }
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pump(const Duration(milliseconds: 700));
        final Object? e = tester.takeException();
        expect(e, isNull,
            reason: '$lang adım $i\n${e is Error ? e.stackTrace : ''}');
        final plan = app.store.plan;
        if (plan != null) {
          expect(plan.safeToSpend, greaterThanOrEqualTo(0));
        }
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });
  }

  for (final lang in ['tr', 'ar', 'de']) {
    testWidgets('ekonomist: izin, soru, öneri ($lang)', (t) async {
      _size(t, const Size(390, 844));
      final app = await _smd(t, lang, pay: 'k1');
      final l = await AppLocalizations.delegate.load(_locale(lang));
      app.economist.answer = const Answer(
          'Bu ay açık veriyorsun. En büyük ödemen [B1]; önce onu öde.', [
        {'kind': 'paid', 'item': 'B1', 'amount': null, 'day': null, 'name': null},
        {'kind': 'remove', 'item': 'B99', 'amount': null, 'day': null, 'name': null},
      ]);
      await _open(t, const AskScreen(initial: 'Kirayı ne yapayım?'));
      // İzin verilmeden hiçbir şey gitmez.
      expect(find.text(l.ecoKeeps), findsOneWidget);
      expect(app.economist.asked, isEmpty);
      List<(String, Map<String, Object?>, List<Said>)> mine() =>
          app.economist.asked.where((a) => a.$1 != l.ecoDaily).toList();
      if (lang != 'de') await _shot(t, '${lang}_60_izin');
      await t.tap(find.text(l.ecoAllow));
      await t.pumpAndSettle();
      expect(mine(), hasLength(1));
      expect(app.store.economistOn, isTrue);
      expect(find.textContaining('[B1]'), findsNothing);
      expect(find.byType(CommandRow), findsOneWidget);
      if (lang != 'de') await _shot(t, '${lang}_61_cevap');
      // İkinci soru öncekini bağlam olarak taşır.
      app.economist.error = AskFailed('x');
      await t.enterText(find.byType(TextField), 'peki ya kart');
      await t.testTextInput.receiveAction(TextInputAction.send);
      await t.pumpAndSettle();
      expect(mine().last.$3, hasLength(2));
      expect(find.text(l.ecoFail), findsOneWidget);
      await app.store.eraseAll();
      expect(app.store.economistOn, isNull);
    });
  }

  for (final (size, scale) in [
    (const Size(390, 844), 1.0),
    (const Size(375, 667), 1.6),
  ]) {
    testWidgets('ekonomist: klavye açılınca kutu yerinde kalır $size', (t) async {
      _size(t, size, scale);
      final app = await _smd(t, 'tr', pay: 'k1');
      await app.store.setEconomist(true);
      await _open(t, const AskScreen());
      await t.tap(find.byType(TextField));
      await t.pump();
      t.view.viewInsets = const FakeViewPadding(bottom: 600);
      await t.pumpAndSettle();
      expect(t.testTextInput.isVisible, isTrue);
      expect(
          t.state<EditableTextState>(find.byType(EditableText)).widget.focusNode
              .hasFocus,
          isTrue);
      expect(t.getBottomLeft(find.byType(TextField)).dy,
          lessThanOrEqualTo(size.height - 300));
      expect(t.takeException(), isNull);
      if (scale == 1) await _shot(t, 'tr_64_klavye');
    });
  }

  testWidgets('ufuk: noktanın altındaki gün hep yazılır', (t) async {
    _size(t, const Size(390, 844));
    await _smd(t, 'tr', pay: 'k1');
    // 24 günlük dönem: tarihler atlayarak yazılır.
    for (final x in [60.0, 130.0, 185.0, 250.0, 330.0]) {
      await t.tapAt(Offset(x, 330));
      await t.pumpAndSettle();
      final h = find.byType(Horizon);
      final date = t
          .widgetList<Text>(find.descendant(of: h, matching: find.byType(Text)))
          .map((w) => w.data ?? '')
          .firstWhere((s) => RegExp(r'^\d+ (Oca|Şub)$').hasMatch(s));
      expect(find.descendant(of: h, matching: find.text(date.split(' ').first)),
          findsOneWidget, reason: date);
      if (x == 185) await _shot(t, 'tr_65_ufuk');
    }
  });

  for (final lang in ['tr', 'ar', 'de']) {
    testWidgets('ekonomist ana ekranda: günde bir kez, kişiye özel ($lang)',
        (t) async {
      _size(t, const Size(390, 844));
      final app = await _smd(t, lang, pay: 'k1');
      final l = await AppLocalizations.delegate.load(_locale(lang));
      // İzin yokken kart görünür ama hiçbir şey gitmez.
      expect(find.byType(EconomistCard), findsOneWidget);
      expect(app.economist.asked, isEmpty);
      app.economist.answer = const Answer('En büyük yük [B1].');
      await app.store.setEconomist(true);
      await t.pumpAndSettle();
      expect(app.economist.asked.single.$1, l.ecoDaily);
      expect(find.textContaining('[B1]'), findsNothing);
      expect(app.store.insight!.raw, 'En büyük yük [B1].');
      await _shot(t, '${lang}_66_ekonomist_kart');
      // Aynı gün ikinci kez sorulmaz.
      await app.store.spend(1000, essentials: false, cat: Cat.food);
      await t.pumpAndSettle();
      expect(app.economist.asked, hasLength(1));
      // Kapatınca söz de kart da gider.
      await app.store.setEconomist(false);
      await t.pumpAndSettle();
      expect(app.store.insight, isNull);
      expect(find.text(l.ecoTitle), findsNothing);
    });
  }

  for (final lang in ['tr', 'ar', 'de']) {
    testWidgets('sohbetler: sıra, kayıt, yeni, bağlama, silme ($lang)',
        (t) async {
      _size(t, const Size(390, 844));
      final app = await _smd(t, lang, pay: 'k1');
      final l = await AppLocalizations.delegate.load(_locale(lang));
      app.economist.answer = const Answer('A [B1].');
      await app.store.setEconomist(true);
      await t.pumpAndSettle();
      Future<void> say(String q) async {
        await t.enterText(find.byType(TextField), q);
        await t.testTextInput.receiveAction(TextInputAction.send);
        await t.pumpAndSettle();
      }

      await _open(t, const AskScreen());
      await say('ilk soru');
      await say('ikinci soru');
      // Eski yukarıda, yeni altta.
      expect(t.getTopLeft(find.text('ikinci soru')).dy,
          greaterThan(t.getTopLeft(find.text('ilk soru').last).dy));
      expect(app.economist.asked.last.$3, hasLength(2));
      expect(app.store.chats.single.turns, hasLength(2));
      expect(app.store.chats.single.title, 'ilk soru');
      await _shot(t, '${lang}_67_sohbet');

      // Yeni sohbet öncekini taşımaz.
      await t.tap(find.byTooltip(l.chatNew));
      await t.pumpAndSettle();
      expect(find.text('ilk soru'), findsNothing);
      await say('başka konu');
      expect(app.economist.asked.last.$3, isEmpty);
      expect(app.store.chats, hasLength(2));

      // Bağlanan sohbet, günüyle birlikte gider.
      await t.tap(find.byTooltip(l.chatLink));
      await t.pumpAndSettle();
      await _shot(t, '${lang}_68_bagla');
      await t.tap(find.text('ilk soru'));
      await t.pumpAndSettle();
      await t.tap(find.text(l.save));
      await t.pumpAndSettle();
      await say('ikisini karşılaştır');
      final past = app.economist.asked.last.$3;
      expect(past, hasLength(6));
      expect(past.first.from, isNotNull);
      expect(past.last.from, isNull);
      expect(past.any((s) => s.text.contains('[B1]')), isTrue);

      // Kapatıp açınca bugünkü sohbet kaldığı yerden sürer.
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      await t.pumpAndSettle();
      await _open(t, const AskScreen());
      expect(find.text('ikisini karşılaştır'), findsOneWidget);

      // Kopyala düğmesi çalışır.
      await t.tap(find.byTooltip(l.copy).first);
      await t.pumpAndSettle();
      expect(find.text(l.copied), findsOneWidget);

      // Yan menü: ara, seç; silinen sohbetin bağı da kalkar.
      await t.tap(find.byTooltip(l.chatList));
      await t.pumpAndSettle();
      expect(find.text(l.tabToday), findsWidgets);
      await _shot(t, '${lang}_69_sohbetler');
      final menu = find.byType(ChatDrawer);
      Finder inMenu(Finder f) => find.descendant(of: menu, matching: f);
      await t.enterText(inMenu(find.byType(TextField)), 'ILK SORU');
      await t.pumpAndSettle();
      expect(inMenu(find.byType(ListTile)), findsOneWidget);
      await t.tap(inMenu(find.byIcon(Icons.more_vert_rounded)));
      await t.pumpAndSettle();
      await t.tap(find.text(l.delete));
      await t.pumpAndSettle();
      await t.tap(find.text(l.delete).last);
      await t.pumpAndSettle();
      expect(app.store.chats.single.title, 'başka konu');
      expect(app.store.chats.single.linked, isEmpty);
      await app.store.eraseAll();
      expect(app.store.chats, isEmpty);
    });
  }

  testWidgets('ekonomist: boş ekran ve + satırından soru', (t) async {
    _size(t, const Size(390, 844));
    final app = await _smd(t, 'tr', pay: 'k1');
    await app.store.setEconomist(true);
    await t.pumpAndSettle();
    await _open(t, const AskScreen());
    await _shot(t, 'tr_62_sor');
    expect(find.text('Nereden kısabilirim?'), findsOneWidget);
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await t.pumpAndSettle();
    app.economist.answer = const Answer('Tamam.');
    await t.tap(find.byTooltip(
        (await AppLocalizations.delegate.load(const Locale('tr'))).spentSomething));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'bu ay tatile gitsem olur mu?');
    await t.pumpAndSettle();
    await _shot(t, 'tr_63_arti_soru');
    await t.tap(find.text('Ekonomistine sor').last);
    await t.pumpAndSettle();
    expect(app.economist.asked.last.$1, 'bu ay tatile gitsem olur mu?');
    expect(find.text('Tamam.'), findsOneWidget);
  });

  testWidgets('maaş günü: onay yeni dönemi açar', (tester) async {
    _size(tester, const Size(390, 844));
    final app = await _pump(tester, today: Day(2027, 1, 15));
    expect(find.text("It's payday."), findsOneWidget);
    await tester.tap(find.text("That's right, start my new plan"));
    await tester.pumpAndSettle();
    expect(find.byTooltip('I spent something'), findsOneWidget);
    expect(app.store.plan!.nextPayday, Day(2027, 1, 29));
  });
}
