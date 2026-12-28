import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/cards.dart';
import '../engine/command.dart';
import '../engine/day.dart';
import '../engine/ledger.dart';
import '../engine/planner.dart';
import '../engine/quick.dart';
import '../engine/recurrence.dart';
import '../screens/setup_screen.dart';
import '../l10n/app_localizations.dart';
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
    {Bill? bill, String? name, int? amount, Day? date, bool quiet = false}) async {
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
    return addLiving(context, name: name, amount: amount, instead: bill, quiet: quiet);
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
  if (!quiet && context.mounted) _done(context, before);
}

Future<void> addIncome(BuildContext context,
    {Bill? income, int? amount, bool quiet = false}) async {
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
  if (!quiet && context.mounted) _done(context, before);
}

/// Sürekli yapılan harcama. [instead]: günlük gidere çevrilen fatura.
Future<void> addLiving(BuildContext context,
    {String? name, int? amount, Bill? instead, Every? every, bool quiet = false}) async {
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
      every: every ?? (name == null ? null : Every.day),
      once: true,
    ),
  );
  final saved = result?.value;
  if (saved == null) return;
  if (result is Once) {
    if (instead != null) await store.removeBill(instead.id);
    if (context.mounted) {
      await recordSpend(context, saved,
          before: before, quiet: quiet, inside: (result! as Once).inside);
    }
    return;
  }
  await store.saveLiving(saved);
  if (instead != null) await store.removeBill(instead.id);
  if (!quiet && context.mounted) _done(context, before);
}

/// Bugün hesaba giren, planda olmayan para.
Future<void> incomeArrived(
    BuildContext context, int amount, String name,
    {bool quiet = false}) async {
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
  if (!quiet && context.mounted) _done(context, before);
}

Future<void> salaryIs(BuildContext context, int amount) async {
  const quiet = false;
  final store = AppScope.read(context).store;
  final before = store.data!;
  await store.setBasePay(amount);
  if (!quiet && context.mounted) _done(context, before);
}

void _done(BuildContext context, PlanData before) {
  // Not açıkken ekran kapanabilir; kayıt baştan alınır.
  final store = AppScope.read(context).store;
  showNote(
    context,
    withChange(context, context.l10n.addedToPlan, before),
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
          for (final (i, c) in commands.indexed)
            CommandRow(c,
                first: i == 0,
                onTap: () => onDone((host) => runCommand(host, c))),
        ],
      );
}

class CommandRow extends StatelessWidget {
  const CommandRow(this.command,
      {super.key, required this.first, required this.onTap});
  final Command command;
  final bool first;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, tone, title, below) = _face(context, command);
    return LookRow(
      first: first,
      look: Look.of(icon, tone),
      title: title,
      below: below,
      amount: '',
      onTap: onTap,
    );
  }
}

/// Değişikliğin ekrandaki hali: ikon, renk, başlık, alt satır.
(IconData, (Color, Color), String, String) _face(
    BuildContext context, Command c) {
  final l = context.l10n;
  final m = context.planMoney;
  final d = AppScope.read(context).store.data!;
  final living = c.item?.kind == ItemKind.living
      ? d.living.where((x) => x.id == c.item!.id).firstOrNull
      : null;
  // Yalnız ödeme şekli değişiyorsa tutar olduğu gibi yazılır.
  final spent = _spentOf(d, c);
  final shown = c.amount ??
      (c.kind == CommandKind.change ? living?.amount ?? spent?.amount : null);
  final amount = shown == null ? '' : m.format(shown);
  final name = c.item?.name ?? c.name ?? '';
  String line(List<String> parts) =>
      parts.where((x) => x.isNotEmpty).join(' · ');
  final daily = c.kind == CommandKind.addLiving || _isDaily(context, c);
  return switch (c.kind) {
    CommandKind.remove =>
      (Icons.delete_outline_rounded, Look.red, l.cmdRemove(name), ''),
    CommandKind.paid => (Icons.check_rounded, Look.green, l.cmdPaid(name), amount),
    CommandKind.change => (
        Icons.edit_rounded, Look.blue, l.cmdChange(name, amount),
        c.day != null
            ? l.cmdDay('${c.day}')
            : spent != null
                ? payLabel(l, d.cards, c.pay ?? spent.card ?? Living.cash)
            : c.item!.kind == ItemKind.living
                ? line([
                    _everyText(l, _everyOf(d, c)),
                    if (c.pay ?? living?.pay case final String p)
                      payLabel(l, d.cards, p),
                  ])
                : '', //
      ),
    CommandKind.open => (Icons.edit_rounded, Look.blue, l.cmdOpen(name), ''),
    CommandKind.addBill || CommandKind.addLiving when daily => (
        Icons.shopping_basket_rounded, Look.green,
        line([l.addCost, c.name!]),
        line([
          _everyText(l, c.every ?? Every.day),
          amount,
          if (_payFor(d, c) case final String p) payLabel(l, d.cards, p),
        ]), //
      ),
    CommandKind.addBill || CommandKind.addLiving => (
        Icons.receipt_long_rounded, Look.violet, l.cmdAdd(name),
        line([amount, c.day == null ? l.repeatMonthly : l.cmdDay('${c.day}')]), //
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
        l.cmdBalance(amount), '', //
      ),
    CommandKind.limit =>
      (Icons.credit_card_rounded, Look.blue, l.cmdLimit(name, amount), ''),
    CommandKind.spend => (
        Icons.shopping_bag_rounded, Look.pink, l.cmdSpend,
        line([
          c.name ?? '',
          amount,
          payLabel(l, d.cards, _spendPay(context, d, c)),
        ]), //
      ),
    CommandKind.addGoal => (
        Icons.savings_rounded, Look.yellow, l.addGoal, line([name, amount]), //
      ),
    CommandKind.saveToGoal =>
      (Icons.savings_rounded, Look.yellow, name, '+$amount'),
    CommandKind.todayCost =>
      (Icons.today_rounded, Look.blue, l.cmdToday(name), amount),
    CommandKind.addDebt =>
      (Icons.account_balance_rounded, Look.pink, l.addDebt, name),
  };
}

