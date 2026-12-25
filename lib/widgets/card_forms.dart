import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/cards.dart';
import '../engine/day.dart';
import '../engine/ledger.dart';
import '../engine/money.dart';
import '../engine/recurrence.dart';
import '../l10n/app_localizations.dart';
import '../screens/setup_screen.dart' show pickDay;
import '../theme.dart';
import 'common.dart';
import 'forms.dart';

IconData payIcon(String pay) => pay == Living.cash
    ? Icons.account_balance_wallet_outlined
    : Icons.credit_card_rounded;

String payLabel(AppLocalizations l, List<CreditCard> cards, String pay) =>
    cards.where((c) => c.id == pay).firstOrNull?.name ??
    (pay == Living.cash ? l.payCash : l.payCard);

/// Hesaptan mı, hangi kartla mı?
class PayChoice extends StatelessWidget {
  const PayChoice({
    super.key,
    required this.cards,
    required this.selected,
    required this.onPick,
    this.offerNew = false,
  });

  /// Henüz kart yokken "kredi kartı" seçeneğinin değeri.
  static const newCard = 'new';

  final List<CreditCard> cards;
  final String? selected;
  final ValueChanged<String> onPick;
  final bool offerNew;

  @override
  Widget build(BuildContext context) => Choices<String>(
        options: [
          Living.cash,
          for (final c in cards) c.id,
          if (offerNew && cards.isEmpty) newCard,
        ],
        selected: selected,
        label: (p) => payLabel(context.l10n, cards, p),
        icon: payIcon,
        onPick: onPick,
      );
}

/// "Kartla ödüyorum": kart varsa onu, yoksa karta benzeyen ödemeyi sorar.
/// null: vazgeçildi. Boş metin: kart hiç yazılmamış, yeni kart gerekir.
Future<String?> chooseCard(
  BuildContext context, {
  required List<CreditCard> cards,
  required List<(String, String)> likely,
}) async {
  final options = cards.isNotEmpty
      ? [for (final c in cards) (c.id, c.name)]
      : likely;
  if (options.isEmpty) return '';
  if (options.length == 1) return options.single.$1;
  final picked = await pickFrom<(String, String)>(
    context,
    options: options,
    selected: null,
    label: (o) => o.$2,
  );
  return picked?.$1;
}

/// Bugün ekranındaki sorunun "kredi kartı" cevabı.
Future<void> answerWithCard(BuildContext context) async {
  final l = context.l10n;
  final store = AppScope.read(context).store;
  final before = store.data!;
  var id = await chooseCard(
    context,
    cards: before.cards,
    likely: [for (final b in likelyCards(before.bills)) (b.id, b.name)],
  );
  if (id == null || !context.mounted) return;
  if (id.isEmpty) {
    final made = await showFormSheet<FormResult<CreditCard>>(
      context,
      CardSheet(
        money: context.money(before.currency),
        today: store.today,
        currency: before.currency,
      ),
    );
    final card = made?.value;
    if (card == null) return;
    await store.saveCard(card);
    id = card.id;
  }
  await store.payWith(id);
  if (!context.mounted) return;
  showNote(context, l.addedToPlan,
      action: l.undo, onAction: () => store.restore(before));
}

Future<void> editCard(BuildContext context, {CreditCard? card}) async {
  final store = AppScope.read(context).store;
  final d = store.data!;
  final result = await showFormSheet<FormResult<CreditCard>>(
    context,
    CardSheet(
      money: context.money(d.currency),
      today: store.today,
      currency: d.currency,
      card: card,
      load: card == null ? null : d.loadOf(card),
    ),
  );
  if (result == null) return;
  final value = result.value;
  if (value != null) {
    await store.saveCard(value);
  } else if (card != null) {
    await store.removeCard(card.id);
  }
}

