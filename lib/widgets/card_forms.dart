import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/cards.dart';
import '../engine/day.dart';
import '../engine/ledger.dart';
import '../engine/money.dart';
import '../engine/planner.dart';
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
    this.left = const {},
  });

  /// Henüz kart yokken "kredi kartı" seçeneğinin değeri.
  static const newCard = 'new';

  final List<CreditCard> cards;

  /// Kartların kullanılabilir limiti; yazılmışsa adın yanında görünür.
  final Map<String, int> left;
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
        label: (p) {
          final name = payLabel(context.l10n, cards, p);
          final v = left[p];
          return v == null
              ? name
              : '$name · ${context.l10n.limitLeft(context.planMoney.format(v))}';
        },
        icon: payIcon,
        onPick: onPick,
      );
}

/// Seçilen kartın limiti bu tutara yetmiyorsa uyarı.
class LimitNote extends StatelessWidget {
  const LimitNote({super.key, required this.left, required this.amount});
  final int? left;
  final int? amount;

  @override
  Widget build(BuildContext context) {
    if (left == null || amount == null || amount! <= left!) {
      return const SizedBox.shrink();
    }
    return Text(
      context.l10n.limitShort,
      style: const TextStyle(
        fontSize: 15,
        height: 1.4,
        fontWeight: FontWeight.w700,
        color: AppColors.warnText,
      ),
    );
  }
}

bool limitShort(int? left, int? amount) =>
    left != null && amount != null && amount > left;

/// Neyle ödendi: hesap ve kartlar, kalan limitleriyle alt alta.
class PayRows extends StatelessWidget {
  const PayRows({
    super.key,
    required this.cards,
    required this.left,
    required this.selected,
    required this.onPick,
    this.amount,
  });

  final List<CreditCard> cards;
  final Map<String, int> left;
  final String? selected;
  final ValueChanged<String> onPick;
  final int? amount;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    Widget row(String id, bool first) {
      final on = id == selected;
      final v = left[id];
      final short = limitShort(v, amount);
      return Semantics(
        button: true,
        selected: on,
        child: InkWell(
          onTap: () => onPick(id),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 14),
            constraints: const BoxConstraints(minHeight: 56),
            decoration: BoxDecoration(
              border: first
                  ? null
                  : const Border(top: BorderSide(color: AppColors.line)),
            ),
            child: Row(
              spacing: 12,
              children: [
                Tile(
                    Look.of(payIcon(id),
                        id == Living.cash ? Look.green : Look.blue),
                    size: 36),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(payLabel(l, cards, id),
                          style: const TextStyle(
                              fontSize: 16.5, fontWeight: FontWeight.w700)),
                      if (v != null)
                        Text(
                          short
                              ? '${l.limitLeft(m.format(v))} · ${l.notEnough}'
                              : l.limitLeft(m.format(v)),
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight:
                                short ? FontWeight.w700 : FontWeight.w400,
                            color: short
                                ? AppColors.warnText
                                : AppColors.muted,
                          ),
                        ),
                    ],
                  ),
                ),
                Icon(
                  on
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: on ? AppColors.green : AppColors.border,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Panel(
      children: [
        row(Living.cash, true),
        for (final c in cards) row(c.id, false),
      ],
    );
  }
}

/// Limit yetmiyor: kaydettirmez, düzeltme yolu gösterir.
class LimitBlock extends StatelessWidget {
  const LimitBlock(this.card, {super.key});
  final CreditCard card;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      decoration: BoxDecoration(
        color: AppColors.warnCard,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.limitWrong,
            style: const TextStyle(
                fontSize: 16,
                height: 1.35,
                fontWeight: FontWeight.w600,
                color: AppColors.warnInk),
          ),
          TextButton(
            style: TextButton.styleFrom(
                foregroundColor: AppColors.warnInk, padding: EdgeInsets.zero),
            onPressed: () => fixLimit(context, card),
            child: Text(l.limitFix),
          ),
        ],
      ),
    );
  }
}

/// Bankada görünen kullanılabilir limit: tek rakam.
Future<void> fixLimit(BuildContext context, CreditCard card) async {
  final store = AppScope.read(context).store;
  if (card.limit == 0) return editCard(context, card: card);
  final before = store.data!;
  final amount = await showFormSheet<int>(
    context,
    _StatementSheet(
      card: card,
      money: context.money(before.currency),
      label: context.l10n.limitNow,
      most: card.limit,
    ),
  );
  if (amount == null) return;
  await store.setFree(card.id, amount);
  if (!context.mounted) return;
  showNote(context, context.l10n.addedToPlan,
      action: context.l10n.undo, onAction: () => store.restore(before));
}

/// Fatura ödendi: ne kadar ve neyle?
Future<void> payBill(BuildContext context, DueBill due, {int? amount}) async {
  final l = context.l10n;
  final store = AppScope.read(context).store;
  final before = store.data!;
  final real =
      before.bills.where((b) => b.id == due.bill.id).firstOrNull ?? due.bill;
  final result = await showFormSheet<(int, String, bool)>(
    context,
    _PaySheet(
      bill: real,
      amount: amount,
      day: due.date,
      money: context.money(before.currency),
      today: store.today,
      cards: CreditCard.isCardBill(due.bill) ? const [] : before.cards,
      selected: before.cardPaid(real)
          ? before.cards.any((c) => c.id == real.pay)
              ? real.pay
              : before.cards.length == 1
                  ? before.cards.single.id
                  : null
          : Living.cash,
    ),
  );
  if (result == null || !context.mounted) return;
  final (paid, pay, counted) = result;
  final card = before.cards.where((c) => c.id == pay).firstOrNull;
  await store.markPaid(due,
      amount: paid == real.amount && card == null ? null : paid,
      card: card?.id,
      counted: counted);
  if (!context.mounted) return;
  final text = context.money(before.currency).format(paid);
  showNote(
    context,
    card == null
        ? l.takenOff(text)
        : counted
            ? l.addedToPlan
            : l.paidOnCard(text, card.name),
    action: l.undo,
    onAction: () => store.restore(before),
  );
}

