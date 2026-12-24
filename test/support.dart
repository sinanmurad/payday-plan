import 'package:flutter/foundation.dart';
import 'package:payday_plan/engine/day.dart';
import 'package:payday_plan/engine/planner.dart';
import 'package:payday_plan/engine/recurrence.dart';
import 'package:payday_plan/l10n/app_localizations.dart';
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
  FakeSubscription({bool? pro, this.price = r'$5.99'})
      : isPro = ValueNotifier(pro);

  @override
  final ValueNotifier<bool?> isPro;
  String? price;
  PurchaseOutcome outcome = PurchaseOutcome.success;
  int purchases = 0;

  @override
  Future<void> start() async {}
  @override
  Future<void> refresh() async {}
  @override
  Future<String?> monthlyPrice() async => price;
  @override
  Future<PurchaseOutcome> buy() async {
    purchases++;
    if (outcome == PurchaseOutcome.success) isPro.value = true;
    return outcome;
  }

  @override
  Future<bool> restore() async => isPro.value == true;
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