/// Değişecek ya da silinecek harcama.
Spend? _spentOf(PlanData d, Command c) => c.item?.kind == ItemKind.spend
    ? d.spends.where((s) => '${s.id}' == c.item!.id).firstOrNull
    : null;

String _everyText(AppLocalizations l, Every e) => switch (e) {
      Every.day => l.repeatDaily,
      Every.week => l.repeatWeekly,
      Every.month => l.repeatMonthly,
    };

Every _everyOf(PlanData d, Command c) =>
    c.every ??
    d.living.where((x) => x.id == c.item!.id).firstOrNull?.every ??
    Every.day;

/// Yeni günlük gider neyle ödenecek? null: bilinmiyor, formda sorulur.
String? _payFor(PlanData d, Command c) {
  if (d.cards.isEmpty) return Living.cash;
  final said = c.pay ?? (c.item?.kind == ItemKind.card ? c.item!.id : null);
  return said ?? d.living.lastOrNull?.pay;
}

/// Bugünkü harcama: söylenen kart, yoksa o türü neyle ödüyorsa o.
String _spendPay(BuildContext context, PlanData d, Command c) {
  final cat = _catOf(context, c.name ?? '');
  final p = c.pay ??
      c.item?.id ??
      d.living.where((x) => x.cat == cat).firstOrNull?.pay ??
      d.living.lastOrNull?.pay;
  return d.cards.any((x) => x.id == p) ? p! : Living.cash;
}

Cat _catOf(BuildContext context, String name) {
  final l = context.l10n;
  final store = AppScope.read(context).store;
  return readSpend(
        name,
        money: context.planMoney,
        learned: store.data!.words,
        names: {for (final c in spendCats) c: catLabel(l, c)},
      ).cat ??
      Cat.other;
}

/// Yemek, yol, sigara gibi günü olmayan şey fatura değildir.
bool _isDaily(BuildContext context, Command c) =>
    c.kind == CommandKind.addBill &&
    (c.daily || c.day == null && dailyCat(context, c.name ?? '') != null);

/// Kaydı duruyor mu? Eski sohbetteki öneri silinmiş kayda ait olabilir.
bool commandAlive(PlanStore store, Command c) {
  final d = store.data!;
  final id = c.item?.id;
  if (id == null) return true;
  final here = switch (c.item!.kind) {
    ItemKind.bill => d.bills.any((x) => x.id == id),
    ItemKind.card => d.cards.any((x) => x.id == id),
    ItemKind.income => d.incomes.any((x) => x.id == id),
    ItemKind.debt => d.debts.any((x) => x.id == id),
    ItemKind.living => d.living.any((x) => x.id == id),
    ItemKind.goal => d.goals.any((x) => x.id == id),
    ItemKind.spend => _spentOf(d, c) != null,
  };
  return here && (c.kind != CommandKind.paid || _due(store, id) != null);
}

