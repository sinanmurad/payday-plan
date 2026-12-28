import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/advisor.dart';
import '../engine/cards.dart';
import '../engine/ledger.dart';
import '../theme.dart';
import '../widgets/card_forms.dart';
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
  String _pay = Living.cash;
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

  Future<void> _add(int amount, CreditCard? card) async {
    final l = context.l10n;
    final m = context.planMoney;
    final store = AppScope.read(context).store;
    final before = store.data!;
    final name = _name.text.trim();
    final day = card?.dueFor(store.today);
    if (card != null) {
      await store.spend(amount,
          essentials: false, card: card.id, parts: _parts);
    } else if (_parts == 1) {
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
      withChange(
          context,
          day != null && _parts == 1
              ? l.onCard(m.format(amount), context.dates.short(day))
              : _parts == 1
                  ? l.takenOff(m.format(amount))
                  : l.addedToPlan,
          before),
      action: l.undo,
      onAction: () => store.restore(before),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final store = AppScope.of(context).store;
    final plan = store.plan;
    if (plan == null) return const SizedBox.shrink();
    final cards = store.data!.cards;
    final card = cards.where((c) => c.id == _pay).firstOrNull;
    final v = m.parse(_amount.text);
    final amount = v != null && v > 0 ? v : null;
    return PageFrame(
      top: const BackRow(close: true),
      bottom: [
        if (amount != null)
          OutlinedButton(
            onPressed: () => _add(amount, card),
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
        if (cards.isNotEmpty)
          PayChoice(
            cards: cards,
            left: store.cardsLeft,
            selected: card?.id ?? Living.cash,
            onPick: (p) => setState(() => _pay = p),
          ),
        LimitNote(left: store.cardsLeft[card?.id], amount: amount),
        if (_parts > 1 && card == null)
          NameField(
            controller: _name,
            hint: l.debtInstalment,
            onChanged: (_) {},
          ),
        if (amount != null) 
          _Answer(checkBuy(plan, amount, parts: _parts, card: card),
              card: card != null),
      ],
    );
  }
}

class _Answer extends StatelessWidget {
  const _Answer(this.a, {required this.card});
  final BuyAnswer a;

  /// Kredi kartıyla alınıyor: bugünkü para değişmez.
  final bool card;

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
      if (card)
        l.cardNotFree
      else if (a.days > 0) l.buyDays('${a.days}'),
      if (no)
        a.earliest == null
            ? l.buyNever
            : l.buyEarliest(d.short(a.earliest!)),
    ];
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: AppColors.lift,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: no
              ? const [Color(0xFFC2224A), Color(0xFF7D1238)]
              : const [Color(0xFF1F7480), Color(0xFF0B2F3A)],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Heading(
            switch (a.verdict) {
              Verdict.yes => l.buyYes,
              Verdict.tight => l.buyTight,
              Verdict.no => l.buyNo,
            },
            size: 38,
            color: no ? Colors.white : AppColors.sun,
          ),
          if (!no && a.before > 0)
            ExcludeSemantics(
              child: SizedBox(
                height: 150,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: 12,
                  children: [
                    _bar(m.formatFloor(a.before), 1, AppColors.deep,
                        Colors.white),
                    _bar(m.formatFloor(a.after),
                        (a.after / a.before).clamp(.3, 1.0), AppColors.sky,
                        AppColors.ink),
                  ],
                ),
              ),
            ),
          for (final t in lines)
            Text(
              t.tidy,
              style: const TextStyle(
                  fontSize: 18, height: 1.4, color: Colors.white),
            ),
        ],
      ),
    );
  }

  /// Günlük rakamın önceki ve sonraki hali.
  Widget _bar(String text, double part, Color color, Color ink) => Expanded(
        child: FractionallySizedBox(
          heightFactor: part,
          alignment: Alignment.bottomCenter,
          child: Container(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(16),
            ),
            padding: const EdgeInsets.fromLTRB(14, 10, 12, 0),
            alignment: AlignmentDirectional.topStart,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(text, style: display(44, color: ink)),
            ),
          ),
        ),
      );
}