/// Kesilen ekstrenin tutarı: tek rakam.
Future<void> askStatement(BuildContext context, CreditCard card) async {
  final store = AppScope.read(context).store;
  final amount = await showFormSheet<int>(
    context,
    _StatementSheet(card: card, money: context.money(store.data!.currency)),
  );
  if (amount == null || !context.mounted) return;
  final l = context.l10n;
  final before = store.data!;
  await store.setStatement(card.id, amount);
  if (!context.mounted) return;
  showNote(context, l.addedToPlan,
      action: l.undo, onAction: () => store.restore(before));
}

class _StatementSheet extends StatefulWidget {
  const _StatementSheet({required this.card, required this.money});
  final CreditCard card;
  final Money money;

  @override
  State<_StatementSheet> createState() => _StatementSheetState();
}

class _StatementSheetState extends State<_StatementSheet> {
  final _amount = TextEditingController();
  bool _tried = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  int? get _value {
    final v = widget.money.parse(_amount.text);
    return v != null && v >= 0 ? v : null;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Heading(widget.card.name, size: 24),
        MoneyField(
          label: l.cardStatement,
          controller: _amount,
          money: widget.money,
          autofocus: true,
          error: _tried && _value == null ? l.errAmount : null,
          onChanged: (_) => setState(() {}),
        ),
        FilledButton(
          onPressed: () {
            setState(() => _tried = true);
            final v = _value;
            if (v != null) Navigator.of(context).pop(v);
          },
          child: Text(l.save),
        ),
      ],
    );
  }
}

class CardSheet extends StatefulWidget {
  const CardSheet({
    super.key,
    required this.money,
    required this.today,
    required this.currency,
    this.card,
    this.load,
  });

  final Money money;
  final Day today;
  final String currency;
  final CreditCard? card;
  final CardLoad? load;

  @override
  State<CardSheet> createState() => _CardSheetState();
}

class _CardSheetState extends State<CardSheet> {
  late final _name = TextEditingController(text: widget.card?.name ?? '');
  late final _statement = TextEditingController(
    text: widget.card == null
        ? ''
        : widget.money.toField(widget.card!.statement),
  );
  late final _part = TextEditingController(
    text: (widget.card?.part ?? 0) == 0
        ? ''
        : widget.money.toField(widget.card!.part),
  );
  // Türkiye ve Brezilya'da kart faizi aylık söylenir.
  late bool _monthlyRate =
      widget.currency == 'TRY' || widget.currency == 'BRL';
  late final _rate = TextEditingController(
    text: (widget.card?.rateBps ?? 0) == 0
        ? ''
        : Money('USD', context.lang)
            .toField(widget.card!.rateBps ~/ (_monthlyRate ? 12 : 1)),
  );
  late Day? _date = widget.card?.nextDue(widget.today);
  late final Day? _original = _date;
  late int? _closeDays = widget.card?.closeDays;
  late bool _partly = (widget.card?.part ?? 0) > 0;
  bool _tried = false;

  @override
  void dispose() {
    for (final c in [_name, _statement, _part, _rate]) {
      c.dispose();
    }
    super.dispose();
  }

  int get _close => _closeDays ?? defaultCloseDays(widget.currency);

  int? get _statementValue {
    final v = widget.money.parse(_statement.text);
    return v != null && v >= 0 ? v : null;
  }

  int? get _partValue {
    if (!_partly) return 0;
    final v = widget.money.parse(_part.text);
    return v != null && v > 0 ? v : null;
  }

  int? get _rateBps {
    if (!_partly || _rate.text.trim().isEmpty) return 0;
    final v = Money('USD', context.lang).parse(_rate.text);
    if (v == null || v < 0 || v > 100000) return null;
    return _monthlyRate ? v * 12 : v;
  }

