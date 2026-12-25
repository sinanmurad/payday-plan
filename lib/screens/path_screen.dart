import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/advisor.dart';
import '../engine/economist.dart';
import '../engine/ledger.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/forms.dart';
import '../widgets/labels.dart';
import '../widgets/tip_card.dart';
import 'analysis_screen.dart';
import 'fix_screen.dart';

/// Yol: şimdi neredesin, sıradaki adım ne, ne zaman biter.
class PathScreen extends StatelessWidget {
  const PathScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final store = AppScope.of(context).store;
    final data = store.data;
    if (data == null) return const SizedBox.shrink();
    final facts = store.facts!;
    final steps = pathFor(facts);
    final now = steps.indexWhere((s) => !s.done);
    // İlk öneri zaten Bugün ekranında; açık ise ilk adımın düğmesi gösterir.
    final tips = tipsFor(facts)
        .where((t) => !const {
              TipKind.gap, TipKind.stale, TipKind.deficit, //
            }.contains(t.kind))
        .toList();
    final (health, healthBody) = healthText(context, reportFor(facts));
    const gap8 = 8.0;

    return PageFrame(
      gap: 26,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            const SizedBox(height: 4),
            Heading(l.pathTitle),
            Text(
              l.pathBody,
              style: const TextStyle(
                fontSize: 17,
                height: 1.4,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
        NoteCard(
          title: health,
          body: healthBody,
          action: l.seeAnalysis,
          onAction: () => openAnalysis(context),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, s) in steps.indexed)
              _Step(
                step: s,
                number: i + 1,
                current: i == now,
                last: i == steps.length - 1,
              ),
          ],
        ),
        if (tips.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap8,
            children: [
              Heading(l.ideasTitle, size: 20),
              for (final t in tips) TipCard(t),
            ],
          ),
        const CardList(),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap8,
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
          spacing: gap8,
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
                children: [
                  for (final g in data.goals) _GoalRow(g),
                ],
              ),
          ],
        ),
      ],
    );
  }

  static const _muted =
      TextStyle(fontSize: 16, height: 1.45, color: AppColors.muted);

  String _debtLabel(BuildContext context, Debt d) {
    final end = d.payoff().end;
    final rate = d.rateBps == 0 ? '' : ' · ${percent(context, d.rateBps)}';
    return '${d.name}$rate'
        '${end == null ? '' : ' · ${context.dates.month(end)}'}';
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
    final day = g.remaining == 0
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
              Meter(g.saved / g.target),
              Text(
                [
                  l.savedOf(m.format(g.saved), m.format(g.target)),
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

class _Step extends StatelessWidget {
  const _Step({
    required this.step,
    required this.number,
    required this.current,
    required this.last,
  });

  final PathStep step;
  final int number;
  final bool current;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final d = context.dates;
    final s = step;
    final store = AppScope.of(context).store;
    final cushion = store.data!.goals.where((g) => g.isCushion).firstOrNull;
    final saving = s.kind == StepKind.cushion || s.kind == StepKind.monthAhead;
    final when = s.day == null ? null : l.stepEta(d.month(s.day!));
    final title = switch (s.kind) {
      StepKind.payday => l.stepPayday(d.short(s.day!)),
      StepKind.horizon => l.stepHorizon(d.short(s.day!)),
      StepKind.cushion => l.stepCushion,
      StepKind.debt => l.stepDebt,
      StepKind.monthAhead => l.stepMonth,
    };
    final lines = <String>[
      if (s.done)
        l.stepDone
      else ...[
        if (s.kind == StepKind.payday || s.kind == StepKind.horizon)
          l.missing(m.format(s.need)),
        if (saving) l.savedOf(m.format(s.have), m.format(s.need)),
        if (s.kind == StepKind.debt) ...[
          m.format(s.need),
          if (current) l.debtFirst(s.debt!.name),
        ],
        if (when != null &&
            s.kind != StepKind.payday &&
            s.kind != StepKind.horizon)
          when,
      ],
    ];
    final why = switch (s.kind) {
      StepKind.cushion => l.stepCushionBody,
      StepKind.monthAhead => l.stepMonthBody,
      _ => null,
    };
    Widget? action;
    if (current) {
      final gap = store.plan!.openGaps.firstOrNull;
      if (!saving && s.kind != StepKind.debt && gap != null) {
        action = FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.warnInk),
          onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                  builder: (_) => FixScreen(target: gap.key))),
          child: Text(l.seeFix, textAlign: TextAlign.center),
        );
      } else if (saving && (cushion?.perPay ?? 0) == 0 && s.suggest > 0) {
        action = FilledButton(
          onPressed: () => addToCushion(context, perPay: s.suggest),
          child: Text(
            l.startSaving(m.format(s.suggest)),
            textAlign: TextAlign.center,
          ),
        );
      }
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Column(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: s.done || current ? AppColors.green : Colors.white,
                  border: Border.all(
                    color: s.done || current
                        ? AppColors.green
                        : AppColors.border,
                    width: 2,
                  ),
                ),
                child: s.done
                    ? const Icon(Icons.check_rounded,
                        size: 20, color: Colors.white)
                    : Text(
                        '$number',
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: current ? Colors.white : AppColors.muted,
                        ),
                      ),
              ),
              if (!last)
                Expanded(
                  child: Container(
                    width: 2,
                    color: s.done ? AppColors.green : AppColors.border,
                  ),
                ),
            ],
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 4, bottom: last ? 0 : 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  Text(
                    title.tidy,
                    style: TextStyle(
                      fontSize: 18,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                      color: s.done || current ? null : AppColors.muted,
                    ),
                  ),
                  Text(
                    lines.join(' · '),
                    style:
                        const TextStyle(fontSize: 15, color: AppColors.muted),
                  ),
                  if (saving && !s.done && (current || s.have > 0))
                    Meter(s.progress),
                  if (current && why != null)
                    Text(why,
                        style: const TextStyle(fontSize: 16, height: 1.4)),
                  ?action,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
