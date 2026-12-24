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
  });

  final int initial;
  final List<DueBill> bills;
  final Money money;
  final String hint;
  final String button;
  final void Function(int balance, Set<String> alreadyPaid, bool paidEarly)
      onSave;

  /// Maaş takvimden önce yatmış olabilir (hafta sonu, tatil).
  final bool askPaidEarly;
  final bool autofocus;

  @override
  State<BalanceForm> createState() => _BalanceFormState();
}

class _BalanceFormState extends State<BalanceForm> {
  late final _text =
      TextEditingController(text: widget.money.toField(widget.initial));
  final _paid = <String>{};
  bool _tried = false;
  bool _paidEarly = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final value = widget.money.parse(_text.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        MoneyField(
          label: l.balanceLabel,
          controller: _text,
          money: widget.money,
          allowNegative: true,
          autofocus: widget.autofocus,
          error: _tried && value == null ? l.errAmount : null,
          onChanged: (_) => setState(() {}),
        ),
        Text(widget.hint, style: const TextStyle(fontSize: 16, height: 1.4)),
        if (widget.bills.isNotEmpty) ...[
          Text(
            l.alreadyPaidHeader,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final b in widget.bills)
                  CheckboxListTile(
                    value: _paid.contains(b.key),
                    onChanged: (on) => setState(
                      () => on == true ? _paid.add(b.key) : _paid.remove(b.key),
                    ),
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
          ),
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
        FilledButton(
          onPressed: () {
            setState(() => _tried = true);
            if (value != null) widget.onSave(value, _paid, _paidEarly);
          },
          child: Text(widget.button, textAlign: TextAlign.center),
        ),
      ],
    );
  }
}