  CreditCard? get _value {
    final old = widget.card;
    final statement = _statementValue;
    final part = _partValue;
    final rate = _rateBps;
    final date = _date;
    if (statement == null || part == null || rate == null || date == null) {
      return null;
    }
    // Tutar ve tarih değişmediyse bilinen ekstreler korunur.
    final same = old != null &&
        statement == old.statement &&
        date == _original &&
        date == old.statementDue;
    return CreditCard(
      id: old?.id ?? newId(),
      name: _name.text.trim(),
      statement: statement,
      statementDue: date,
      due: old != null && date == _original
          ? old.due
          : Recurrence(Repeat.monthly, date),
      asOf: same ? old.asOf : widget.today,
      closeDays: _close,
      base: same ? old.base : -1,
      past: same ? old.past : const [],
      seen: same ? old.seen : DateTime.now().microsecondsSinceEpoch,
      part: part,
      rateBps: rate,
    );
  }

  void _save() {
    setState(() => _tried = true);
    final value = _value;
    if (value == null || value.name.isEmpty) return;
    Navigator.of(context).pop(FormResult(value));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = widget.money;
    final value = _value;
    final load = widget.load;
    final date = _date;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Heading(widget.card == null ? l.addCard : l.changeCard, size: 24),
        NameField(
          controller: _name,
          hint: l.debtCard,
          error: _tried && _name.text.trim().isEmpty ? l.errName : null,
          onChanged: (_) => setState(() {}),
        ),
        MoneyField(
          label: l.cardStatement,
          controller: _statement,
          money: m,
          error: _tried && _statementValue == null ? l.errAmount : null,
          onChanged: (_) => setState(() {}),
        ),
        Text(l.cardStatementHint, style: _hint),
        PickerField(
          label: l.billDue,
          value: date == null ? l.pickDate : context.dates.long(date),
          placeholder: date == null,
          error: _tried && date == null ? l.errDate : null,
          onTap: () async {
            final d =
                await pickDay(context, initial: _date, first: widget.today);
            if (d != null && mounted) setState(() => _date = d);
          },
        ),
        if (date != null)
          PickerField(
            label: l.cardClose,
            value: '${date.addDays(-_close).day}',
            onTap: () async {
              final d = await pickFrom<int>(
                context,
                options: [for (var i = 1; i <= 31; i++) i],
                selected: date.addDays(-_close).day,
                label: (i) => '$i',
              );
              if (d != null && mounted) {
                setState(() => _closeDays = closeDaysFor(date, d));
              }
            },
          ),
        Choices<bool>(
          options: const [false, true],
          selected: _partly,
          label: (p) => p ? l.cardPart : l.cardFull,
          onPick: (p) => setState(() => _partly = p),
        ),
        if (_partly) ...[
          MoneyField(
            label: l.cardPartAmount,
            controller: _part,
            money: m,
            error: _tried && _partValue == null ? l.errAmount : null,
            onChanged: (_) => setState(() {}),
          ),
          Labeled(
            label: l.cardRate,
            child: TextField(
              controller: _rate,
              maxLength: 6,
              textDirection: TextDirection.ltr,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onTapOutside: (_) =>
                  FocusManager.instance.primaryFocus?.unfocus(),
              onChanged: (_) => setState(() {}),
              style:
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              decoration: InputDecoration(
                counterText: '',
                errorText: _rateBps == null ? l.errAmount : null,
              ),
            ),
          ),
          Choices<bool>(
            options: const [true, false],
            selected: _monthlyRate,
            label: (x) => x ? l.everyMonth : l.everyYear,
            onPick: (x) => setState(() => _monthlyRate = x),
          ),
        ],
        if (load != null && load.monthly > 0)
          Text(l.cardIncludes(m.format(load.monthly)), style: _hint),
        if (value != null && load != null && !_partly)
          Text(
            l.cardNext(m.format(value.monthly(load))),
            style: const TextStyle(
              fontSize: 16,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: AppColors.green,
            ),
          ),
        FilledButton(onPressed: _save, child: Text(l.save)),
        if (widget.card != null)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.warnText),
            onPressed: () => Navigator.of(context)
                .pop(const FormResult<CreditCard>(null)),
            child: Text(l.delete),
          ),
      ],
    );
  }

  static const _hint =
      TextStyle(fontSize: 15, height: 1.4, color: AppColors.muted);
}
