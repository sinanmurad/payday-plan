import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/cards.dart';
import '../engine/command.dart';
import '../engine/day.dart';
import '../engine/ledger.dart';
import '../engine/planner.dart';
import '../engine/recurrence.dart';
import '../screens/setup_screen.dart';
import '../services/plan_store.dart';
import 'card_forms.dart';
import 'common.dart';
import 'forms.dart';
import 'labels.dart';

/// Yazıya göre yapılabilecekler.
List<Command> commandsFor(BuildContext context, String text) {
  final l = context.l10n;
  final store = AppScope.read(context).store;
  final d = store.data!;
  final found = readCommands(
    text,
    money: context.planMoney,
    lang: context.lang.split(RegExp('[-_]')).first,
    items: [
      for (final b in d.bills) Item(ItemKind.bill, b.id, b.name),
      for (final c in d.cards) Item(ItemKind.card, c.id, c.name),
      for (final x in d.debts) Item(ItemKind.debt, x.id, x.name),
      for (final x in d.incomes) Item(ItemKind.income, x.id, x.name),
      for (final x in d.living) Item(ItemKind.living, x.id, livingName(l, x)),
      for (final g in d.goals)
        if (!g.isCushion && g.name.isNotEmpty)
          Item(ItemKind.goal, g.id, g.name),
    ],
  );
  return [
    for (final c in found)
      // Ödenecek günü kalmayan fatura için "ödendi" denmez.
      if (c.kind != CommandKind.paid || _due(store, c.item!.id) != null) c,
  ];
}

DueBill? _due(PlanStore store, String id) =>
    [...store.billsAhead, ...store.plan!.upcomingBills]
        .where((b) => b.bill.id == id)
        .firstOrNull;

/// Yeni ya da var olan ödeme; form kaydedince her yer güncellenir.
Future<void> addBill(BuildContext context,
    {Bill? bill, String? name, int? amount, Day? date}) async {
  final store = AppScope.read(context).store;
  final before = store.data!;
  final result = await showFormSheet<BillResult>(
    context,
    BillSheet(
      bill: bill,
      initialName: name,
      initialAmount: amount,
      initialDate: date,
      money: context.money(before.currency),
      today: store.today,
      cards: before.cards,
    ),
  );
  if (result == null) return;
  if (result.daily case (final String name, final int? amount)) {
    if (!context.mounted) return;
    return addLiving(context, name: name, amount: amount, instead: bill);
  }
  final saved = result.bill;
  if (result.toCard) {
    if (bill != null) await store.removeBill(bill.id);
    await store.saveCard(cardFromBill(
        saved!, store.today, defaultCloseDays(before.currency)));
  } else if (saved == null) {
    await store.removeBill(bill!.id);
  } else {
    await store.saveBill(saved);
  }
  if (context.mounted) _done(context, before);
}

Future<void> addIncome(BuildContext context, {Bill? income, int? amount}) async {
  final store = AppScope.read(context).store;
  final before = store.data!;
  final result = await showFormSheet<BillResult>(
    context,
    BillSheet(
      bill: income,
      initialName: null,
      initialAmount: amount,
      money: context.money(before.currency),
      today: store.today,
      cards: const [],
      income: true,
    ),
  );
  if (result == null) return;
  final saved = result.bill;
  saved == null
      ? await store.removeIncome(income!.id)
      : await store.saveIncome(saved);
  if (context.mounted) _done(context, before);
}

/// Sürekli yapılan harcama. [instead]: günlük gidere çevrilen fatura.
Future<void> addLiving(BuildContext context,
    {String? name, int? amount, Bill? instead}) async {
  final store = AppScope.read(context).store;
  final before = store.data!;
  final result = await showFormSheet<FormResult<Living>>(
    context,
    LivingSheet(
      money: context.money(before.currency),
      item: null,
      cat: name == null
          ? Cat.food
          : dailyCat(context, name) ?? Cat.other,
      cards: before.cards,
      pay: before.living.lastOrNull?.pay,
      name: name,
      amount: amount,
      every: name == null ? null : Every.day,
    ),
  );
  final saved = result?.value;
  if (saved == null) return;
  await store.saveLiving(saved);
  if (instead != null) await store.removeBill(instead.id);
  if (context.mounted) _done(context, before);
}

/// Bugün hesaba giren, planda olmayan para.
Future<void> incomeArrived(
    BuildContext context, int amount, String name) async {
  final store = AppScope.read(context).store;
  final before = store.data!;
  final id = 'now${DateTime.now().microsecondsSinceEpoch}';
  await store.receive(
      DueBill(
          Bill(
              id: id,
              name: name,
              amount: amount,
              due: Recurrence(Repeat.once, store.today)),
          store.today),
      amount);
  if (context.mounted) _done(context, before);
}

Future<void> salaryIs(BuildContext context, int amount) async {
  final store = AppScope.read(context).store;
  final before = store.data!;
  await store.setBasePay(amount);
  if (context.mounted) _done(context, before);
}

void _done(BuildContext context, PlanData before) {
  // Not açıkken ekran kapanabilir; kayıt baştan alınır.
  final store = AppScope.read(context).store;
  showNote(
    context,
    context.l10n.addedToPlan,
    action: context.l10n.undo,
    onAction: () => store.restore(before),
  );
}

/// Öneri satırları; dokununca yapılır, geri alınabilir.
class CommandRows extends StatelessWidget {
  const CommandRows(this.commands, {super.key, required this.onDone});
  final List<Command> commands;

  /// Sayfayı kapatıp işi yapar.
  final void Function(Future<void> Function(BuildContext)) onDone;