/// Dokununca form açılan değişiklik; son tutarı formda kişi yazar.
bool commandAsks(BuildContext context, Command c) {
  final d = AppScope.read(context).store.data!;
  return switch (c.kind) {
    CommandKind.open || CommandKind.paid || CommandKind.addDebt => true,
    // Günü gelmiş gelir varsa bakiyenin içinde mi, sorulur.
    CommandKind.balance =>
      AppScope.read(context).store.incomesDue.isNotEmpty,
    CommandKind.addLiving => c.amount == null || _payFor(d, c) == null,
    CommandKind.addBill => _isDaily(context, c)
        ? c.amount == null || _payFor(d, c) == null
        : c.amount == null || c.day == null,
    CommandKind.limit =>
      d.cards.any((x) => x.id == c.item!.id && x.limit == 0),
    _ => false,
  };
}

/// Kaydedilenin tek satırı. Formda değişmiş olabilecek tutar yazılmaz.
String commandLine(BuildContext context, Command c) {
  if (commandAsks(context, c)) return c.item?.name ?? c.name ?? '';
  final (_, _, title, below) = _face(context, c);
  return below.isEmpty ? title : '$title · $below';
}

/// Bugünkü rakamı değil kart ödemesini büyüten değişiklik mi?
bool commandOnCard(BuildContext context, Command c) {
  final d = AppScope.read(context).store.data!;
  return switch (c.kind) {
    CommandKind.addLiving || CommandKind.addBill =>
      (c.kind == CommandKind.addLiving || _isDaily(context, c)) &&
          d.onCard(_payFor(d, c)),
    CommandKind.spend => d.onCard(_spendPay(context, d, c)),
    CommandKind.change when c.item!.kind == ItemKind.spend =>
      d.onCard(c.pay ?? _spentOf(d, c)?.card),
    CommandKind.change => d.living
        .any((x) => x.id == c.item!.id && d.onCard(c.pay ?? x.pay)),
    _ => false,
  };
}

/// Seçilen öneriyi yapar. [context]: sayfa kapandıktan sonra da yaşayan ekran.
/// [quiet]: sonucu çağıran söyler, altta ayrıca not çıkmaz.
Future<void> runCommand(BuildContext context, Command c,
    {bool quiet = false}) async {
  final store = AppScope.read(context).store;
  final before = store.data!;
  final id = c.item?.id;
  Bill? bill() => before.bills.where((b) => b.id == id).firstOrNull;
  if (!commandAlive(store, c)) return;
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
        case ItemKind.spend:
          await store.removeSpend(_spentOf(before, c)!);
      }
    case CommandKind.paid:
      return payBill(context, _due(store, id!)!, amount: c.amount);
    case CommandKind.change when c.item!.kind == ItemKind.spend:
      final s = _spentOf(before, c)!;
      await recordSpend(
        context,
        Living(
          id: '',
          name: s.note ?? '',
          cat: s.cat,
          amount: c.amount ?? s.amount,
          every: Every.day,
          pay: c.pay ?? s.card ?? Living.cash,
        ),
        old: s,
        quiet: true,
        inside: s.living,
      );
    case CommandKind.change:
      await _change(store, c);
    case CommandKind.open:
      switch (c.item!.kind) {
        case ItemKind.bill:
          return addBill(context, bill: bill(), quiet: quiet);
        case ItemKind.card:
          return editCard(context,
              card: before.cards.firstWhere((x) => x.id == id));
        case ItemKind.income:
          return addIncome(context,
              income: before.incomes.firstWhere((x) => x.id == id),
              quiet: quiet);
        case ItemKind.debt:
          return editDebt(context,
              debt: before.debts.firstWhere((x) => x.id == id));
        case ItemKind.living:
          return editLiving(
              context, before.living.firstWhere((x) => x.id == id));
        case ItemKind.goal:
          return editGoal(context,
              goal: before.goals.firstWhere((x) => x.id == id));
        case ItemKind.spend:
          return;
      }
    case CommandKind.addBill || CommandKind.addLiving
        when c.kind == CommandKind.addLiving || _isDaily(context, c):
      final pay = _payFor(before, c);
      // Eksik varsa ya da + satırından geldiyse formda tamamlanır.
      if (!quiet || c.amount == null || pay == null) {
        return addLiving(context,
            name: c.name, amount: c.amount, every: c.every, quiet: quiet);
      }
      await store.saveLiving(Living(
        id: newId(),
        name: _capital(c.name!, context.lang),
        cat: dailyCat(context, c.name!) ?? Cat.other,
        amount: c.amount!,
        every: c.every ?? Every.day,
        pay: pay,
      ));
    case CommandKind.addBill || CommandKind.addLiving:
      final day = c.day == null ? null : nextDayOf(c.day!, store.today);
      if (c.amount == null || day == null) {
        return addBill(context,
            name: c.name, amount: c.amount, date: day, quiet: quiet);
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
      return incomeArrived(context, c.amount!, context.l10n.incomeRow,
          quiet: quiet);
    case CommandKind.balance when store.incomesDue.isNotEmpty:
      return checkBalance(context, typed: c.amount);
    case CommandKind.balance:
      await store.setBalance(c.amount!);
    case CommandKind.limit:
      final card = before.cards.firstWhere((x) => x.id == id);
      if (card.limit == 0) return editCard(context, card: card);
      await store.setFree(id!, c.amount!);
    case CommandKind.spend:
      final cat = _catOf(context, c.name ?? '');
      final pay = _spendPay(context, before, c);
      if (limitShort(store.cardsLeft[pay], c.amount)) {
        // Limit bankadakiyle aynı değilse önce o düzeltilir.
        await fixLimit(context, before.cards.firstWhere((x) => x.id == pay));
        if (limitShort(store.cardsLeft[pay], c.amount)) return;
      }
      await _spendOn(store, before, c.amount!, cat, pay, c.name);
    case CommandKind.addGoal:
      await store.saveGoal(Goal(
          id: newId(),
          name: _capital(c.name!, context.lang),
          target: c.amount!));
    case CommandKind.saveToGoal:
      final g = before.goals.firstWhere((x) => x.id == id);
      await store.saveGoal(g.copyWith(saved: g.saved + c.amount!));
    case CommandKind.todayCost:
      await store.setToday(id!, c.amount!);
    case CommandKind.addDebt:
      return editDebt(context, name: c.name);
  }
  if (!quiet && context.mounted) _done(context, before);
}

