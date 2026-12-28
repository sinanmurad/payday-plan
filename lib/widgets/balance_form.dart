import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/money.dart';
import '../engine/planner.dart';
import 'common.dart';

/// Bakiye kutusu ve "bu bakiyeden çoktan çıkmış" faturalar.
class BalanceForm extends StatefulWidget {
  const BalanceForm({
    super.key,
    required this.initial,
    required this.bills,
    required this.money,
    required this.hint,
    required this.button,
    required this.onSave,
    this.autofocus = false,
    this.askPaidEarly = false,
    this.expectedPay,
    this.incomes = const [],
    this.typed = false,
  });

  /// [initial] kişinin yazdığı bakiye: işaretler onu değiştirmez.
  final bool typed;

  /// Günü gelmiş diğer gelirler: bu bakiyenin içinde mi?
  final List<DueBill> incomes;

  /// Yatması beklenen maaş; yazılan farklıysa bakiye önerisi de değişir.
  final int? expectedPay;

  final int initial;
  final List<DueBill> bills;
  final Money money;
  final String hint;
  final String button;
  final void Function(int balance, Set<String> alreadyPaid, bool paidEarly,
      int? received, Set<String> arrived) onSave;

  /// Maaş takvimden önce yatmış olabilir (hafta sonu, tatil).
  final bool askPaidEarly;
  final bool autofocus;

  @override
  State<BalanceForm> createState() => _BalanceFormState();
}

class _BalanceFormState extends State<BalanceForm> {
  late final _text =
      TextEditingController(text: widget.money.toField(widget.initial));
  late final _got = TextEditingController(
    text: widget.expectedPay == null
        ? ''
        : widget.money.toField(widget.expectedPay!),
  );
  late bool _typed = widget.typed;
  final _paid = <String>{};
  final _arrived = <String>{};
  bool _tried = false;
  bool _paidEarly = false;

  @override
  void dispose() {
    _text.dispose();
    _got.dispose();
    super.dispose();
  }

  /// Bakiye elle yazılmadıysa öneri, işaretlenenlere göre değişir.
  void _suggest() {
    if (_typed) return;
    var total = widget.initial;
    for (final x in widget.incomes) {
      if (_arrived.contains(x.key)) total += x.bill.amount;
    }
    if (!widget.askPaidEarly && widget.expectedPay != null) {
      total += (widget.money.parse(_got.text) ?? widget.expectedPay!) -
          widget.expectedPay!;
    }
    _text.text = widget.money.toField(total);
  }

  Widget _checks(List<DueBill> list, Set<String> picked, VoidCallback after) =>
      Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (final b in list)
              CheckboxListTile(
                value: picked.contains(b.key),
                onChanged: (on) => setState(() {
                  on == true ? picked.add(b.key) : picked.remove(b.key);
                  after();
                }),
                title: Text(
                  context.pair(b.bill.name, context.dates.short(b.date)),
                ),
                secondary: Text(
                  widget.money.format(b.bill.amount),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                controlAffinity: ListTileControlAffinity.leading,
              ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final value = widget.money.parse(_text.text);
    final asks =
        widget.expectedPay != null && (!widget.askPaidEarly || _paidEarly);
    final got = asks ? widget.money.parse(_got.text) : null;
    final gotOk = !asks || (got != null && got >= 0);
    final received = MoneyField(
      label: l.receivedLabel,
      controller: _got,
      money: widget.money,
      error: _tried && !gotOk ? l.errAmount : null,
      onChanged: (_) => setState(() {
        final v = widget.money.parse(_got.text);
        if (v != null) _suggest();
      }),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        if (asks && !widget.askPaidEarly) received,
        MoneyField(
          label: l.balanceLabel,
          controller: _text,
          money: widget.money,
          allowNegative: true,
          autofocus: widget.autofocus,
          error: _tried && value == null ? l.errAmount : null,
          onChanged: (_) => setState(() => _typed = true),
        ),
        Text(widget.hint, style: const TextStyle(fontSize: 16, height: 1.4)),
        if (widget.incomes.isNotEmpty) ...[
          Text(
            l.incomeInBalance,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          _checks(widget.incomes, _arrived, _suggest),
        ],
        if (widget.bills.isNotEmpty) ...[
          Text(
            l.alreadyPaidHeader,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          _checks(widget.bills, _paid, () {}),
        ],
        if (widget.askPaidEarly)
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: CheckboxListTile(
              value: _paidEarly,
              onChanged: (on) => setState(() => _paidEarly = on == true),
              title: Text(l.paidEarly),
              controlAffinity: ListTileControlAffinity.leading,
            ),
          ),
        if (asks && widget.askPaidEarly) received,
        FilledButton(
          onPressed: () {
            setState(() => _tried = true);
            if (value != null && gotOk) {
              widget.onSave(value, _paid, _paidEarly, got, _arrived);
            }
          },
          child: Text(widget.button, textAlign: TextAlign.center),
        ),
      ],
    );
  }
}
