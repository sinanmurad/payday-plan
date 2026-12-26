// Mağaza görselleri: uygulamanın gerçek ekranları, örnek rakamlarla.
// Yalnızca STORE_SHOTS=true ile çalışır; 1320×2868 (6,9 inç) üretir.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:payday_plan/app_scope.dart';
import 'package:payday_plan/engine/day.dart';
import 'package:payday_plan/engine/ledger.dart';
import 'package:payday_plan/engine/money.dart';
import 'package:payday_plan/engine/recurrence.dart';
import 'package:payday_plan/l10n/app_localizations.dart';
import 'package:payday_plan/main.dart';
import 'package:payday_plan/screens/ask_screen.dart';
import 'package:payday_plan/screens/buy_screen.dart';
import 'package:payday_plan/screens/cards_screen.dart';
import 'package:payday_plan/screens/plan_screen.dart';
import 'package:payday_plan/screens/subscribe_screen.dart';
import 'package:payday_plan/services/economist_service.dart';
import 'package:payday_plan/services/plan_store.dart';
import 'package:payday_plan/theme.dart';
import 'package:payday_plan/widgets/scene.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

Locale _locale(String lang) => switch (lang.split('_')) {
      [final l, final c] => Locale(l, c),
      _ => Locale(lang),
    };

// dil: (para birimi, örnek rakam çarpanı)
const _money = {
  'en': ('USD', 1), 'en_GB': ('GBP', 1), 'es': ('MXN', 10), 'pt': ('BRL', 4), 'fr': ('CAD', 1), //
  'de': ('CHF', 3), 'it': ('EUR', 1), 'nl': ('EUR', 1), 'sv': ('SEK', 12),
  'hr': ('EUR', 1), 'el': ('EUR', 1), 'tr': ('TRY', 30), 'ja': ('JPY', 1),
  'ko': ('KRW', 10), 'ar': ('SAR', 4),
};

// Sohbet görseli: ekonomistin cevabı ve onay kelimesi.
const _talk = {
  'en': ('Once you confirm, this is added as a daily cost.', 'confirm'),
  'es': ('Si lo confirmas, se añade como gasto diario.', 'confirmo'),
  'pt': ('Se você confirmar, isso entra como gasto diário.', 'confirmo'),
  'fr': ("Si vous confirmez, c'est ajouté comme dépense quotidienne.", 'je confirme'),
  'de': ('Wenn du bestätigst, wird das als tägliche Ausgabe eingetragen.', 'bestätigen'),
  'it': ('Se confermi, lo aggiungo come spesa giornaliera.', 'confermo'),
  'nl': ('Als je bevestigt, komt dit erbij als dagelijkse uitgave.', 'bevestig'),
  'sv': ('Om du bekräftar läggs det till som en daglig utgift.', 'bekräfta'),
  'hr': ('Ako potvrdiš, dodaje se kao dnevni trošak.', 'potvrđujem'),
  'el': ('Αν επιβεβαιώσεις, προστίθεται ως καθημερινό έξοδο.', 'επιβεβαιώνω'),
  'tr': ('Onaylarsan günlük gider olarak eklenir.', 'onaylıyorum'),
  'ja': ('確定すると、毎日の支出として追加されます。', '確定'),
  'ko': ('확인하면 매일 지출로 추가돼요.', '확인'),
  'ar': ('إذا أكدت، يُضاف كمصروف يومي.', 'أوافق'),
};

final _fallback = <String>[];

Future<void> _fonts() async {
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json'))
      as List<dynamic>;
  for (final f in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(f['family'] as String);
    for (final a in (f['fonts'] as List).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(a['asset'] as String));
    }
    await loader.load();
  }
  final dir = Directory('build/test_fonts');
  if (!dir.existsSync()) return;
  final files = dir.listSync().whereType<File>().toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final (i, file) in files.indexed) {
    final loader = FontLoader('Fallback$i')
      ..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    await loader.load();
    _fallback.add('Fallback$i');
  }
}

const _key = ValueKey('shot');

Future<ui.Image> _capture(WidgetTester t, double ratio) async =>
    (await t.runAsync(() => t
        .renderObject<RenderRepaintBoundary>(find.byKey(_key))
        .toImage(pixelRatio: ratio)))!;

