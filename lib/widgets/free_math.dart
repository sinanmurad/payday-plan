import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/advisor.dart';
import '../engine/ledger.dart';
import '../engine/planner.dart';
import '../screens/fix_screen.dart';
import '../theme.dart';
import 'card_forms.dart';
import 'common.dart';
import 'forms.dart';
import 'labels.dart';

/// Hesabın yazılı hali: ad, alt satır, tutar. İlk satır hesaptaki para, son
/// satır "güvenle harca". Rakamlar [Plan.freeParts]'tan gelir, yapay zekadan
/// değil.
List<(String, String, String, FreePart?)> freeLines(BuildContext context) {
  final l = context.l10n;
  final m = context.planMoney;
  final dates = context.dates;
  final store = AppScope.read(context).store;
  final plan = store.plan!;
  final d = store.data!;
  final parts = plan.freeParts;
  if (parts.isEmpty && plan.current.openGap > 0) return const [];
  final left = todayLeft(plan, store.facts!.spends);
  // Neyin hesaptan sayıldığı yazsın; kartla ödenen varsa yanlışı görünür.
  final paid = [
    for (final x in d.living)
      if (!d.onCard(x.pay))
        '${livingName(l, x)} ${m.format(x.amount)}',
  ].join(', ');
  return [
    (l.inAccount, '', m.format(plan.inAccount), null),
    for (final p in parts)
      (
        switch (p.kind) {
          FreeKind.living => l.essentialsRow,
          FreeKind.bill || FreeKind.extra => p.due!.bill.name,
          FreeKind.held => l.heldRow,
          FreeKind.reserved => l.reservedRow,
          FreeKind.notYet => l.laterRow,
        },
        switch (p.kind) {
          FreeKind.living => [l.daysToPay(plan.daysLeft), ?_some(paid)]
              .join(' · '),
          FreeKind.bill || FreeKind.extra => dates.near(p.due!.date, plan.today),
          FreeKind.held => p.key == null ? '' : dates.short(p.key!),
          _ => '',
        },
        p.amount < 0 ? m.formatMinus(-p.amount) : m.formatPlus(p.amount),
        p,
      ),
    plan.current.openGap > 0
        ? (l.shortRow, '', m.formatMinus(plan.current.openGap), null)
        : (l.safeRow, '', m.format(plan.safeToSpend), null),
    // Ana ekrandaki rakamın aynısı.
    if (plan.daysLeft > 1 && plan.current.openGap == 0)
      (
        l.todayLabel,
        // Bugün harcandıysa bölme işareti yanıltır.
        _today(context, plan, left),
        m.formatFloor(left),
        null,
      ),
  ];
}

String _today(BuildContext context, Plan plan, int left) =>
    left == plan.perDay
        ? '÷ ${plan.daysLeft}'
        : left < context.planMoney.unit
            ? context.l10n.fromTomorrow(context.planMoney
                .formatFloor(plan.safeToSpend ~/ (plan.daysLeft - 1)))
            : '';

String? _some(String s) => s.isEmpty ? null : s;

/// Aynı hesap satır satır; dokununca ilgili kayıt açılır.
class FreeMath extends StatelessWidget {
  const FreeMath({super.key});

  @override
  Widget build(BuildContext context) {
    AppScope.of(context); // plan değişince yenilenir
    final lines = freeLines(context);
    return Panel(
      children: [
        for (final (i, (label, below, amount, part)) in lines.indexed)
          AmountRow(
            first: i == 0,
            label: label,
            below: below.isEmpty ? null : below,
            amount: amount,
            total: part == null && i > 0,
            amountColor: part == null && i > 0 ? AppColors.green : null,
            actionIcon: switch (part?.kind) {
              FreeKind.bill || FreeKind.extra => Icons.check_rounded,
              _ => Icons.edit_outlined,
            },
            onTap: i == 0
                ? () => checkBalance(context)
                : switch (part?.kind) {
                    FreeKind.bill => () => payBill(context, part!.due!),
                    FreeKind.extra => () => receiveIncome(context, part!.due!),
                    FreeKind.held when part!.key != null => () =>
                        Navigator.of(context).push(MaterialPageRoute<void>(
                            builder: (_) => FixScreen(target: part.key!))),
                    FreeKind.living => () => _costs(context),
                    _ => null,
                  },
          ),
      ],
    );
  }
}

/// Hesaptan sayılan günlük giderler; yanlış olan burada düzelir.
Future<void> _costs(BuildContext context) => showFormSheet<void>(
      context,
      Builder(
        builder: (context) {
          final l = context.l10n;
          final m = context.planMoney;
          final d = AppScope.of(context).store.data!;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              Heading(l.regularCosts, size: 24),
              Panel(
                children: [
                  for (final (i, x) in d.living.indexed)
                    LookRow(
                      first: i == 0,
                      look: catLook(x.cat),
                      title: livingName(l, x),
                      below: [
                        everyLabel(l, x.every),
                        if (x.pay case final String p)
                          payLabel(l, d.cards, d.onCard(p) ? p : Living.cash),
                      ].join(' · '),
                      amount: m.format(x.amount),
                      onTap: () => editLiving(context, x),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );

/// Ana ekrandaki rakama dokununca: nasıl çıktığı.
Future<void> showFreeMath(BuildContext context) => showFormSheet<void>(
      context,
      Builder(
        builder: (context) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            Heading(context.l10n.howWorked, size: 24),
            const FreeMath(),
          ],
        ),
      ),
    );