/// Sohbetten yazılan harcama hep tek seferliktir: serbest paradan düşer.
Future<void> _spendOn(PlanStore store, PlanData d, int amount, Cat cat,
        String pay, String? note) =>
    store.spend(
      amount,
      essentials: false,
      cat: cat,
      card: d.onCard(pay) ? pay : null,
      note: note,
    );

/// Ayın yeni günü; bu ayki zaten ödendiyse gelecek aydan başlar.
Day _dayAfter(PlanStore store, Bill b, int day) {
  final next = nextDayOf(day, store.today);
  final paid = store.lastPaid(b.id);
  return b.due.repeat == Repeat.monthly &&
          paid != null &&
          paid.daysUntil(next) < 27 &&
          (paid.month == next.month && paid.year == next.year ||
              paid.daysUntil(next) < 16)
      ? Day.clamped(next.year, next.month + 1, day)
      : next;
}

/// Var olan kaydın yeni tutarı.
Future<void> _change(PlanStore store, Command c) async {
  final d = store.data!;
  final id = c.item!.id;
  if (c.item!.kind == ItemKind.living) {
    final x = d.living.firstWhere((x) => x.id == id);
    return store.saveLiving(x.copyWith(
      amount: c.amount,
      every: c.every,
      pay: c.pay == null ? null : () => c.pay,
    ));
  }
  final amount = c.amount!;
  switch (c.item!.kind) {
    case ItemKind.bill:
      final b = d.bills.firstWhere((x) => x.id == id);
      await store.saveBill(c.day == null
          ? b.copyWith(amount: amount)
          : Bill(
              id: b.id,
              name: b.name,
              amount: amount,
              due: Recurrence(b.due.repeat, _dayAfter(store, b, c.day!)),
              last: b.last,
              pay: b.pay,
            ));
    case ItemKind.income:
      await store.saveIncome(
          d.incomes.firstWhere((x) => x.id == id).copyWith(amount: amount));
    case ItemKind.debt:
      final x = d.debts.firstWhere((x) => x.id == id);
      await store.saveDebt(Debt(
        id: x.id,
        name: x.name,
        owed: x.owed,
        asOf: x.asOf,
        payment: amount,
        due: x.due,
        rateBps: x.rateBps,
      ));
    case ItemKind.goal:
      await store.saveGoal(d.goals
          .firstWhere((x) => x.id == id)
          .copyWith(target: amount));
    case ItemKind.card || ItemKind.living || ItemKind.spend:
      break; // kart formda değişir, ötekiler ayrı yapılır
  }
}

/// "yemek" → "Yemek".
String _capital(String s, String lang) {
  final t = s.trim();
  if (t.isEmpty) return t;
  final first = t[0] == 'i' && lang.startsWith('tr') ? 'İ' : t[0].toUpperCase();
  return first + t.substring(1);
}
