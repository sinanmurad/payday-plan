import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/planner.dart';
import '../widgets/balance_form.dart';
import '../widgets/common.dart';

/// Maaş günü: yeni dönem, kullanıcının doğruladığı bakiyeyle başlar.
class PaydayScreen extends StatelessWidget {
  const PaydayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final store = AppScope.of(context).store;
    final plan = store.plan!;
    final data = store.data!;
    return PageFrame(
      bottom: [
        TextButton(onPressed: store.payIsLate, child: Text(l.paydayLate)),
      ],
      children: [
        const SizedBox(height: 16),
        Heading(l.paydayTitle, size: 40),
        Text(
          l.paydayBody,
          style: const TextStyle(fontSize: 19, height: 1.4),
        ),
        BalanceForm(
          key: ValueKey(plan.estimatedBalance),
          initial: plan.estimatedBalance,
          money: context.planMoney,
          hint: l.paydayHint,
          button: l.paydayYes,
          bills: [
            for (final b in data.bills)
              for (final d
                  in b.due.between(store.today, store.today.addDays(1)))
                if (!data.paid.containsKey(DueBill.keyOf(b.id, d)))
                  DueBill(b, d),
          ],
          expectedPay: plan.input.payFor(plan.input.nextPay),
          incomes: store.incomesDue,
          onSave: (v, paid, _, got, arrived) => store.confirmPayday(v,
              alreadyPaid: paid, received: got, arrived: arrived),
        ),
      ],
    );
  }
}
