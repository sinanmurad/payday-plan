import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_scope.dart';
import '../engine/advisor.dart';
import '../engine/cards.dart';
import '../engine/ledger.dart';
import '../engine/day.dart';
import '../engine/planner.dart';
import '../services/plan_store.dart';
import '../engine/quick.dart';
import '../engine/flow.dart';
import '../widgets/horizon.dart';
import 'calendar_screen.dart';
import 'path_screen.dart';
import 'plan_screen.dart';
import '../theme.dart';
import '../widgets/card_forms.dart';
import '../widgets/common.dart';
import '../widgets/forms.dart';
import '../widgets/labels.dart';
import '../widgets/tip_card.dart';
import 'buy_screen.dart';
import 'flow_screen.dart';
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

    final sky = short ? AppColors.storm : AppColors.sky;
    final next = plan.upcomingBills.firstOrNull;
    final big = short
        ? m.format((now.openGap + m.unit - 1) ~/ m.unit * m.unit)
        : m.formatFloor(left);

    final below = <Widget>[
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Heading(l.nextStep, size: 22),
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
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Go(l.canIBuy, () => push(const BuyScreen()), first: true),
          _Go(l.checkBalance, () => checkBalance(context)),
          _Go(l.tabHistory, () => push(const FlowScreen())),
          _Go(l.tabPlan, () => push(const PlanScreen())),
          _Go(l.tabPath, () => push(const PathScreen())),
        ],
      ),
      if (ahead.isNotEmpty)
        _Fold(
          title: '${l.yourBills} · ${ahead.length}',
          open: false,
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
      _Fold(
        title: l.howWorked,
        open: false,
        children: [            Panel(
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
    ];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: sky,
        body: Column(
          children: [
            Expanded(
              child: LayoutBuilder(builder: (context, box) {
                final inset = MediaQuery.paddingOf(context).top;
                final width = box.maxWidth;
                final number = (width * .4).clamp(100.0, 190.0);
                // Sıradaki adımın başlığı ekranın altından görünsün.
                final land = (box.maxHeight - inset - number - 262)
                    .clamp(250.0, 420.0);
                return SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(height: inset + 8),
                      Padding(
                        padding: const EdgeInsetsDirectional.only(
                            start: 24, end: 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                short ? l.shortRow : l.todayLabel,
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: l.settingsTitle,
                              iconSize: 26,
                              onPressed: () => push(const SettingsScreen()),
                              icon: const Icon(Icons.settings_outlined),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 22),
                        child: SizedBox(
                          height: number,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              big,
                              textScaler: TextScaler.noScaling,
                              style: display(number * 1.12,
                                  color: AppColors.ink),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 4, 24, 18),
                        child: Text(
                          (short
                                  ? gapTitle(context, plan, now)
                                  : !some
                                      ? l.nothingSafe
                                      : left < m.unit && plan.daysLeft > 1
                                          ? l.fromTomorrow(m.formatFloor(
                                              plan.safeToSpend ~/
                                                  (plan.daysLeft - 1)))
                                          : l.totalUntil(
                                              m.formatFloor(plan.safeToSpend),
                                              payday))
                              .tidy,
                          style: const TextStyle(
                            fontSize: 19,
                            height: 1.35,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      Horizon(plan: plan, height: land),
                      if (next != null)
                        Material(
                          color: AppColors.deep,
                          child: InkWell(
                            onTap: () => payBill(context, next),
                            child: Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(24, 10, 24, 16),
                              child: DefaultTextStyle.merge(
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                                child: Row(
                                  spacing: 12,
                                  children: [
                                    Expanded(
                                      child: Text(context.pair(next.bill.name,
                                          dates.near(next.date, plan.today))),
                                    ),
                                    Text(m.formatMinus(next.bill.amount)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ColoredBox(
                        color: AppColors.ground,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 22, 24, 28),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 24,
                            children: below,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
            ColoredBox(
              color: AppColors.deep,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: Row(
                    spacing: 10,
                    children: [
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(64),
                            backgroundColor: AppColors.sun,
                            foregroundColor: AppColors.ink,
                          ),
                          onPressed: () => showFormSheet<void>(
                              context, const _SpendSheet()),
                          child: Text(l.spentSomething,
                              textAlign: TextAlign.center),
                        ),
                      ),
                      _Round(
                        icon: Icons.calendar_month_rounded,
                        label: l.calendarTitle,
                        onTap: () => push(const CalendarScreen()),
                      ),
                      _Round(
                        icon: Icons.layers_rounded,
                        label: l.historyTitle,
                        onTap: () =>
                            push(const FlowScreen(unit: FlowUnit.month)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Round extends StatelessWidget {
  const _Round({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: label,
        style: IconButton.styleFrom(
          fixedSize: const Size.square(64),
          backgroundColor: AppColors.teal,
          foregroundColor: Colors.white,
        ),
        iconSize: 28,
        onPressed: onTap,
        icon: Icon(icon),
      );
}

/// Başka ekrana giden satır.
class _Go extends StatelessWidget {
  const _Go(this.label, this.onTap, {this.first = false});
  final String label;
  final VoidCallback onTap;
  final bool first;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 58),
            decoration: BoxDecoration(
              border: first
                  ? null
                  : const Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                        fontSize: 19, fontWeight: FontWeight.w700),
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      );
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

  /// null: yazıdan anlaşılan.
  Cat? _pickedCat;

  /// null: bu türün planda yazan ödeme biçimi.
  String? _picked;
  bool _tried = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Quick get _read {
    final l = context.l10n;
    final data = AppScope.read(context).store.data!;
    return readSpend(
      _amount.text,
      money: context.planMoney,
      cards: data.cards,
      learned: data.words,
      names: {for (final c in spendCats) c: catLabel(l, c)},
    );
  }

  int? get _value => _read.amount;
  Cat get _cat => _pickedCat ?? _read.cat ?? Cat.other;

  /// Bu tür zaten günlük giderlerdeyse para oradan düşer.
  bool _planned(PlanData d) => d.living.any((x) =>
      x.cat == _cat && (d.onCard(x.pay) ? x.pay : Living.cash) == _pay(d));

  String _pay(PlanData d) {
    final p = _picked ??
        _read.card ??
        d.living.where((x) => x.cat == _cat).firstOrNull?.pay ??
        Living.cash;
    return d.onCard(p) ? p : Living.cash;
  }

  void _save() {
    setState(() => _tried = true);
    final read = _read;
    final value = read.amount;
    if (value == null) return;
    final l = context.l10n;
    final m = context.planMoney;
    final store = AppScope.read(context).store;
    final before = store.data!;
    final pay = _pay(before);
    final card = before.cards.where((c) => c.id == pay).firstOrNull;
    final day = card?.dueFor(store.today);
    store.spend(value,
        essentials: _planned(before),
        cat: _cat,
        card: card?.id,
        note: read.note,
        word: read.word);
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
        Semantics(
          label: l.spendTitle,
          child: TextField(
            controller: _amount,
            autofocus: true,
            maxLength: 60,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _save(),
            textInputAction: TextInputAction.done,
            style: Heading.narrow(context)
                ? display(40, color: AppColors.ink)
                : const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
            decoration: InputDecoration(
              counterText: '',
              hintText: l.spendHint,
              errorText: _tried && _value == null ? l.errAmount : null,
            ),
          ),
        ),
        Text(
          _value == null ? l.spendTalk : context.planMoney.format(_value!),
          style: _value == null
              ? const TextStyle(
                  fontSize: 15, height: 1.4, color: AppColors.muted)
              : display(34, color: AppColors.green),
        ),
        Choices<Cat>(
          options: spendCats,
          selected: _cat,
          label: (c) => catLabel(l, c),
          icon: catIcon,
          onPick: (c) => setState(() => _pickedCat = c),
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
