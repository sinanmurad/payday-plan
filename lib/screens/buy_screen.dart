import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/advisor.dart';
import '../engine/ledger.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/forms.dart';

/// Almadan önce: bu alışveriş ödemelerime ne yapar?
class BuyScreen extends StatefulWidget {
  const BuyScreen({super.key, this.initial, this.parts = 1});

  /// Önceden yazılı tutar (yalnızca mağaza görselleri ve testler).
  final int? initial;
  final int parts;

  @override
  State<BuyScreen> createState() => _BuyScreenState();
}

class _BuyScreenState extends State<BuyScreen> {
  final _amount = TextEditingController();
  final _name = TextEditingController();
  late int _parts = widget.parts;
  bool _filled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    final initial = widget.initial;
    if (initial != null) _amount.text = context.planMoney.toField(initial);
  }

  @override
  void dispose() {
    _amount.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _add(int amount) async {
    final l = context.l10n;
    final m = context.planMoney;
    final store = AppScope.read(context).store;
    final before = store.data!;
    final name = _name.text.trim();
    if (_parts == 1) {
      await store.spend(amount, essentials: false);
    } else {
      final bill = instalmentBill(amount, _parts, store.today);
      await store.saveDebt(Debt(
        id: newId(),
        name: name.isEmpty ? l.debtInstalment : name,
        owed: amount,
        asOf: store.today,
        payment: bill.amount,
        due: bill.due,
      ));
    }
    if (!mounted) return;
    showNote(
      context,
      _parts == 1 ? l.takenOff(m.format(amount)) : l.addedToPlan,
      action: l.undo,
      onAction: () => store.restore(before),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final plan = AppScope.of(context).store.plan;
    if (plan == null) return const SizedBox.shrink();
    final v = m.parse(_amount.text);
    final amount = v != null && v > 0 ? v : null;
    return PageFrame(
      top: const BackRow(close: true),
      bottom: [
        if (amount != null)
          OutlinedButton(
            onPressed: () => _add(amount),
            child: Text(l.buyAdd, textAlign: TextAlign.center),
          ),
      ],
      children: [
        Heading(l.canIBuy),
        MoneyField(
          label: l.buyCost,
          controller: _amount,
          money: m,
          autofocus: widget.initial == null,
          onChanged: (_) => setState(() {}),
        ),
        Choices<int>(
          options: const [1, 3, 6, 9, 12],
          selected: _parts,
          label: (n) => n == 1 ? l.buyNow : '$n×',
          onPick: (n) => setState(() => _parts = n),
        ),
        if (_parts > 1)
          NameField(
            controller: _name,
            hint: l.debtInstalment,
            onChanged: (_) {},
          ),
        if (amount != null) _Answer(checkBuy(plan, amount, parts: _parts)),
      ],
    );
  }
}

class _Answer extends StatelessWidget {
  const _Answer(this.a);
  final BuyAnswer a;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final d = context.dates;
    final no = a.verdict == Verdict.no;
    final gap = a.gap;
    final unpaid = gap?.unpaidBills ?? const [];
    final lines = [
      if (gap != null)
        unpaid.isEmpty
            ? l.buyShort(m.format(a.gapAmount), d.short(gap.end))
            : l.buyBillShort(unpaid.first.bill.name, m.format(a.gapAmount),
                d.short(unpaid.first.date)),
      if (!no)
        l.buyDaily(m.formatFloor(a.before), m.formatFloor(a.after)),
      if (a.days > 0) l.buyDays('${a.days}'),
      if (no)
        a.earliest == null
            ? l.buyNever
            : l.buyEarliest(d.short(a.earliest!)),
    ];
    final color = no ? AppColors.warnInk : AppColors.ink;
    return Panel(
      color: no
          ? AppColors.warnCard
          : a.verdict == Verdict.tight
              ? AppColors.warnGround
              : Colors.white,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Row(
                spacing: 10,
                children: [
                  Icon(
                    no
                        ? Icons.pan_tool_outlined
                        : a.verdict == Verdict.tight
                            ? Icons.error_outline_rounded
                            : Icons.check_circle_rounded,
                    color: no ? AppColors.warnText : AppColors.green,
                  ),
                  Expanded(
                    child: Heading(
                      switch (a.verdict) {
                        Verdict.yes => l.buyYes,
                        Verdict.tight => l.buyTight,
                        Verdict.no => l.buyNo,
                      },
                      size: 24,
                      color: no ? AppColors.warnText : AppColors.green,
                    ),
                  ),
                ],
              ),
              for (final t in lines)
                Text(
                  t.tidy,
                  style: TextStyle(fontSize: 17, height: 1.4, color: color),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