  @override
  Widget build(BuildContext context) => Panel(
        children: [
          for (final (i, c) in commands.indexed) _row(context, c, i == 0),
        ],
      );

  Widget _row(BuildContext context, Command c, bool first) {
    final l = context.l10n;
    final m = context.planMoney;
    final amount = c.amount == null ? '' : m.format(c.amount!);
    final name = c.item?.name ?? c.name ?? '';
    final (icon, tone, title, below) = switch (c.kind) {
      CommandKind.remove =>
        (Icons.delete_outline_rounded, Look.red, l.cmdRemove(name), null),
      CommandKind.paid =>
        (Icons.check_rounded, Look.green, l.cmdPaid(name), c.amount == null ? null : amount),
      CommandKind.change => (
          Icons.edit_rounded, Look.blue, l.cmdChange(name, amount),
          c.day == null ? null : l.cmdDay('${c.day}'), //
        ),
      CommandKind.open =>
        (Icons.edit_rounded, Look.blue, l.cmdOpen(name), null),
      CommandKind.addBill when _isDaily(context, c) => (
          Icons.shopping_basket_rounded,
          Look.green,
          l.cmdAdd(name),
          [l.repeatDaily, if (c.amount != null) amount].join(' · '),
        ),
      CommandKind.addBill => (
          Icons.receipt_long_rounded,
          Look.violet,
          l.cmdAdd(name),
          [if (c.amount != null) amount, if (c.day != null) l.cmdDay('${c.day}')]
              .join(' · '),
        ),
      CommandKind.salary => (
          Icons.payments_rounded, Look.yellow, l.salaryNow,
          '$amount · ${l.salaryNowBody}', //
        ),
      CommandKind.income => (
          Icons.south_west_rounded, Look.green, l.incomeNow,
          '$amount · ${l.incomeNowBody}', //
        ),
      CommandKind.balance => (
          Icons.account_balance_wallet_rounded, Look.green,
          l.cmdBalance(amount), null, //
        ),
      CommandKind.limit =>
        (Icons.credit_card_rounded, Look.blue, l.cmdLimit(name, amount), null),
    };
    return LookRow(
      first: first,
      look: Look.of(icon, tone),
      title: title,
      below: below ?? '',
      amount: '',
      onTap: () => onDone((host) => runCommand(host, c)),
    );
  }
}

/// Yemek, yol, sigara gibi günü olmayan şey fatura değildir.
bool _isDaily(BuildContext context, Command c) =>
    c.daily || c.day == null && dailyCat(context, c.name ?? '') != null;

/// Seçilen öneriyi yapar. [context]: sayfa kapandıktan sonra da yaşayan ekran.
Future<void> runCommand(BuildContext context, Command c) async {
  final store = AppScope.read(context).store;
  final before = store.data!;
  final id = c.item?.id;
  Bill? bill() => before.bills.where((b) => b.id == id).firstOrNull;
  switch (c.kind) {
    case CommandKind.remove:
      switch (c.item!.kind) {
        case ItemKind.bill:
          await store.removeBill(id!);
        case ItemKind.card:
          await store.removeCard(id!);
        case ItemKind.income:
          await store.removeIncome(id!);
        case ItemKind.debt:
          await store.removeDebt(id!);
        case ItemKind.living:
          await store.removeLiving(id!);
        case ItemKind.goal:
          await store.removeGoal(id!);
      }
    case CommandKind.paid:
      return payBill(context, _due(store, id!)!, amount: c.amount);
    case CommandKind.change:
      final b = bill()!;
      await store.saveBill(c.day == null
          ? b.copyWith(amount: c.amount)
          : Bill(
              id: b.id,
              name: b.name,
              amount: c.amount!,
              due: Recurrence(b.due.repeat, nextDayOf(c.day!, store.today)),
              last: b.last,
              pay: b.pay,
            ));
    case CommandKind.open:
      switch (c.item!.kind) {
        case ItemKind.bill:
          return addBill(context, bill: bill());
        case ItemKind.card:
          return editCard(context,
              card: before.cards.firstWhere((x) => x.id == id));
        case ItemKind.income:
          return addIncome(context,
              income: before.incomes.firstWhere((x) => x.id == id));
        case ItemKind.debt:
          return editDebt(context,
              debt: before.debts.firstWhere((x) => x.id == id));
        case ItemKind.living:
          return editLiving(
              context, before.living.firstWhere((x) => x.id == id));
        case ItemKind.goal:
          return editGoal(context,
              goal: before.goals.firstWhere((x) => x.id == id));
      }
    case CommandKind.addBill when _isDaily(context, c):
      return addLiving(context, name: c.name, amount: c.amount);
    case CommandKind.addBill:
      final day = c.day == null ? null : nextDayOf(c.day!, store.today);
      if (c.amount == null || day == null) {
        return addBill(context, name: c.name, amount: c.amount, date: day);
      }
      await store.saveBill(Bill(
        id: newId(),
        name: c.name!,
        amount: c.amount!,
        due: Recurrence(Repeat.monthly, day),
      ));
    case CommandKind.salary:
      await store.setBasePay(c.amount!);
    case CommandKind.income:
      return incomeArrived(context, c.amount!, context.l10n.incomeRow);
    case CommandKind.balance:
      await store.setBalance(c.amount!);
    case CommandKind.limit:
      final card = before.cards.firstWhere((x) => x.id == id);
      if (card.limit == 0) return editCard(context, card: card);
      await store.setFree(id!, c.amount!);
  }
  if (context.mounted) _done(context, before);
}
