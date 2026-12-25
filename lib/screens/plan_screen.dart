import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/advisor.dart';
import '../engine/planner.dart';
import '../theme.dart';
import '../widgets/balance_chart.dart';
import '../widgets/common.dart';
import '../widgets/forms.dart';
import 'fix_screen.dart';

/// Önümüzdeki maaşlar ve her birinin ödeyeceği faturalar.
class PlanScreen extends StatelessWidget {
  const PlanScreen({super.key, this.tab = false});

  /// Sekme olarak açıldıysa geri düğmesi yoktur.
  final bool tab;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final plan = AppScope.of(context).store.plan;
    if (plan == null) return const SizedBox.shrink();
    final gap = plan.openGaps.where((p) => p.index > 0).firstOrNull;
    return PageFrame(
      top: tab ? null : const BackRow(),
      gap: 16,
      bottom: [
        if (gap != null)
          FilledButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => FixScreen(target: gap.key),
              ),
            ),
            child: Text(
              l.fixGap(context.planMoney.format(gap.openGap)),
              textAlign: TextAlign.center,
            ),
          ),
        if (!tab)
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l.backToday),
          ),
      ],
      children: [
        Heading(l.planTitle),
        BalanceChart(balanceLine(plan)),
        for (final p in plan.periods.skip(1)) _PaycheckCard(p, plan.unspentBy(p)),
      ],
    );
  }
}

class _PaycheckCard extends StatelessWidget {
  const _PaycheckCard(this.period, this.unspent);
  final Period period;

  /// Hiç harcanmazsa o tarihe kadar biriken.
  final int unspent;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final dates = context.dates;
    final p = period;
    final short = p.openGap > 0;
    final line = short ? AppColors.warnLine : AppColors.line;
    return Panel(
      color: short ? AppColors.warnCard : Colors.white,
      children: [
        Semantics(
          button: true,
          child: InkWell(
            onTap: () => editPay(context, p.key, p.start),
            child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Heading(dates.long(p.start), size: 19)),
              const SizedBox(width: 12),
              Text(
                m.formatPlus(p.income),
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: short ? AppColors.warnInk : AppColors.green,
                ),
              ),
              const SizedBox(width: 8),
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Icon(Icons.edit_outlined,
                    size: 18, color: AppColors.muted),
              ),
            ],
          ),
        ),
          ),
        ),
        if (p.debt > 0)
          AmountRow(
            lineColor: line,
            label: l.carriedRow,
            amount: m.formatMinus(p.debt),
          ),
        for (final x in p.extras)
          AmountRow(
            lineColor: line,
            label: context.pair(x.bill.name, dates.short(x.date)),
            amount: m.formatPlus(x.bill.amount),
          ),
        for (final b in p.bills)
          AmountRow(
            lineColor: line,
            label: context.pair(b.bill.name, dates.short(b.date)),
            amount: m.formatMinus(b.bill.amount),
          ),
        if (p.essentials > 0)
          AmountRow(
            lineColor: line,
            label: l.essentialsRow,
            amount: m.formatMinus(p.essentials),
          ),
        if (p.covered > 0)
          AmountRow(
            lineColor: line,
            label: l.fromEarlier,
            amount: m.formatPlus(p.covered),
          ),
        if (p.held > 0)
          AmountRow(
            lineColor: line,
            label: l.heldRow,
            amount: m.formatMinus(p.held),
          ),
        if (p.saving > 0)
          AmountRow(
            lineColor: line,
            label: l.savingRow,
            amount: m.formatMinus(p.saving),
          ),
        AmountRow(
          total: true,
          totalLine: short ? AppColors.warnInk : AppColors.ink,
          label: short ? l.shortRow : l.leftOver,
          amount: short ? m.formatMinus(p.openGap) : m.format(p.left),
          amountColor: short ? AppColors.warnText : AppColors.green,
        ),
        if (!short && unspent > p.left)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Text(
              l.ifUnspent(m.format(unspent)),
              style: const TextStyle(
                fontSize: 15,
                height: 1.35,
                color: AppColors.muted,
              ),
            ),
          ),
      ],
    );
  }
}
