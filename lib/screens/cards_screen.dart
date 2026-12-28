import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_scope.dart';
import '../engine/advisor.dart';
import '../engine/cards.dart';
import '../engine/economist.dart';
import '../engine/ledger.dart';
import '../engine/planner.dart';
import '../theme.dart';
import '../widgets/card_forms.dart';
import '../widgets/common.dart';
import '../widgets/forms.dart';
import '../widgets/labels.dart';

/// Kartların yüz renkleri; her ekranda aynı.
const cardFaces = [
  [Color(0xFF1D5F8C), Color(0xFF0F3357)],
  [Color(0xFFB84C61), Color(0xFF6D2648)],
  [Color(0xFF1F7A72), Color(0xFF0B3B42)],
  [Color(0xFF5B4A86), Color(0xFF2C2350)],
];

/// Kartlar: maaştan ne çıkıyor, hangi kartta ne kadar limit kaldı.
class CardsScreen extends StatelessWidget {
  const CardsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final store = AppScope.of(context).store;
    final data = store.data;
    if (data == null) return const SizedBox.shrink();
    final facts = store.facts!;
    final month = monthOf(facts);
    final inset = MediaQuery.paddingOf(context).top;
    final back = backIfPushed(context);
    final dues = store.plan!.periods
        .expand((p) => p.bills)
        .where((b) => b.date >= store.today)
        .toList();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.ground,
        body: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Koyu alan içeriği kadar uzar; altındaki başlığa hiç değmez.
              Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    bottom: 40,
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF173F5A), Color(0xFF1F7480)],
                        ),
                      ),
                      foregroundDecoration: const BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(.8, -1),
                          radius: .9,
                          colors: [Color(0xA6FFB489), Color(0x00FFB489)],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(16, inset + 8, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (back != null) const BackRow(color: Colors.white),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                          child: Heading(l.tabCards,
                              size: 29, color: Colors.white),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 4, 4, 16),
                          child: Text(
                            l.cardsHow,
                            style: const TextStyle(
                                fontSize: 16,
                                height: 1.35,
                                color: Colors.white),
                          ),
                        ),
                        Panel(
                          children: [
                            _line(Icons.payments_rounded, Look.yellow,
                                l.incomeRow, m.formatPlus(month.income),
                                first: true, color: AppColors.green),
                            if (month.cards > 0)
                              _line(Icons.credit_card_rounded, Look.blue,
                                  l.cardsTitle, m.formatMinus(month.cards)),
                            if (month.bills > 0)
                              _line(Icons.receipt_long_rounded, Look.violet,
                                  l.yourBills, m.formatMinus(month.bills)),
                            if (month.debts > 0)
                              _line(Icons.account_balance_rounded, Look.pink,
                                  l.debtsTitle, m.formatMinus(month.debts)),
                            if (month.living > 0)
                              _line(Icons.shopping_basket_rounded, Look.green,
                                  l.essentialsRow, m.formatMinus(month.living)),
                            AmountRow(
                              total: true,
                              label: month.left < 0 ? l.shortRow : l.leftOver,
                              amount: month.left < 0
                                  ? m.formatMinus(-month.left)
                                  : m.format(month.left),
                              amountColor: month.left < 0
                                  ? AppColors.warnText
                                  : AppColors.green,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                    16, 24, 16, 24 + MediaQuery.paddingOf(context).bottom),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 24,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: [
                        _SectionHead(
                          title: l.cardsTitle,
                          add: l.addCard,
                          onAdd: () => editCard(context),
                        ),
                        for (final (i, c) in data.cards.indexed)
                          _CardBox(
                            card: c,
                            colors: cardFaces[i % cardFaces.length],
                            left: store.leftOn(c),
                            due: dues
                                .where((b) => b.bill.id == c.billId)
                                .firstOrNull,
                          ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [
                        _SectionHead(
                          title: l.debtsTitle,
                          add: l.addDebt,
                          onAdd: () => editDebt(context),
                        ),
                        if (facts.debts.isEmpty)
                          Text(l.debtsEmpty, style: _muted)
                        else
                          Panel(
                            children: [
                              for (final (i, d) in facts.debts.indexed)
                                AmountRow(
                                  first: i == 0,
                                  label: _debtLabel(context, d),
                                  amount: m.format(d.owed),
                                  onTap: () => editDebt(context, debt: d),
                                ),
                            ],
                          ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [
                        _SectionHead(
                          title: l.goalsTitle,
                          add: l.addGoal,
                          onAdd: () => editGoal(context),
                        ),
                        if (data.goals.isEmpty)
                          Text(l.goalsEmpty, style: _muted)
                        else
                          Panel(
                            children: [for (final g in data.goals) _GoalRow(g)],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _line(IconData icon, (Color, Color) tone, String label, String amount,
          {bool first = false, Color? color}) =>
      Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
          border: first
              ? null
              : const Border(top: BorderSide(color: AppColors.line)),
        ),
        child: MergeSemantics(
          child: Row(
            spacing: 12,
            children: [
              Tile(Look.of(icon, tone), size: 36),
              Expanded(
                child: Text(label,
                    style: const TextStyle(
                        fontSize: 16.5, fontWeight: FontWeight.w600)),
              ),
              Text(amount,
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: color)),
            ],
          ),
        ),
      );

  static const _muted =
      TextStyle(fontSize: 16, height: 1.45, color: AppColors.muted);

  String _debtLabel(BuildContext context, Debt d) {
    final end = d.payoff().end;
    final rate = d.rateBps == 0 ? '' : ' · ${percent(context, d.rateBps)}';
    return '${d.name}$rate'
        '${end == null ? '' : ' · ${context.dates.month(end)}'}';
  }
}

/// Bir kart: kalan limit, sıradaki ödeme, limiti düzeltme.
class _CardBox extends StatelessWidget {
  const _CardBox({
    required this.card,
    required this.colors,
    required this.left,
    required this.due,
  });

  final CreditCard card;
  final List<Color> colors;
  final int? left;
  final DueBill? due;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final v = left;
    final bad = v != null && v < 0;
    return Panel(
      children: [
        InkWell(
          onTap: () => editCard(context, card: card),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              spacing: 14,
              children: [
                Container(
                  width: 62,
                  height: 42,
                  alignment: Alignment.bottomRight,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: colors,
                    ),
                  ),
                  child: const Icon(Icons.contactless_rounded,
                      size: 16, color: Colors.white),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(card.name,
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w800)),
                      if (due != null)
                        Text(
                          '${context.dates.short(due!.date)} · '
                          '${m.formatMinus(due!.bill.amount)}',
                          style: const TextStyle(
                              fontSize: 14.5,
                              height: 1.35,
                              color: AppColors.muted),
                        ),
                    ],
                  ),
                ),
                const Icon(Icons.edit_outlined,
                    size: 18, color: AppColors.muted),
              ],
            ),
          ),
        ),
        if (v != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [
                Meter(v / card.limit,
                    color: bad ? AppColors.warnBar : const Color(0xFF2B8A92)),
                Text(
                  bad
                      ? l.limitOffBody
                      : l.limitOf(m.format(v), m.format(card.limit)),
                  style: TextStyle(
                      fontSize: 15,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                      color: bad ? AppColors.warnText : null),
                ),
              ],
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: TextButton(
              onPressed: () => fixLimit(context, card),
              child: Text(v == null ? l.cardLimit : l.limitFix),
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionHead extends StatelessWidget {
  const _SectionHead({
    required this.title,
    required this.add,
    required this.onAdd,
  });

  final String title;
  final String add;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(child: Heading(title, size: 20)),
          TextButton(onPressed: onAdd, child: Text(add)),
        ],
      );
}

class _GoalRow extends StatelessWidget {
  const _GoalRow(this.goal);
  final Goal goal;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final g = goal;
    final plan = AppScope.of(context).store.plan!;
    final day = g.remaining == 0 || g.target < m.unit
        ? null
        : reachDay(plan, g.remaining, g.perPay);
    return InkWell(
      onTap: () => editGoal(context, goal: g),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        child: MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Row(
                spacing: 10,
                children: [
                  Expanded(
                    child: Text(
                      goalName(l, g),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Icon(Icons.edit_outlined,
                      size: 18, color: AppColors.muted),
                ],
              ),
              Meter(g.target < m.unit ? 0 : g.saved / g.target),
              Text(
                [
                  // Gider yazılmadan güvenlik payının hedefi bilinmez.
                  g.target < m.unit
                      ? m.format(g.saved)
                      : l.savedOf(m.format(g.saved), m.format(g.target)),
                  if (day != null) l.stepEta(context.dates.month(day)),
                ].join(' · '),
                style: const TextStyle(fontSize: 15, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
