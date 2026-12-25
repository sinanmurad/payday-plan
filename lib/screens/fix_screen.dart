import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/day.dart';
import '../engine/economist.dart';
import '../engine/planner.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/tip_card.dart';
import 'analysis_screen.dart';
import 'home_screen.dart';

/// Açığı kapatma: hangi maaştan ne kadar ayrılacak, geriye ne kalacak.
class FixScreen extends StatelessWidget {
  const FixScreen({super.key, required this.target});

  /// Açık olan dönemin [Period.key] değeri.
  final Day target;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final dates = context.dates;
    final store = AppScope.of(context).store;
    final plan = store.plan;
    if (plan == null) return const SizedBox.shrink();

    final back = TextButton(
      onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
      child: Text(l.backToday),
    );
    final period =
        plan.current.key == target ? plan.current : plan.periodFor(target);
    if (period == null || period.gap == 0) {
      // Rakamlar değişti: bu açık kalmadı, belki başkası var.
      final other = plan.openGaps.firstOrNull;
      return PageFrame(
        top: const BackRow(),
        bottom: [back],
        children: [
          Heading(
            other != null
                ? gapTitle(context, plan, other)
                : l
                    .heldTitle(dates.short(plan.periods.last.end.addDays(-1)))
                    .tidy,
            size: 34,
            color: other == null ? AppColors.green : null,
          ),
        ],
      );
    }

    final report = reportFor(store.facts!);
    final held = plan.acceptedSteps[target] ?? const <HoldStep>[];
    final accepted = held.isNotEmpty;
    final fix = plan.fixFor(period);
    final steps = accepted ? held : fix.steps;
    final total = steps.fold(0, (sum, s) => sum + s.amount);
    final remaining = accepted ? period.openGap : fix.stillShort;
    final end = dates.short(period.end);
    // Daha önceki bir açık duruyorsa "hepsi karşılanıyor" denmez.
    final earlierOpen = plan.openGaps.any((p) => p.index < period.index);

    final String title;
    if (steps.isEmpty) {
      title = gapTitle(context, plan, period);
    } else if (accepted) {
      title = remaining == 0 && !earlierOpen
          ? l.heldTitle(end)
          : l.heldPartTitle(m.format(total));
    } else if (steps.length > 1 && steps.first.from.index == 0) {
      // Hem eldeki paradan hem sonraki maaşlardan.
      title = l.holdButton(m.format(total));
    } else if (steps.length > 1) {
      title = l.fixTitleMany(m.format(total));
    } else if (steps.single.from.index == 0) {
      title = l.fixTitleNow(m.format(total));
    } else {
      title = l.fixTitle(m.format(total), dates.short(steps.single.from.start));
    }
    final String body;
    if (steps.isEmpty) {
      body = l.fixNone(end);
    } else if (remaining > 0) {
      body = l.fixPartial(m.format(remaining), end);
    } else {
      body = accepted
          ? l.heldBody
          : earlierOpen
              ? l.foundExplain
              : l.fixBody(end);
    }

    return PageFrame(
      top: const BackRow(),
      bottom: [
        if (steps.isNotEmpty && !accepted)
          FilledButton(
            onPressed: () => store.hold(target),
            child: Text(l.holdButton(m.format(total))),
          ),
        if (accepted)
          OutlinedButton(
            onPressed: () => store.undoHold(target),
            child: Text(l.undo),
          ),
        back,
      ],
      children: [
        Heading(title.tidy, size: 34, color: accepted ? AppColors.green : null),
        Text(
          body.tidy,
          style: const TextStyle(
            fontSize: 18,
            height: 1.45,
            color: AppColors.muted,
          ),
        ),
        // Her ay açık varsa ayırmak yalnızca erteler; asıl çözüm analizde.
        if (report.health == Health.deficit)
          NoteCard(
            title: l.anDeficit(m.format(-report.month.left)),
            body: l.anDeficitBody,
            action: l.seeAnalysis,
            onAction: () => openAnalysis(context),
          ),
        for (final s in steps)
          Panel(
            children: [
              AmountRow(
                first: true,
                label: s.from.index == 0
                    ? l.safeRow
                    : l.leftOverFrom(dates.short(s.from.start)),
                // Adımlar her zaman ayrılmış halin planından gelir.
                amount: m.format(s.from.spare + s.amount),
              ),
              AmountRow(label: l.holdRow, amount: m.formatMinus(s.amount)),
              if (s.from.saving > 0)
                AmountRow(
                  label: l.savingRow,
                  amount: m.formatMinus(s.from.saving),
                ),
              AmountRow(
                total: true,
                label: l.yoursUntil(dates.short(s.from.end)),
                amount: m.format(s.from.free),
                amountColor: AppColors.green,
              ),
            ],
          ),
        if (steps.isNotEmpty && store.data!.essentialsPerWeek > 0)
          Text(l.tightNote, style: const TextStyle(fontSize: 16, height: 1.45)),
      ],
    );
  }
}