class _PaySheet extends StatefulWidget {
  const _PaySheet({
    required this.bill,
    required this.day,
    required this.money,
    required this.cards,
    required this.selected,
    required this.today,
    this.amount,
  });

  /// Yazılan gerçek tutar.
  final int? amount;
  final Day today;
  final Bill bill;
  final Day day;
  final Money money;
  final List<CreditCard> cards;
  final String? selected;

  @override
  State<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<_PaySheet> {
  late final _amount =
      TextEditingController(
          text: widget.money.toField(widget.amount ?? widget.bill.amount));
  late String? _pay = widget.selected;
  bool _tried = false;

  /// null: tarihten anlaşılan.
  bool? _counted;

  CreditCard? get _card =>
      widget.cards.where((c) => c.id == _pay).firstOrNull;

  /// Geçmiş ödeme, sonradan yazılan limitin içinde sayılır; erken ödenen için
  /// kullanıcı işaretler.
  bool get _asks => (_card?.limit ?? 0) > 0;
  bool get _isCounted =>
      _asks && (_counted ?? _card!.counts(widget.day, widget.today));

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  int? get _value {
    final v = widget.money.parse(_amount.text);
    return v != null && v > 0 ? v : null;
  }

  /// Limit yetmiyorsa kaydedilmez.
  bool get _short =>
      !_isCounted &&
      limitShort(AppScope.of(context).store.cardsLeft[_pay], _value);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Heading(
          context.pair(widget.bill.name, context.dates.short(widget.day)),
          size: 24,
        ),
        MoneyField(
          label: l.billAmount,
          controller: _amount,
          money: widget.money,
          error: _tried && _value == null ? l.errAmount : null,
          onChanged: (_) => setState(() {}),
        ),
        if (widget.cards.isNotEmpty) ...[
          Text(
            l.payWithTitle,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: _tried && _pay == null ? AppColors.warnText : null,
            ),
          ),
          PayRows(
            cards: widget.cards,
            left: AppScope.of(context).store.cardsLeft,
            selected: _pay,
            amount: _value,
            onPick: (p) => setState(() {
              _pay = p;
              _counted = null;
            }),
          ),
          if (_asks)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.limitCounted,
                  style: const TextStyle(
                      fontSize: 16, height: 1.3, fontWeight: FontWeight.w600)),
              value: _isCounted,
              onChanged: (v) => setState(() => _counted = v),
            ),
          if (_short) LimitBlock(_card!),
        ],
        FilledButton(
          onPressed: () {
            setState(() => _tried = true);
            final v = _value;
            final pay = _pay;
            if (v == null || pay == null || _short) return;
            Navigator.of(context).pop((v, pay, _isCounted));
          },
          child: Text(l.markPaid),
        ),
      ],
    );
  }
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
      left: card == null ? null : store.leftOn(card),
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
  const _StatementSheet(
      {required this.card, required this.money, this.label, this.most});

  /// null: ekstre tutarı.
  final String? label;
  final int? most;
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
    return v != null && v >= 0 && v <= (widget.most ?? v) ? v : null;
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
          label: widget.label ?? l.cardStatement,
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
    this.left,
  });

  /// Şu an kullanılabilir limit.
  final int? left;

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
  late final _limit = TextEditingController(
    text: (widget.card?.limit ?? 0) == 0
        ? ''
        : widget.money.toField(widget.card!.limit),
  );
  late final _free = TextEditingController(
    text: widget.left == null ? '' : widget.money.toField(widget.left!),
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
    for (final c in [_name, _statement, _part, _rate, _limit, _free]) {
      c.dispose();
    }
    super.dispose();
  }

  int get _close => _closeDays ?? defaultCloseDays(widget.currency);

  int? get _statementValue {
    final v = widget.money.parse(_statement.text);
    return v != null && v >= 0 ? v : null;
  }

  /// Boş: limit izlenmez. null: okunamadı.
  int? get _limitValue {
    if (_limit.text.trim().isEmpty) return 0;
    final v = widget.money.parse(_limit.text);
    return v != null && v > 0 ? v : null;
  }

  /// Boşsa ekstre borcu düşülmüş limit.
  int? get _freeValue {
    final limit = _limitValue;
    if (limit == null) return null;
    if (limit == 0) return 0;
    if (_free.text.trim().isEmpty) return limit - (_statementValue ?? 0);
    final v = widget.money.parse(_free.text);
    return v != null && v <= limit ? v : null;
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
    final limit = _limitValue;
    final free = _freeValue;
    if (limit == null || free == null) return null;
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
      limit: limit,
      free: free,
      // Rakama dokunulmadıysa eski gün geçerli kalır.
      limitAt: limit == 0
          ? null
          : old != null && old.limit > 0 && free == widget.left
              ? old.limitAt
              : widget.today,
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
        MoneyField(
          label: l.cardLimit,
          controller: _limit,
          money: m,
          error: _limitValue == null ? l.errAmount : null,
          onChanged: (_) => setState(() {}),
        ),
        if ((_limitValue ?? 0) > 0)
          MoneyField(
            label: l.cardFree,
            controller: _free,
            money: m,
            error: _freeValue == null ? l.errAmount : null,
            onChanged: (_) => setState(() {}),
          ),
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