void main() {
  const on = bool.fromEnvironment('STORE_SHOTS');
  sceneHour = () => 19;
  setUpAll(() async {
    await initializeDateFormatting();
    await _fonts();
  });

  for (final lang in _money.keys) {
    testWidgets('mağaza görselleri $lang', skip: !on, (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      debugDisableShadows = false;
      final l = await AppLocalizations.delegate.load(_locale(lang));
      final (currency, k) = _money[lang]!;
      late PlanStore plans;

      late FakeEconomist economist;
      Future<void> app(Widget? screen,
          {bool pro = true, bool rich = false}) async {
        economist = FakeEconomist();
        t.view.devicePixelRatio = 3;
        t.view.physicalSize = const Size(390, 844) * 3;
        t.view.padding = const FakeViewPadding(top: 141);
        SharedPreferences.setMockInitialValues({});
        final store = PlanStore(await SharedPreferences.getInstance(),
            today: () => sampleToday);
        await store.saveSetup(
          currency: currency,
          balance: 48200 * k,
          paycheck: 126000 * k,
          pay: Recurrence(Repeat.biweekly, Day(2027, 1, 15)),
          essentialsPerWeek: 9100 * k,
          bills: [
            for (final b in sampleBills({
              'Phone': l.billPhone,
              'Insurance': l.billInsurance,
              'Electricity': l.billElectric,
              'Loan': l.billLoan,
              'Internet': l.billInternet,
              'Rent': l.billRent,
            }))
              bill(b.name, b.amount * k, b.due.anchor),
          ],
        );
        if (rich) {
          await store.saveSetup(
            currency: currency,
            balance: 88200 * k,
            paycheck: 268000 * k,
            pay: store.data!.pay,
            living: store.data!.living,
            bills: store.data!.bills,
          );
          await store.saveDebt(Debt(
            id: 'card',
            name: l.debtCard,
            owed: 184000 * k,
            asOf: sampleToday,
            payment: 16000 * k,
            due: Recurrence(Repeat.monthly, Day(2027, 1, 25)),
            rateBps: 1990,
          ));
          await store.saveGoal(Goal(
            id: Goal.cushionId,
            name: '',
            target: 300000 * k,
            saved: 24000 * k,
            perPay: 12000 * k,
          ));
        }
        await store.setReminders(true);
        plans = store;
        await t.pumpWidget(RepaintBoundary(
          key: _key,
          child: PaydayApp(
            store: store,
            subscription: FakeSubscription(pro: pro),
            reminders: FakeReminders(),
            economist: economist,
            locale: _locale(lang),
            fontFallback: _fallback,
          ),
        ));
        await t.pumpAndSettle();
        if (screen != null) {
          t
              .state<NavigatorState>(find.byType(Navigator).first)
              .push(MaterialPageRoute<void>(builder: (_) => screen));
          await t.pumpAndSettle();
        }
      }

      final shots = <(String, Widget?, bool, bool)>[
        (l.paywallTitle, null, true, true),
        (l.benefit6Body, const AskScreen(), true, true),
        (l.benefit4, BuyScreen(initial: 9900 * k), true, true),
        (l.benefit5, const CardsScreen(), true, true),
        ('${l.benefit2}. ${l.benefit2Body}', null, false, false),
        ('${l.benefit3}. ${l.benefit3Body}', const PlanScreen(), true, true),
      ];
      for (final (i, (title, screen, pro, rich)) in shots.indexed) {
        Dates.setUp();
        await app(screen, pro: pro, rich: rich);
        if (screen is AskScreen) {
          final (answer, yes) = _talk[lang.split('_').first]!;
          final money = Money(currency, lang.replaceAll('_', '-'));
          economist.answer = Answer(answer, [
            {
              'kind': 'addLiving', 'item': null, 'amount': 1500 * k / money.unit,
              'day': null, 'name': l.catEatingOut.split(RegExp('[,،、]')).first,
              'every': 'day',
            },
          ]);
          await plans.setEconomist(true);
          await t.pumpAndSettle();
          for (final q in [
            '${l.catEatingOut.split(RegExp('[,،、]')).first} + ${money.format(1500 * k)}',
            yes,
          ]) {
            await t.enterText(find.byType(TextField), q);
            await t.testTextInput.receiveAction(TextInputAction.send);
            await t.pumpAndSettle();
          }
          expect(find.textContaining(l.ecoSaved), findsOneWidget);
          expect(find.textContaining(l.todayLabel), findsOneWidget);
        }
        expect(t.takeException(), isNull);
        final image = await _capture(t, 3);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 1));

        t.view.padding = FakeViewPadding.zero;
        t.view.physicalSize = const Size(440, 956) * 3;
        await t.pumpWidget(RepaintBoundary(
          key: _key,
          child: Directionality(
            textDirection: lang == 'ar' ? TextDirection.rtl : TextDirection.ltr,
            child: _Frame(title: title, image: image),
          ),
        ));
        await t.pump();
        expect(t.takeException(), isNull);
        final framed = await _capture(t, 3);
        await t.runAsync(() async {
          final data =
              await framed.toByteData(format: ui.ImageByteFormat.png);
          File('build/store/${lang}_${i + 1}.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(data!.buffer.asUint8List());
        });
        await t.pumpWidget(const SizedBox());
      }
      if (lang == 'en') {
        await app(const SubscribeScreen(), pro: false);
        final image = await _capture(t, 3);
        await t.runAsync(() async {
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          File('build/store/subscribe.png')
              .writeAsBytesSync(data!.buffer.asUint8List());
        });
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 1));
      }
      t.view.reset();
      debugDefaultTargetPlatformOverride = null;
      debugDisableShadows = true;
    });
  }
}

class _Frame extends StatelessWidget {
  const _Frame({required this.title, required this.image});
  final String title;
  final ui.Image image;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: AppColors.deep,
        child: Column(
          children: [
            SizedBox(
              height: 216,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(28, 44, 28, 20),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: 384,
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Sofia',
                          fontFamilyFallback: _fallback,
                          fontSize: 34,
                          height: 1.15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -.6,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(44),
                  child: SizedBox(
                    width: 336,
                    height: 336 * 844 / 390,
                    child: RawImage(image: image, fit: BoxFit.fill),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}
