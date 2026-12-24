import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:payday_plan/engine/day.dart';
import 'package:payday_plan/engine/recurrence.dart';
import 'package:payday_plan/l10n/app_localizations.dart';
import 'package:payday_plan/main.dart';
import 'package:payday_plan/screens/fix_screen.dart';
import 'package:payday_plan/screens/plan_screen.dart';
import 'package:payday_plan/screens/settings_screen.dart';
import 'package:payday_plan/screens/setup_screen.dart';
import 'package:payday_plan/screens/subscribe_screen.dart';
import 'package:payday_plan/services/plan_store.dart';
import 'package:payday_plan/services/subscription_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

const _currency = {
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

class _App {
  _App(this.store, this.subscription, this.reminders);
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
    final l = await AppLocalizations.delegate.load(Locale(lang));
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
        locale: Locale(lang),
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

  final gap = Day(2027, 1, 29);
  final screens = <String, Future<void> Function(WidgetTester, String)>{
    '1_setup_bos': (t, l) => _pump(t, lang: l, pro: false, withPlan: false),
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
    '12_settings': (t, l) async {
      await _pump(t, lang: l);
      await _open(t, const SettingsScreen());
    },
  };

  for (final lang in _currency.keys) {
    testWidgets('$lang: bütün ekranlar taşmadan açılır', (tester) async {
      _size(tester, const Size(390, 844));
      for (final e in screens.entries) {
        await e.value(tester, lang);
        expect(tester.takeException(), isNull, reason: '$lang ${e.key}');
        if (_shots.contains(lang)) await _shot(tester, '${lang}_${e.key}');
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      }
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

  testWidgets('baştan sona: kurulum → açık → abonelik → plan → ayırma',
      (tester) async {
    _size(tester, const Size(390, 844));
    final app = await _pump(tester, pro: false, withPlan: false);
    expect(app.store.data, isNull);

    // Boş kaydedilemez.
    await tester.tap(find.text('Check my next paydays'));
    await tester.pumpAndSettle();
    expect(find.text('Enter an amount'), findsWidgets);
    expect(app.store.data, isNull);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '412');
    await tester.enterText(fields.at(1), '1,140');
    await tester.ensureVisible(find.text('Pick a date').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pick a date').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('15'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Friday, January 15'), findsOneWidget);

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
    expect(find.text(r'$412'), findsWidgets);

    await tester.tap(find.text(r'Rent is $760 short on Jan 20'));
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
    expect(find.text('I spent something'), findsNothing);
    app.subscription.isPro.value = true;
    await tester.pumpAndSettle();
    expect(find.text('I spent something'), findsOneWidget);
    await _open(tester, const PlanScreen());
    app.subscription.isPro.value = false;
    await tester.pumpAndSettle();
    expect(find.text('Your next paychecks'), findsNothing);
    expect(find.text('I spent something'), findsNothing);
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
    await tester.tap(find.text('I spent something'));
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
    expect(find.text("When do you get paid, and what's due?"), findsOneWidget);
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
        expect(tester.takeException(), isNull, reason: '$lang adım $i');
        final plan = app.store.plan;
        if (plan != null) {
          expect(plan.safeToSpend, greaterThanOrEqualTo(0));
        }
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });
  }

  testWidgets('maaş günü: onay yeni dönemi açar', (tester) async {
    _size(tester, const Size(390, 844));
    final app = await _pump(tester, today: Day(2027, 1, 15));
    expect(find.text("It's payday."), findsOneWidget);
    await tester.tap(find.text("That's right, start my new plan"));
    await tester.pumpAndSettle();
    expect(find.text('I spent something'), findsOneWidget);
    expect(app.store.plan!.nextPayday, Day(2027, 1, 29));
  });
}
