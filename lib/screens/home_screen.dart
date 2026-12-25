import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/advisor.dart';
import '../engine/cards.dart';
import '../engine/ledger.dart';
import '../engine/day.dart';
import '../engine/planner.dart';
import '../services/plan_store.dart';
import '../theme.dart';
import '../widgets/card_forms.dart';
import '../widgets/common.dart';
import '../widgets/forms.dart';
import '../widgets/labels.dart';
import '../widgets/tip_card.dart';
import 'buy_screen.dart';
import 'flow_screen.dart';
import 'settings_screen.dart';
import 'shell_screen.dart';

/// Açık olan dönemin kısa anlatımı ("Kira: 280 $ eksik, 1 Şubat").
String gapTitle(BuildContext context, Plan plan, Period p) {
  final l = context.l10n;
  final m = context.planMoney;
  final d = context.dates;
  final unpaid = p.unpaidBills;
  final amount = m.format(p.openGap);
  if (unpaid.length == 1) {
    return l.alertBill(
      unpaid.first.bill.name,
      amount,
      d.short(unpaid.first.date),
    );
  }
  return l.alertShort(amount, d.short(p.end));
}

/// Bugün: harcayabileceğin rakam, tek sıradaki adım ve rakamın hesabı.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final store = AppScope.of(context).store;
    final plan = store.plan!;
    final facts = store.facts!;
    final m = context.planMoney;
    final dates = context.dates;
    final now = plan.current;
    final short = now.openGap > 0;
    final payday = dates.near(plan.nextPayday, plan.today);
    final left = todayLeft(plan, facts.spends);
    final some = plan.safeToSpend >= m.unit;
    final tip = tipsFor(facts).where((t) => t.kind != TipKind.habit).firstOrNull;
    // Acil bir şey yoksa yoldaki ilk iş: güvenlik payını başlatmak.
    final cushion = pathFor(facts).firstWhere((s) => s.kind == StepKind.cushion);
    final start = !cushion.done &&
        cushion.suggest > 0 &&
        !facts.goals.any((g) => g.isCushion && g.perPay > 0);
    // Kartla ödenen günlük giderler hangi gün çıkıyor?
    final onCard = store.data!.living.any((x) => facts.onCard(x.pay));
    final cardDay = !onCard
        ? null
        : plan.periods
            .expand((p) => p.bills)
            .where((b) =>
                CreditCard.isCardBill(b.bill) && b.date >= plan.today)
            .map((b) => b.date)
            .fold<Day?>(null, (a, b) => a == null || b < a ? b : a);
    final ahead = store.billsAhead;
    void push(Widget s) =>
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => s));

    return PageFrame(
      top: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: IconButton(
          tooltip: l.settingsTitle,
          iconSize: 26,
          onPressed: () => push(const SettingsScreen()),
          icon: const Icon(Icons.settings_outlined),
        ),
      ),
      children: [
        MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.todayLabel,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
              SizedBox(
                height: 100,
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    m.formatFloor(left),
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      fontSize: 92,
                      height: 1.05,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -3,
                      color: some ? AppColors.green : AppColors.warnText,
                    ),
                  ),
                ),
              ),
              Text(
                !some
                    ? l.nothingSafe
                    : left < m.unit && plan.daysLeft > 1
                        ? l.fromTomorrow(m.formatFloor(
                            plan.safeToSpend ~/ (plan.daysLeft - 1)))
                        : l.totalUntil(
                            m.formatFloor(plan.safeToSpend), payday),
                style: const TextStyle(
                  fontSize: 18,
                  height: 1.35,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              _Action(
                icon: Icons.remove_rounded,
                label: l.spentSomething,
                strong: true,
                onTap: () =>
                    showFormSheet<void>(context, const _SpendSheet()),
              ),
              _Action(
                icon: Icons.help_outline_rounded,
                label: l.canIBuy,
                onTap: () => push(const BuyScreen()),
              ),
              _Action(
                icon: Icons.account_balance_wallet_outlined,
                label: l.checkBalance,
                onTap: () => checkBalance(context),
              ),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Heading(l.nextStep, size: 19),
            if (tip != null)
              TipCard(tip)
            else if (start)
              NoteCard(
                title: l.stepCushion,
                body: l.stepCushionBody,
                action: l.startSaving(m.format(cushion.suggest)),
                onAction: () => addToCushion(context, perPay: cushion.suggest),
              )
            else
              NoteCard(title: l.allGoodTitle, body: l.allGoodBody),
          ],
        ),
        if (ahead.isNotEmpty)
          _Fold(
            title: '${l.yourBills} · ${ahead.length}',
            open: ahead.first.date <= plan.today.addDays(3),
            children: [
              Panel(
                children: [
                  for (final (i, b) in ahead.indexed)
                    AmountRow(
                      first: i == 0,
                      label: '${b.bill.name} · ${dates.short(b.date)}'
                          '${facts.cardPaid(b.bill) ? ' · ${l.payCard}' : ''}',
                      amount: m.format(b.bill.amount),
                      actionIcon: Icons.check_circle_outline_rounded,
                      onTap: () => payBill(context, b),
                    ),
                ],
              ),
              Text(
                l.tapWhenPaid,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.4,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        WeekGlance(onOpen: () => ShellScreen.go(context, 1)),
        _Fold(
          title: l.howWorked,
          open: short || plan.upcomingBills.isNotEmpty,
          children: [
            Panel(
              children: [
                AmountRow(
                  first: true,
                  label: l.inAccount,
                  amount: m.format(plan.accountNow),
                  onTap: () => checkBalance(context),
                ),
                for (final b in plan.upcomingBills)
                  AmountRow(
                    label: context.pair(
                      b.bill.name,
                      dates.near(b.date, plan.today),
                    ),
                    amount: m.formatMinus(b.bill.amount),
                    actionIcon: Icons.check_rounded,
                    onTap: () => payBill(context, b),
                  ),
                if (now.essentials > 0)
                  AmountRow(
                    label: l.essentialsRow,
                    amount: m.formatMinus(now.essentials),
                  ),
                if (plan.input.reserved > 0)
                  AmountRow(
                    label: l.reservedRow,
                    amount: m.formatMinus(plan.input.reserved),
                  ),
                for (final x in now.extras)
                  AmountRow(
                    label: context.pair(
                      x.bill.name,
                      dates.near(x.date, plan.today),
                    ),
                    amount: m.formatPlus(x.bill.amount),
                    actionIcon: Icons.check_rounded,
                    onTap: () => receiveIncome(context, x),
                  ),
                if (!short && now.left > now.free)
                  AmountRow(
                    label: l.laterRow,
                    amount: m.formatMinus(now.left - now.free),
                  ),
                if (now.held > 0)
                  AmountRow(label: l.heldRow, amount: m.formatMinus(now.held)),
                AmountRow(
                  total: true,
                  label: short ? l.shortRow : l.safeRow,
                  amount: short
                      ? m.formatMinus(now.openGap)
                      : m.format(plan.safeToSpend),
                  amountColor: short ? AppColors.warnText : AppColors.green,
                ),
              ],
            ),
            if (cardDay != null)
              Text(
                l.cardNote(dates.short(cardDay)),
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.4,
                  color: AppColors.muted,
                ),
              ),
          ],
        ),
        if (store.remindersOn == null) const _RemindersCard(),
      ],
    );
  }
}

