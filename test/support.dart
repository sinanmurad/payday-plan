import 'package:flutter/foundation.dart';
import 'package:payday_plan/engine/day.dart';
import 'package:payday_plan/engine/ledger.dart';
import 'package:payday_plan/engine/planner.dart';
import 'package:payday_plan/engine/recurrence.dart';
import 'package:payday_plan/l10n/app_localizations.dart';
import 'package:payday_plan/services/economist_service.dart';
import 'package:payday_plan/services/plan_store.dart';
import 'package:payday_plan/services/reminder_service.dart';
import 'package:payday_plan/services/subscription_service.dart';

/// Tasarımdaki örnek: Salı 12 Ocak 2027.
final sampleToday = Day(2027, 1, 12);

Bill bill(String name, int amount, Day due, [Repeat r = Repeat.monthly]) =>
    Bill(id: name, name: name, amount: amount, due: Recurrence(r, due));

List<Bill> sampleBills([Map<String, String> names = const {}]) {
  Bill b(String key, int amount, Day due) => Bill(
        id: key,
        name: names[key] ?? key,
        amount: amount,
        due: Recurrence(Repeat.monthly, due),
      );
  return [
    b('Phone', 6800, Day(2027, 1, 13)),
    b('Insurance', 14600, Day(2027, 1, 14)),
    b('Electricity', 13200, Day(2027, 1, 18)),
    b('Loan', 38900, Day(2027, 1, 20)),
    b('Internet', 6500, Day(2027, 1, 22)),
    b('Rent', 142000, Day(2027, 2, 1)),
  ];
}

PlanInput sampleInput({
  int essentials = 0,
  List<Day> accepted = const [],
  int balance = 41200,
}) =>
    PlanInput(
      balance: balance,
      asOf: sampleToday,
      paycheck: 114000,
      pay: Recurrence(Repeat.biweekly, Day(2027, 1, 15)),
      nextPay: Day(2027, 1, 15),
      essentialsPerWeek: essentials,
      bills: sampleBills(),
      accepted: accepted,
    );

class FakeSubscription implements SubscriptionService {
  FakeSubscription({bool? pro, this.price = r'$5.99', this.yearly})
      : isPro = ValueNotifier(pro);

  @override
  final ValueNotifier<bool?> isPro;
  String? price;
  String? yearly;
  bool? boughtYearly;
  PurchaseOutcome outcome = PurchaseOutcome.success;
  int purchases = 0;

  @override
  Future<void> start() async {}
  @override
  Future<void> refresh() async {}
  @override
  Future<Prices?> prices() async =>
      price == null ? null : Prices(price!, yearly);
  @override
  Future<PurchaseOutcome> buy({bool yearly = false}) async {
    purchases++;
    boughtYearly = yearly;
    if (outcome == PurchaseOutcome.success) isPro.value = true;
    return outcome;
  }

  @override
  Future<bool> restore() async => isPro.value == true;
  @override
  Future<String?> proof() async => isPro.value == true ? 'a.b.c' : null;
}

class FakeEconomist implements EconomistService {
  Answer answer = const Answer('');
  Object? error;
  /// Sorudan anlaşılan hesaplar ve telefonun verdiği rakamlar.
  List<Object?> calc = const [];
  Map<String, Object?> told = const {};
  final asked = <(String, Map<String, Object?>, List<Said>)>[];

  @override
  Future<Answer> ask({
    required String question,
    required String lang,
    required Map<String, Object?> records,
    required Numbers numbers,
    List<Said> past = const [],
    bool home = false,
  }) async {
    asked.add((question, records, past));
    if (error != null) throw error!;
    told = numbers(calc);
    return answer;
  }
}

class FakeReminders implements ReminderService {
  bool allow = true;
  int scheduled = 0;
  int cancelled = 0;

  @override
  Future<bool> askPermission() async => allow;
  @override
  Future<bool> isAllowed() async => allow;
  @override
  Future<void> schedule(Plan plan, AppLocalizations l10n) async => scheduled++;
  @override
  Future<void> cancelAll() async => cancelled++;
}

/// smd'nin ekran görüntülerindeki rakamlar; [pay] verilirse giderler onunla
/// ödeniyor ('k1': "Kredi kartı" ödemesi karta çevrilir).
Future<void> saveSmd(PlanStore s,
    {String currency = 'TRY', String card = 'Kredi kartı', String? pay}) async {
  final today = s.today;
  // Maaş 24 gün, ödemeler 26 gün sonra.
  final payday = today.addDays(24);
  final due = today.addDays(26);
  Living x(String id, Cat c, int amount, Every e) =>
      Living(id: id, name: '', cat: c, amount: amount, every: e);
  await s.saveSetup(
    currency: currency,
    balance: 3000000,
    paycheck: 8000000,
    pay: Recurrence(Repeat.monthly, payday),
    living: [
      x('yol', Cat.transport, 10000, Every.day),
      x('yemek', Cat.eatingOut, 50000, Every.day),
      x('sigara', Cat.smoking, 13000, Every.day),
      x('market', Cat.food, 250000, Every.week),
    ],
    bills: [
      bill('Dogalgaz', 900000, due),
      bill('Elektrik', 150000, due),
      bill('Su', 100000, due),
      bill('Internet', 100000, due),
      bill('Telefon', 500000, due),
      Bill(
          id: 'k1',
          name: card,
          amount: 2000000,
          due: Recurrence(Repeat.monthly, due)),
      Bill(
          id: 'k2',
          name: '$card 2',
          amount: 1500000,
          due: Recurrence(Repeat.monthly, due)),
      bill('Okul', 500000, due),
      bill('Kurs', 750000, due),
    ],
  );
  if (pay != null) await s.payWith(pay);
}
