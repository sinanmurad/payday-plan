import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/planner.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'fix_screen.dart';

/// Önümüzdeki maaşlar ve her birinin ödeyeceği faturalar.
class PlanScreen extends StatelessWidget {
  const PlanScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final plan = AppScope.of(context).store.plan;
    if (plan == null) return const SizedBox.shrink();
    final gap = plan.openGaps.where((p) => p.index > 0).firstOrNull;
    return PageFrame(
      top: const BackRow(),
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
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.backToday),
        ),
      ],
      children: [
        Heading(l.planTitle),
        for (final p in plan.periods.skip(1)) _PaycheckCard(p),
      ],
    );
  }
}

class _PaycheckCard extends StatelessWidget {
  const _PaycheckCard(this.period);
  final Period period;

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
        Padding(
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
            ],
          ),
        ),
        if (p.debt > 0)
          AmountRow(
            lineColor: line,
            label: l.carriedRow,
            amount: m.formatMinus(p.debt),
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
        AmountRow(
          total: true,
          totalLine: short ? AppColors.warnInk : AppColors.ink,
          label: short ? l.shortRow : l.leftOver,
          amount: short ? m.formatMinus(p.openGap) : m.format(p.free),
          amountColor: short ? AppColors.warnText : AppColors.green,
        ),
      ],
    );
  }
}