/// Dokununca açılan bölüm.
class _Fold extends StatefulWidget {
  const _Fold({
    required this.title,
    required this.open,
    required this.children,
  });

  final String title;
  final bool open;
  final List<Widget> children;

  @override
  State<_Fold> createState() => _FoldState();
}

class _FoldState extends State<_Fold> {
  bool? _picked;

  @override
  Widget build(BuildContext context) {
    final open = _picked ?? widget.open;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Semantics(
          button: true,
          expanded: open,
          child: InkWell(
            onTap: () => setState(() => _picked = !open),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                children: [
                  Expanded(child: Heading(widget.title, size: 19)),
                  Icon(
                    open
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: AppColors.muted,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (open) ...widget.children,
      ],
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onTap,
    this.strong = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final color = strong ? Colors.white : AppColors.green;
    return Expanded(
      child: Semantics(
        button: true,
        child: Material(
          color: strong ? AppColors.green : Colors.white,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
              child: Column(
                spacing: 6,
                children: [
                  Icon(icon, color: color, size: 26),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RemindersCard extends StatelessWidget {
  const _RemindersCard();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scope = AppScope.read(context);
    return Panel(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 2),
          child: Text(
            l.remindersTitle,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Wrap(
            children: [
              TextButton(
                onPressed: () async {
                  final ok = await scope.reminders.askPermission();
                  await scope.store.setReminders(ok);
                },
                child: Text(l.remindersTurnOn),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: AppColors.muted),
                onPressed: () => scope.store.setReminders(false),
                child: Text(l.notNow),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SpendSheet extends StatefulWidget {
  const _SpendSheet();

  @override
  State<_SpendSheet> createState() => _SpendSheetState();
}

class _SpendSheetState extends State<_SpendSheet> {
  final _amount = TextEditingController();
  Cat _cat = Cat.other;

  /// null: bu türün planda yazan ödeme biçimi.
  String? _picked;
  bool _tried = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  int? get _value {
    final v = context.planMoney.parse(_amount.text);
    return v != null && v > 0 ? v : null;
  }

  /// Bu tür zaten günlük giderlerdeyse para oradan düşer.
  bool _planned(PlanData d) => d.living.any((x) =>
      x.cat == _cat && (d.onCard(x.pay) ? x.pay : Living.cash) == _pay(d));

  String _pay(PlanData d) {
    final p = _picked ??
        d.living.where((x) => x.cat == _cat).firstOrNull?.pay ??
        Living.cash;
    return d.onCard(p) ? p : Living.cash;
  }

  void _save() {
    setState(() => _tried = true);
    final value = _value;
    if (value == null) return;
    final l = context.l10n;
    final m = context.planMoney;
    final store = AppScope.read(context).store;
    final before = store.data!;
    final pay = _pay(before);
    final card = before.cards.where((c) => c.id == pay).firstOrNull;
    final day = card?.dueFor(store.today);
    store.spend(value,
        essentials: _planned(before), cat: _cat, card: card?.id);
    // Alt sayfa kapandıktan sonra mesaj ana ekranda görünür.
    showNote(
      context,
      day == null
          ? l.takenOff(m.format(value))
          : l.onCard(m.format(value), context.dates.short(day)),
      action: l.undo,
      onAction: () => store.restore(before),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final data = AppScope.of(context).store.data!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Heading(l.spendTitle, size: 24),
        MoneyField(
          label: l.billAmount,
          controller: _amount,
          money: context.planMoney,
          autofocus: true,
          error: _tried && _value == null ? l.errAmount : null,
          onChanged: (_) => setState(() {}),
        ),
        Choices<Cat>(
          options: spendCats,
          selected: _cat,
          label: (c) => catLabel(l, c),
          icon: catIcon,
          onPick: (c) => setState(() => _cat = c),
        ),
        if (data.cards.isNotEmpty)
          PayChoice(
            cards: data.cards,
            left: AppScope.of(context).store.cardsLeft,
            selected: _pay(data),
            onPick: (p) => setState(() => _picked = p),
          ),
        LimitNote(
          left: AppScope.of(context).store.cardsLeft[_pay(data)],
          amount: _value,
        ),
        if (_planned(data))
          Text(
            l.fromLiving,
            style: const TextStyle(
              fontSize: 15,
              height: 1.4,
              color: AppColors.muted,
            ),
          ),
        FilledButton(onPressed: _save, child: Text(l.save)),
      ],
    );
  }
}
