import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_scope.dart';
import '../engine/advisor.dart';
import '../engine/day.dart';
import '../engine/planner.dart';
import '../theme.dart';
import '../widgets/card_forms.dart';
import '../widgets/common.dart';
import '../widgets/forms.dart';

/// Takvim: önümüzdeki günler, ne çıkacak, ne girecek.
class CalendarScreen extends StatelessWidget {
  const CalendarScreen({super.key});

  static const _days = 40;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final plan = AppScope.of(context).store.plan;
    if (plan == null) return const SizedBox.shrink();
    final bills = <Day, List<DueBill>>{};
    final extras = <Day, List<DueBill>>{};
    final pays = <Day, Period>{};
    for (final p in plan.periods) {
      if (p.index > 0) pays[p.start] = p;
      for (final b in p.bills) {
        bills.putIfAbsent(b.date, () => []).add(b);
      }
      for (final x in p.extras) {
        extras.putIfAbsent(x.date, () => []).add(x);
      }
    }
    final under = {
      for (final x in balanceLine(plan))
        if (x.balance < 0) x.day,
    };
    final span = plan.today.daysUntil(plan.periods.last.end);
    final count = span < _days ? span : _days;
    final perRow =
        MediaQuery.textScalerOf(context).scale(1) > 1.3 ? 3 : 4;

    Widget cell(Day d) {
      final pay = pays[d];
      final out = bills[d] ?? const <DueBill>[];
      final more = extras[d] ?? const <DueBill>[];
      final today = d == plan.today;
      final sum = out.fold(0, (a, b) => a + b.bill.amount);
      final inn = more.fold(pay?.income ?? 0, (a, b) => a + b.bill.amount);
      final bad = under.contains(d);
      final background = pay != null
          ? AppColors.sun
          : bad
              ? AppColors.warnCard
              : today
                  ? AppColors.sky
                  : Colors.white;
      final name = pay != null
          ? l.payLabel
          : out.isNotEmpty
              ? out.length == 1
                  ? out.single.bill.name
                  : '${out.first.bill.name} +${out.length - 1}'
              : more.isNotEmpty
                  ? more.first.bill.name
                  : '';
      final amounts = [
        if (inn > 0) m.formatPlus(inn),
        if (sum > 0) m.formatMinus(sum),
      ];
      return Semantics(
        button: amounts.isNotEmpty,
        child: Material(
          color: background,
          child: InkWell(
            onTap: amounts.isEmpty
                ? null
                : () => showFormSheet<void>(
                    context, _DaySheet(d, pay, out, more)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 96),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${d.day} ${DateFormat.E(context.lang).format(d.toLocal(12))}',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight:
                            today || pay != null ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                    if (amounts.isNotEmpty)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14, height: 1.3),
                          ),
                          for (final a in amounts)
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                a,
                                style: display(26,
                                    color: bad && a == amounts.last && sum > 0
                                        ? AppColors.warnText
                                        : AppColors.ink),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return PageFrame(
      background: AppColors.sky,
      top: const BackRow(),
      gap: 8,
      bleed: ColoredBox(
        color: AppColors.deep,
        child: Column(
          spacing: 2,
          children: [
            const SizedBox(height: 0),
            for (var i = 0; i < count; i += perRow)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 2,
                  children: [
                    for (var j = i; j < i + perRow; j++)
                      Expanded(
                        child: j < count
                            ? cell(plan.today.addDays(j))
                            : const SizedBox.shrink(),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 24),
          ],
        ),
      ),
      children: [
        Heading(l.calendarTitle, size: 44),
        Text(
          l.totalUntil(m.formatFloor(plan.safeToSpend),
              context.dates.short(plan.nextPayday)).tidy,
          style: const TextStyle(fontSize: 18, height: 1.35),
        ),
      ],
    );
  }
}

/// Bir günün giren ve çıkanları.
class _DaySheet extends StatelessWidget {
  const _DaySheet(this.day, this.pay, this.out, this.extras);
  final Day day;
  final Period? pay;
  final List<DueBill> out;
  final List<DueBill> extras;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final page = Navigator.of(context);
    final store = AppScope.of(context).store;
    // Yalnızca bu dönemin ve yaklaşanların ödendiği söylenebilir.
    final open = store.billsAhead.map((b) => b.key).toSet();
    void after(void Function(BuildContext) next) {
      final under = page.context;
      page.pop();
      next(under);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Heading(context.dates.long(day), size: 26),
        Panel(
          children: [
            if (pay != null)
              AmountRow(
                first: true,
                label: l.payLabel,
                amount: m.formatPlus(pay!.income),
                onTap: () => after((c) => editPay(c, pay!.key, pay!.start)),
              ),
            for (final x in extras)
              AmountRow(
                first: pay == null && x == extras.first,
                label: x.bill.name,
                amount: m.formatPlus(x.bill.amount),
              ),
            for (final (i, b) in out.indexed)
              AmountRow(
                first: pay == null && extras.isEmpty && i == 0,
                label: b.bill.name,
                amount: m.formatMinus(b.bill.amount),
                actionIcon: Icons.check_circle_outline_rounded,
                onTap: open.contains(b.key)
                    ? () => after((c) => payBill(c, b))
                    : null,
              ),
          ],
        ),
        if (out.any((b) => open.contains(b.key)))
          Text(
            l.tapWhenPaid,
            style: const TextStyle(
                fontSize: 15, height: 1.4, color: AppColors.muted),
          ),
      ],
    );
  }
}
