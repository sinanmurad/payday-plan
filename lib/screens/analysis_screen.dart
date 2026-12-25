import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/advisor.dart';
import '../engine/economist.dart';
import '../theme.dart';
import '../widgets/card_forms.dart';
import '../widgets/common.dart';
import '../widgets/forms.dart';
import '../widgets/labels.dart';
import '../widgets/tip_card.dart';
import 'fix_screen.dart';

void openAnalysis(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => const AnalysisScreen()));

/// Teşhisin başlığı ve açıklaması.
(String, String) healthText(BuildContext context, Report r) {
  final l = context.l10n;
  final a = context.planMoney.format(r.month.left.abs());
  return switch (r.health) {
    Health.deficit => (l.anDeficit(a), l.anDeficitBody),
    Health.timing => (l.anTiming, l.anTimingBody(a)),
    Health.card => (l.anCard, l.anCardBody),
    Health.thin => (l.anThin(a), l.anThinBody),
    Health.good => (l.anGood(a), l.anGoodBody),
  };
}

/// Ayın tamamı: ne giriyor, ne çıkıyor, ne yapılmalı.
class AnalysisScreen extends StatelessWidget {
  const AnalysisScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final store = AppScope.of(context).store;
    final data = store.data;
    if (data == null) return const SizedBox.shrink();
    final facts = store.facts!;
    final report = reportFor(facts);
    final month = report.month;
    final (title, body) = healthText(context, report);
    final bad = report.health == Health.deficit;
    final (total, listed) = facts.cardSums;
    final listedMore = total > 0 && listed * 10 > total * 11;
    final asks = facts.living.any((x) => x.pay == null);
    final gap = facts.plan.openGaps.firstOrNull;
    final biggest = report.biggest;
    final cardTips = tipsFor(facts)
        .where((t) =>
            t.kind == TipKind.cardGrows ||
            t.kind == TipKind.cushion)
        .toList();
    final suggest = suggestPerPay(facts.plan);
    final started = data.goals.any((g) => g.isCushion && g.perPay > 0);
    final cushion =
        pathFor(facts).firstWhere((s) => s.kind == StepKind.cushion);

    return PageFrame(
      top: const BackRow(),
      children: [
        Heading(title.tidy, size: 32, color: bad ? AppColors.warnText : null),
        Text(body.tidy, style: const TextStyle(fontSize: 18, height: 1.45)),
        if (asks) const TipCard(Tip(TipKind.askPay)),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Heading(l.monthTitle, size: 20),
            Panel(
              children: [
                AmountRow(
                  first: true,
                  label: l.incomeRow,
                  amount: m.formatPlus(month.income),
                  amountColor: AppColors.green,
                ),
                if (month.bills > 0)
                  AmountRow(
                      label: l.yourBills, amount: m.formatMinus(month.bills)),
                if (month.living > 0)
                  AmountRow(
                    label: l.essentialsRow,
                    amount: m.formatMinus(month.living),
                  ),
                if (month.cards > 0)
                  AmountRow(
                      label: l.cardsTitle, amount: m.formatMinus(month.cards)),
                if (month.debts > 0)
                  AmountRow(
                      label: l.debtsTitle, amount: m.formatMinus(month.debts)),
                AmountRow(
                  total: true,
                  label: month.left < 0 ? l.shortRow : l.leftOver,
                  amount: month.left < 0
                      ? m.formatMinus(-month.left)
                      : m.format(month.left),
                  amountColor:
                      month.left < 0 ? AppColors.warnText : AppColors.green,
                ),
              ],
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Heading(l.whatToDo, size: 20),
            if (listedMore)
              NoteCard(
                title: l.listedTitle(m.format(listed), m.format(total)),
                body: l.listedBody,
              ),
            if (report.unknownCard > 0)
              NoteCard(
                title: l.unknownCard(m.format(report.unknownCard)),
                body: l.unknownCardBody,
              ),
            if (report.cuts.isNotEmpty)
              Panel(
                children: [
                  for (final (i, c) in report.cuts.indexed)
                    AmountRow(
                      first: i == 0,
                      label: '${livingName(l, c.item)} · '
                          '${everyLabel(l, c.item.every)} '
                          '${m.format(c.item.amount)} → ${m.format(c.to)}',
                      amount: m.formatPlus(c.saves),
                      amountColor: AppColors.green,
                      onTap: () => editLiving(context, c.item),
                    ),
                ],
              ),
            if (report.cuts.isNotEmpty)
              Text(
                report.still == 0 ? l.cutsClose : l.cutsHint,
                style: _muted,
              ),
            if (bad && report.still > 0)
              NoteCard(
                title: l.stillNeed(m.format(report.still)),
                body: biggest == null
                    ? l.stillNeedIncome
                    : l.stillNeedBody(
                        biggest.name, m.format(biggest.perYear ~/ 12)),
              ),
            if (bad)
              NoteCard(
                warn: true,
                title: l.noNewDebt,
                body: l.noNewDebtBody(m.format(report.sixMonths)),
              ),
            if (report.health == Health.timing && gap != null)
              FilledButton(
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => FixScreen(target: gap.key))),
                child: Text(l.seeFix, textAlign: TextAlign.center),
              ),
            for (final t in cardTips) TipCard(t),
            if (!bad && gap == null)
              if (!cushion.done &&
                  !started &&
                  suggest > 0 &&
                  cardTips.every((t) => t.kind != TipKind.cushion))
                NoteCard(
                  title: l.stepCushion,
                  body: l.stepCushionBody,
                  action: l.startSaving(m.format(suggest)),
                  onAction: () => addToCushion(context, perPay: suggest),
                )
              else if (cardTips.isEmpty)
                NoteCard(title: l.allGoodTitle, body: l.allGoodBody),
          ],
        ),
        if (data.cards.isNotEmpty) const CardList(),
        Text(l.notAdvice, style: _muted),
      ],
    );
  }

  static const _muted =
      TextStyle(fontSize: 15, height: 1.45, color: AppColors.muted);
}

/// Kartlar ve sıradaki ödemeleri.
class CardList extends StatelessWidget {
  const CardList({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final store = AppScope.of(context).store;
    final data = store.data!;
    String when(String id) {
      for (final p in store.plan!.periods) {
        for (final b in p.bills) {
          if (b.bill.id == id && b.date >= store.today) {
            return ' · ${context.dates.short(b.date)}';
          }
        }
      }
      return '';
    }

    int amount(String id, int or) {
      for (final p in store.plan!.periods) {
        for (final b in p.bills) {
          if (b.bill.id == id && b.date >= store.today) return b.bill.amount;
        }
      }
      return or;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Row(
          children: [
            Expanded(child: Heading(l.cardsTitle, size: 20)),
            TextButton(
                onPressed: () => editCard(context), child: Text(l.addCard)),
          ],
        ),
        if (data.cards.isNotEmpty)
          Panel(
            children: [
              for (final (i, c) in data.cards.indexed)
                AmountRow(
                  first: i == 0,
                  label: '${c.name}${when(c.billId)}',
                  amount: m.format(amount(c.billId, c.statement)),
                  onTap: () => editCard(context, card: c),
                  below: switch (store.leftOn(c)) {
                    null => null,
                    final v => l.limitOf(m.format(v), m.format(c.limit)),
                  },
                ),
            ],
          ),
      ],
    );
  }
}
