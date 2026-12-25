import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/quick.dart';
import '../theme.dart';
import 'command_rows.dart';
import 'common.dart';
import 'forms.dart';
import 'labels.dart';
import 'spend_sheet.dart';

/// Bütün gelirlerin kapısı: tutarı yaz, ne olduğuna dokun.
class IncomeSheet extends StatefulWidget {
  const IncomeSheet({super.key, required this.host});
  final BuildContext host;

  @override
  State<IncomeSheet> createState() => _IncomeSheetState();
}

class _IncomeSheetState extends State<IncomeSheet> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _go(Future<void> Function(BuildContext) open) {
    Navigator.of(context).pop();
    open(widget.host);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final store = AppScope.of(context).store;
    final data = store.data!;
    final plan = store.plan!;
    final next = plan.periods.firstWhere((p) => p.index > 0);
    final read = readSpend(_text.text, money: m);
    final value = read.amount;
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    LookRow row(IconData icon, (Color, Color) tone, String title, String below,
            Future<void> Function(BuildContext) open,
            {bool first = false, String amount = ''}) =>
        LookRow(
          first: first,
          look: Look.of(icon, tone),
          title: title,
          below: below,
          amount: amount,
          onTap: () => _go(open),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Heading(l.incomeHintTalk, size: 24),
        Semantics(
          label: l.incomeHintTalk,
          child: TextField(
            controller: _text,
            maxLength: 60,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            decoration: InputDecoration(
              counterText: '',
              hintText: m.format(0),
              suffixIcon: const Icon(Icons.keyboard_alt_outlined,
                  color: AppColors.green),
            ),
          ),
        ),
        if (value != null)
          Panel(
            children: [
              row(Icons.south_west_rounded, Look.green, l.incomeNow,
                  l.incomeNowBody,
                  (c) => incomeArrived(c, value, read.note ?? l.incomeRow),
                  first: true, amount: m.formatPlus(value)),
              row(Icons.payments_rounded, Look.yellow, l.salaryNow,
                  l.salaryNowBody, (c) => salaryIs(c, value)),
              row(Icons.event_repeat_rounded, Look.blue, l.incomeRegular,
                  l.incomeRegularBody, (c) => addIncome(c, amount: value)),
            ],
          )
        else
          Panel(
            children: [
              row(
                Icons.payments_rounded,
                Look.yellow,
                l.payLabel,
                context.dates.near(next.start, store.today),
                (c) => editPay(c, next.key, next.start),
                first: true,
                amount: m.format(plan.input.payFor(next.key)),
              ),
              for (final x in data.incomes)
                row(Icons.add_rounded, Look.green, x.name, l.incomeRow,
                    (c) => addIncome(c, income: x),
                    amount: m.format(x.amount)),
              row(Icons.event_repeat_rounded, Look.blue, l.incomeRegular,
                  l.incomeRegularBody, addIncome),
            ],
          ),
        if (!typing)
          NumberKeys(m.digits > 0, (k) => setState(() => typeKey(_text, k))),
      ],
    );
  }
}
