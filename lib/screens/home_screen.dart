import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/planner.dart';
import '../l10n/app_localizations.dart';
import '../theme.dart';
import '../widgets/balance_form.dart';
import '../widgets/common.dart';
import 'fix_screen.dart';
import 'plan_screen.dart';
import 'settings_screen.dart';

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

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final store = AppScope.of(context).store;
    final plan = store.plan!;
    final m = context.planMoney;
    final dates = context.dates;
    final now = plan.current;
    final short = now.openGap > 0;
    final payday = dates.near(plan.nextPayday, plan.today);
    final gaps = plan.openGaps;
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
      bottom: [
        FilledButton(
          onPressed: () => showFormSheet<void>(context, const _SpendSheet()),
          child: Text(l.spentSomething, textAlign: TextAlign.center),
        ),
        TextButton(
          onPressed: () => push(const PlanScreen()),
          child: Text(l.seePaychecks, textAlign: TextAlign.center),
        ),
      ],
      children: [
        MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.safeUntil(payday),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
              SizedBox(
                height: 116,
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    m.formatFloor(plan.safeToSpend),
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      fontSize: 108,
                      height: 1.05,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -4,
                      color: plan.safeToSpend >= m.unit
                          ? AppColors.green
                          : AppColors.warnText,
                    ),
                  ),
                ),
              ),
              Text(
                plan.safeToSpend >= m.unit
                    ? l.perDayLine(plan.daysLeft, m.formatFloor(plan.perDay))
                    : l.nothingSafe,
                style: const TextStyle(
                  fontSize: 18,
                  height: 1.35,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        Panel(
          children: [
            AmountRow(
              first: true,
              label: l.inAccount,
              amount: m.format(plan.accountNow),
              onTap: () => _editBalance(context, l, plan),
            ),
            for (final b in plan.upcomingBills)
              AmountRow(
                label: context.pair(
                  b.bill.name,
                  dates.near(b.date, plan.today),
                ),
                amount: m.formatMinus(b.bill.amount),
                actionIcon: Icons.check_rounded,
                onTap: () => _askPaid(context, b),
              ),
            if (now.essentials > 0)
              AmountRow(
                label: l.essentialsRow,
                amount: m.formatMinus(now.essentials),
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
        if (gaps.isNotEmpty)
          _AlertCard(
            title: gapTitle(context, plan, gaps.first),
            body: l.seeFix,
            onTap: () => push(FixScreen(target: gaps.first.key)),
          ),
        if (store.remindersOn == null) const _RemindersCard(),
      ],
    );
  }

  void _editBalance(BuildContext context, AppLocalizations l, Plan plan) {
    final store = AppScope.read(context).store;
    showFormSheet<void>(
      context,
      Builder(
        builder: (sheet) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            Heading(l.updateBalance, size: 24),
            BalanceForm(
              initial: plan.accountNow,
              bills: plan.upcomingBills,
              money: sheet.planMoney,
              hint: l.balanceHint,
              button: l.save,
              autofocus: true,
              askPaidEarly: plan.daysLeft <= 7,
              onSave: (v, paid, early) {
                if (early) {
                  store.confirmPayday(v, alreadyPaid: paid);
                } else {
                  store.setBalance(v, alreadyPaid: paid);
                }
                Navigator.of(sheet).pop();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _askPaid(BuildContext context, DueBill due) async {
    final l = context.l10n;
    final store = AppScope.read(context).store;
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(
          context.pair(due.bill.name, context.dates.short(due.date)),
        ),
        content: Text(l.markPaidBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(l.notYet),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(l.markPaid),
          ),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    final before = store.data!;
    await store.markPaid(due);
    if (!context.mounted) return;
    showNote(
      context,
      l.takenOff(context.money(before.currency).format(due.bill.amount)),
      action: l.undo,
      onAction: () => store.restore(before),
    );
  }
}

class _AlertCard extends StatelessWidget {
  const _AlertCard({
    required this.title,
    required this.body,
    required this.onTap,
  });

  final String title;
  final String body;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: Material(
          color: AppColors.warnCard,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: AppColors.warnInk,
                          ),
                        ),
                        Text(
                          body,
                          style: const TextStyle(
                            fontSize: 15,
                            color: AppColors.warnInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Icon(
                    Icons.arrow_forward_rounded,
                    color: AppColors.warnInk,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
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
  bool _essentials = false;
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

  void _save() {
    setState(() => _tried = true);
    final value = _value;
    if (value == null) return;
    final l = context.l10n;
    final m = context.planMoney;
    final store = AppScope.read(context).store;
    final before = store.data!;
    store.spend(value, essentials: _essentials);
    // Alt sayfa kapandıktan sonra mesaj ana ekranda görünür.
    showNote(
      context,
      l.takenOff(m.format(value)),
      action: l.undo,
      onAction: () => store.restore(before),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final hasBudget =
        AppScope.of(context).store.data!.essentialsPerWeek > 0;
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
        if (hasBudget)
          Wrap(
            spacing: 8,
            children: [
              for (final (value, label) in [
                (false, l.spendOther),
                (true, l.spendEssentials),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _essentials == value,
                  onSelected: (_) => setState(() => _essentials = value),
                ),
            ],
          ),
        FilledButton(onPressed: _save, child: Text(l.save)),
      ],
    );
  }
}
