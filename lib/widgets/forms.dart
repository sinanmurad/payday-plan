import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/advisor.dart';
import '../engine/cards.dart';
import '../engine/day.dart';
import '../engine/ledger.dart';
import '../engine/money.dart';
import '../engine/planner.dart';
import '../engine/quick.dart';
import '../engine/recurrence.dart';
import '../screens/setup_screen.dart' show pickDay;
import '../services/plan_store.dart';
import '../theme.dart';
import 'balance_form.dart';
import 'card_forms.dart';
import 'common.dart';
import 'labels.dart';

String newId() => DateTime.now().microsecondsSinceEpoch.toString();

/// Kaydet ya da sil; ikisi de değilse sayfa kapanmıştır.
class FormResult<T> {
  const FormResult(this.value);

  /// null: silindi.
  final T? value;
}

/// Tek seferlik: günlük gider olmaz, harcama olarak yazılır.
class Once extends FormResult<Living> {
  const Once(super.value, {this.inside = false});

  /// Günlük giderin içinden; yoksa serbest paradan düşer.
  final bool inside;
}

/// "Kaçtan kaça": her kayıttan sonra güvenle harcanan tutarın değişimi.
String withChange(BuildContext context, String lead, PlanData before) {
  final store = AppScope.read(context).store;
  final now = store.plan;
  if (now == null || store.data!.currency != before.currency) return lead;
  final was = Plan.build(before.inputAt(store.today), store.today);
  final m = context.planMoney;
  final a = m.formatFloor(was.safeToSpend), b = m.formatFloor(now.safeToSpend);
  if (a == b) return lead;
  final arrow = Directionality.of(context) == TextDirection.rtl ? '←' : '→';
  return '$lead\n${context.l10n.safeRow}: $a $arrow $b';
}

/// Aynı türde bir günlük gider varsa: bu ondan ayrı mı, onun içinden mi?
/// Baştan "ayrı" seçilidir.
class InsideChoice extends StatelessWidget {
  const InsideChoice(this.plan, this.inside, this.onPick, {super.key});
  final Living plan;
  final bool inside;
  final ValueChanged<bool> onPick;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Choices<bool>(
          options: const [false, true],
          selected: inside,
          label: (x) => x ? l.spendInside(livingName(l, plan)) : l.spendExtra,
          onPick: onPick,
        ),
        if (inside)
          Text(l.fromLiving,
              style: const TextStyle(
                  fontSize: 15, height: 1.35, color: AppColors.muted)),
      ],
    );
  }
}

Widget _delete(BuildContext context, VoidCallback onTap) => TextButton(
      style: TextButton.styleFrom(foregroundColor: AppColors.warnText),
      onPressed: onTap,
      child: Text(context.l10n.delete),
    );

class NameField extends StatelessWidget {
  const NameField({
    super.key,
    required this.controller,
    required this.hint,
    this.error,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final String? error;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Labeled(
        label: context.l10n.billName,
        child: TextField(
          controller: controller,
          maxLength: 30,
          textCapitalization: TextCapitalization.sentences,
          onChanged: onChanged,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            counterText: '',
            hintText: hint,
            errorText: error,
          ),
        ),
      );
}

/// Yan yana seçenekler.
class Choices<T> extends StatelessWidget {
  const Choices({
    super.key,
    required this.options,
    required this.selected,
    required this.label,
    required this.onPick,
    this.icon,
  });

  final List<T> options;
  final T? selected;
  final String Function(T) label;
  final ValueChanged<T> onPick;
  final IconData Function(T)? icon;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        children: [
          for (final o in options)
            ChoiceChip(
              avatar: icon == null ? null : Icon(icon!(o), size: 18),
              showCheckmark: false,
              label: Text(label(o)),
              selected: o == selected,
              onSelected: (_) => onPick(o),
            ),
        ],
      );
}

const spendCats = [
  Cat.food, Cat.transport, Cat.eatingOut, Cat.smoking, Cat.kids, Cat.health, //
  Cat.home, Cat.clothes, Cat.fun, Cat.subs, Cat.other,
];

// ---------------------------------------------------------- Günlük gider

/// Adından her gün para verilen bir şey olduğu anlaşılıyorsa türü.
Cat? dailyCat(BuildContext context, String name) {
  final l = context.l10n;
  final cat = readSpend(
    name,
    money: Money('USD', context.lang),
    names: {for (final c in spendCats) c: catLabel(l, c)},
  ).cat;
  return const {Cat.food, Cat.transport, Cat.eatingOut, Cat.smoking}
          .contains(cat)
      ? cat
      : null;
}

/// Diğer gelir geldi: tutarı sorup bakiyeye ekler.
Future<void> receiveIncome(BuildContext context, DueBill x) async {
  final store = AppScope.read(context).store;
  final before = store.data!;
  final money = context.money(before.currency);
  final amount = await showFormSheet<int>(
      context, _ReceiveSheet(due: x, money: money));
  if (amount == null) return;
  await store.receive(x, amount);
  if (!context.mounted) return;
  showNote(context, context.l10n.addedToPlan,
      action: context.l10n.undo, onAction: () => store.restore(before));
}

class _ReceiveSheet extends StatefulWidget {
  const _ReceiveSheet({required this.due, required this.money});
  final DueBill due;
  final Money money;

  @override
  State<_ReceiveSheet> createState() => _ReceiveSheetState();
}

class _ReceiveSheetState extends State<_ReceiveSheet> {
  late final _amount = TextEditingController(
      text: widget.money.toField(widget.due.bill.amount));

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final v = widget.money.parse(_amount.text);
    final ok = v != null && v > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Heading(
          context.pair(
              widget.due.bill.name, context.dates.short(widget.due.date)),
          size: 24,
        ),
        MoneyField(
          label: l.billAmount,
          controller: _amount,
          money: widget.money,
          error: ok ? null : l.errAmount,
          onChanged: (_) => setState(() {}),
        ),
        FilledButton(
          onPressed: ok ? () => Navigator.of(context).pop(v) : null,
          child: Text(l.incomeYes),
        ),
      ],
    );
  }
}

/// Bir maaşın tutarı: yalnızca o maaş ya da o günden sonra hep (zam).
Future<void> editPay(BuildContext context, Day key, Day day) async {
  final store = AppScope.read(context).store;
  final before = store.data!;
  final result = await showFormSheet<(int, bool)>(
    context,
    _PayAmountSheet(
      day: day,
      amount: store.plan!.input.payFor(key),
      money: context.money(before.currency),
    ),
  );
  if (result == null) return;
  await store.setPay(key, result.$1, onward: result.$2);
  if (!context.mounted) return;
  showNote(context, context.l10n.addedToPlan,
      action: context.l10n.undo, onAction: () => store.restore(before));
}

class _PayAmountSheet extends StatefulWidget {
  const _PayAmountSheet({
    required this.day,
    required this.amount,
    required this.money,
  });

  final Day day;
  final int amount;
  final Money money;

  @override
  State<_PayAmountSheet> createState() => _PayAmountSheetState();
}

class _PayAmountSheetState extends State<_PayAmountSheet> {
  late final _amount =
      TextEditingController(text: widget.money.toField(widget.amount));
  bool _onward = false;
  bool _tried = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final v = widget.money.parse(_amount.text);
    final ok = v != null && v > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Heading(context.dates.long(widget.day), size: 24),
        MoneyField(
          label: l.receivedLabel,
          controller: _amount,
          money: widget.money,
          autofocus: true,
          error: _tried && !ok ? l.errAmount : null,
          onChanged: (_) => setState(() {}),
        ),
        Choices<bool>(
          options: const [false, true],
          selected: _onward,
          label: (x) => x ? l.payOnward : l.payOnce,
          onPick: (x) => setState(() => _onward = x),
        ),
        FilledButton(
          onPressed: () {
            setState(() => _tried = true);
            if (ok) Navigator.of(context).pop((v, _onward));
          },
          child: Text(l.save),
        ),
      ],
    );
  }
}

/// Tek bir gideri, kurulum ekranına dönmeden değiştirir.
Future<void> editLiving(BuildContext context, Living item) async {
  final store = AppScope.read(context).store;
  final result = await showFormSheet<FormResult<Living>>(
    context,
    LivingSheet(
      money: context.money(store.data!.currency),
      item: item,
      cards: store.data!.cards,
      once: true,
    ),
  );
  if (result == null) return;
  final value = result.value;
  if (result is Once) {
    // Yanlışlıkla her güne yazılmış: günlük gider silinir, harcama kalır.
    final before = store.data!;
    await store.removeLiving(item.id);
    if (context.mounted) {
      await recordSpend(context, value!, before: before, inside: result.inside);
    }
    return;
  }
  final before = store.data!;
  await (value == null
      ? store.removeLiving(item.id)
      : store.saveLiving(value));
  if (!context.mounted) return;
  final l = context.l10n;
  showNote(
    context,
    withChange(
        context, value == null ? l.removedNote : l.addedToPlan, before),
    action: l.undo,
    onAction: () => store.restore(before),
  );
}

/// [x] tek seferlik harcama olarak yazılır; [old] verilirse o düzeltilir.
/// Kartın limiti yetmezse hiçbir şey değişmez ve false döner.
Future<bool> recordSpend(BuildContext context, Living x,
    {Spend? old,
    PlanData? before,
    bool quiet = false,
    bool inside = false}) async {
  final l = context.l10n;
  final m = context.planMoney;
  final dates = context.dates;
  final store = AppScope.read(context).store;
  before ??= store.data!;
  final pay = store.data!.onCard(x.pay) ? x.pay : null;
  // Aynı karttaysa eski tutarın yeri zaten ayrılmış.
  int? left() => store.cardsLeft[pay] == null
      ? null
      : store.cardsLeft[pay]! +
          (old != null && old.card == pay && !old.counted ? old.amount : 0);
  if (limitShort(left(), x.amount)) {
    await fixLimit(context, store.data!.cards.firstWhere((c) => c.id == pay));
    if (limitShort(left(), x.amount)) {
      await store.restore(before);
      return false;
    }
  }
  final note = x.name.isEmpty ? null : x.name;
  final d = store.data!;
  await (old == null
      ? store.spend(
          x.amount,
          essentials: inside && store.planFor(x.cat, pay) != null,
          cat: x.cat,
          card: pay,
          note: note,
        )
      : store.editSpend(old,
          amount: x.amount,
          cat: x.cat,
          card: pay,
          note: note,
          inside: inside));
  if (quiet || !context.mounted) return true;
  final due = d.cards.where((c) => c.id == pay).firstOrNull?.dueFor(store.today);
  showNote(
    context,
    withChange(
        context,
        due == null
            ? l.takenOff(m.format(x.amount))
            : l.onCard(m.format(x.amount), dates.short(due)),
        before),
    action: l.undo,
    onAction: () => store.restore(before!),
  );
  return true;
}

/// Yazılmış bir harcamayı değiştirir ya da siler.
Future<void> editSpend(BuildContext context, Spend s) async {
  final l = context.l10n;
  final store = AppScope.read(context).store;
  final before = store.data!;
  final result = await showFormSheet<FormResult<Living>>(
    context,
    LivingSheet(
      money: context.money(before.currency),
      spend: s,
      cards: before.cards,
      once: true,
    ),
  );
  if (result == null || !context.mounted) return;
  final value = result.value;
  if (value == null) {
    await store.removeSpend(s);
    if (!context.mounted) return;
    showNote(context, l.removedNote,
        action: l.undo, onAction: () => store.restore(before));
  } else if (result is Once) {
    await recordSpend(context, value, old: s, inside: result.inside);
  } else {
    // Artık düzenli: bugün yazılan da yerinde kalır.
    await store.saveLiving(value);
  }
}

class LivingSheet extends StatefulWidget {
  const LivingSheet({
    super.key,
    required this.money,
    this.item,
    this.cat = Cat.other,
    this.cards = const [],
    this.pay,
    this.name,
    this.amount,
    this.every,
    this.once = false,
    this.spend,
  });

  /// "Tek sefer" de seçilebilir; yeni giderde baştan seçilidir.
  final bool once;

  /// Düzeltilen harcama.
  final Spend? spend;

  /// Yeni gider için bilinenler.
  final String? name;
  final int? amount;
  final Every? every;
  final List<CreditCard> cards;

  /// Yeni gider için öneri: öbür giderlerle aynı.
  final String? pay;
  final Money money;
  final Living? item;
  final Cat cat;

  @override
  State<LivingSheet> createState() => _LivingSheetState();
}

class _LivingSheetState extends State<LivingSheet> {
  late final _name =
      TextEditingController(text: widget.item?.name ?? widget.spend?.note ?? widget.name ?? '');
  late final _amount = TextEditingController(
    text: switch (
        widget.item?.amount ?? widget.spend?.amount ?? widget.amount) {
      null => '',
      final int v => widget.money.toField(v),
    },
  );
  late Cat _cat = widget.item?.cat ?? widget.spend?.cat ?? widget.cat;
  late String? _pay = widget.spend != null
      ? widget.spend!.card ?? Living.cash
      : widget.item == null
          ? widget.pay
          : widget.item!.pay;

  /// Tür elle seçilmediyse yazılan addan anlaşılır: "kahve", "benzin".
  late bool _catPicked = widget.item != null || widget.spend != null;
  void _named(String name) => setState(() {
        if (_catPicked) return;
        final l = context.l10n;
        final found = readSpend(
          name,
          money: Money('USD', context.lang),
          learned: AppScope.read(context).store.data?.words ?? const {},
          names: {for (final c in spendCats) c: catLabel(l, c)},
        ).cat;
        if (found != null) _cat = found;
      });

  /// null: tek sefer.
  late Every? _every = widget.item?.every ??
      widget.every ??
      (widget.once
          ? null
          : switch (widget.cat) {
              Cat.food => Every.week,
              Cat.subs => Every.month,
              _ => Every.day,
            });
  bool _tried = false;

  /// Harcama, aynı türdeki günlük giderin içinden mi?
  late bool _inside = widget.spend?.living ?? false;

  /// "Bugün farklı tuttu".
  final _day = TextEditingController();
  bool _dayOpen = false;
  bool _filled = false;

  Day get _todayIs => AppScope.read(context).store.today;

  /// Yalnızca hesaptan ödenen, her günkü gider için.
  bool get _canDay =>
      widget.item != null &&
      AppScope.read(context).store.data != null &&
      _every == Every.day &&
      !(widget.item!.since != null && widget.item!.since! > _todayIs) &&
      !(AppScope.read(context).store.data?.onCard(_pay) ?? false);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled || widget.item == null) return;
    _filled = true;
    final v = widget.item!.actual[_todayIs];
    if (v == null) return;
    _dayOpen = true;
    _day.text = v == 0 ? '0' : widget.money.toField(v);
  }

  /// Tek sefer yazılırken aynı türdeki günlük gider.
  Living? get _plan {
    final store = AppScope.read(context).store;
    if (_every != null || store.data == null) return null;
    final x = store.planFor(_cat, store.data!.onCard(_pay) ? _pay : null);
    return x?.id == widget.item?.id ? null : x;
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _day.dispose();
    super.dispose();
  }

  int? get _value {
    final v = widget.money.parse(_amount.text);
    return v != null && v > 0 ? v : null;
  }

  void _save() {
    setState(() => _tried = true);
    final amount = _value;
    if (amount == null) return;
    var value = Living(
      id: widget.item?.id ?? newId(),
      name: _name.text.trim(),
      cat: _cat,
      amount: amount,
      every: _every ?? Every.day,
      pay: _pay,
      since: widget.item?.since,
      actual: widget.item?.actual ?? const {},
    );
    if (_canDay && _dayOpen) {
      final v = widget.money.parse(_day.text);
      value = value.onDay(_todayIs, v == null || v < 0 ? amount : v);
    }
    Navigator.of(context).pop(_every == null
        ? Once(value, inside: _inside && _plan != null)
        : FormResult(value));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Heading(
          switch ((widget.item, widget.spend)) {
            (final Living x, _) => livingName(l, x),
            (_, final Spend s) => context.pair(
                s.note ?? catLabel(l, s.cat), context.dates.short(s.day)),
            _ => l.addCost,
          },
          size: 24,
        ),
        MoneyField(
          label: l.billAmount,
          controller: _amount,
          money: widget.money,
          autofocus: widget.item == null &&
              widget.spend == null &&
              widget.amount == null,
          error: _tried && _value == null ? l.errAmount : null,
          onChanged: (_) => setState(() {}),
        ),
        Choices<Every?>(
          options: [if (widget.once) null, ...Every.values],
          selected: _every,
          label: (e) => e == null ? l.everyOnce : everyLabel(l, e),
          onPick: (e) => setState(() => _every = e),
        ),
        if (_every == null && widget.spend == null)
          Text(l.onceHint,
              style: const TextStyle(
                  fontSize: 15, height: 1.4, color: AppColors.muted)),
        if (_canDay)
          _dayOpen
              ? MoneyField(
                  label: l.todayOnly,
                  controller: _day,
                  money: widget.money,
                  onChanged: (_) => setState(() {}),
                )
              : OutlinedButton.icon(
                  onPressed: () => setState(() => _dayOpen = true),
                  icon: const Icon(Icons.today_rounded),
                  label: Text(l.todayDiff, textAlign: TextAlign.center),
                ),
        if (widget.cards.isNotEmpty)
          PayChoice(
            cards: widget.cards,
            selected: _pay,
            onPick: (p) => setState(() => _pay = p),
          ),
        if (_plan case final Living x)
          InsideChoice(x, _inside, (v) => setState(() => _inside = v)),
        Choices<Cat>(
          options: spendCats,
          selected: _cat,
          label: (c) => catLabel(l, c),
          icon: catIcon,
          onPick: (c) => setState(() {
            _cat = c;
            _catPicked = true;
          }),
        ),
        NameField(
          controller: _name,
          hint: catLabel(l, _cat),
          onChanged: _named,
        ),
        FilledButton(onPressed: _save, child: Text(l.save)),
        if (widget.item != null || widget.spend != null)
          _delete(context,
              () => Navigator.of(context).pop(const FormResult<Living>(null))),
      ],
    );
  }
}

// ---------------------------------------------------------------- Borç

Future<void> editDebt(BuildContext context, {Debt? debt, String? name}) async {
  final store = AppScope.read(context).store;
  final result = await showFormSheet<FormResult<Debt>>(
    context,
    DebtSheet(
      money: context.money(store.data!.currency),
      today: store.today,
      debt: debt,
      name: name,
    ),
  );
  if (result == null) return;
  final value = result.value;
  if (value != null) {
    await store.saveDebt(value);
  } else if (debt != null) {
    await store.removeDebt(debt.id);
  }
}

class DebtSheet extends StatefulWidget {
  const DebtSheet({
    super.key,
    required this.money,
    required this.today,
    this.debt,
    this.name,
  });

  final Money money;
  final Day today;
  final Debt? debt;
  final String? name;

  @override
  State<DebtSheet> createState() => _DebtSheetState();
}

class _DebtSheetState extends State<DebtSheet> {
  late final _name =
      TextEditingController(text: widget.debt?.name ?? widget.name ?? '');
  late final _owed = TextEditingController(
    text: widget.debt == null ? '' : widget.money.toField(widget.debt!.owed),
  );
  late final _payment = TextEditingController(
    text: widget.debt == null ? '' : widget.money.toField(widget.debt!.payment),
  );
  late final _rate = TextEditingController(
    text: widget.debt == null || widget.debt!.rateBps == 0
        ? ''
        : Money('USD', context.lang).toField(widget.debt!.rateBps),
  );
  late Day? _date =
      widget.debt?.due.firstAfter(widget.today.addDays(-1));
  late final Day? _original = _date;
  bool _tried = false;

  @override
  void dispose() {
    for (final c in [_name, _owed, _payment, _rate]) {
      c.dispose();
    }
    super.dispose();
  }

  int? _positive(TextEditingController c) {
    final v = widget.money.parse(c.text);
    return v != null && v > 0 ? v : null;
  }

  /// Yüzde, iki basamaklı bir tutar gibi okunur: 24,5 → 2450.
  int? get _rateBps {
    if (_rate.text.trim().isEmpty) return 0;
    final v = Money('USD', context.lang).parse(_rate.text);
    return v != null && v >= 0 && v <= 100000 ? v : null;
  }

  Debt? get _value {
    final owed = _positive(_owed);
    final payment = _positive(_payment);
    final rate = _rateBps;
    final date = _date;
    if (owed == null || payment == null || rate == null || date == null) {
      return null;
    }
    return Debt(
      id: widget.debt?.id ?? newId(),
      name: _name.text.trim(),
      owed: owed,
      asOf: widget.today,
      payment: payment,
      due: widget.debt != null && date == _original
          ? widget.debt!.due
          : Recurrence(Repeat.monthly, date),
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
    final end = value?.payoff();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Heading(widget.debt == null ? l.addDebt : l.changeDebt, size: 24),
        NameField(
          controller: _name,
          hint: l.debtCard,
          error: _tried && _name.text.trim().isEmpty ? l.errName : null,
          onChanged: (_) => setState(() {}),
        ),
        MoneyField(
          label: l.owedLabel,
          controller: _owed,
          money: m,
          error: _tried && _positive(_owed) == null ? l.errAmount : null,
          onChanged: (_) => setState(() {}),
        ),
        MoneyField(
          label: l.paymentLabel,
          controller: _payment,
          money: m,
          error: _tried && _positive(_payment) == null ? l.errAmount : null,
          onChanged: (_) => setState(() {}),
        ),
        Labeled(
          label: l.rateLabel,
          child: TextField(
            controller: _rate,
            maxLength: 6,
            textDirection: TextDirection.ltr,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onTapOutside: (_) =>
                FocusManager.instance.primaryFocus?.unfocus(),
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            decoration: InputDecoration(
              counterText: '',
              errorText: _rateBps == null ? l.errAmount : null,
            ),
          ),
        ),
        PickerField(
          label: l.billDue,
          value: _date == null ? l.pickDate : context.dates.long(_date!),
          placeholder: _date == null,
          error: _tried && _date == null ? l.errDate : null,
          onTap: () async {
            final d =
                await pickDay(context, initial: _date, first: widget.today);
            if (d != null && mounted) setState(() => _date = d);
          },
        ),
        if (value != null)
          Text(
            end!.end == null
                ? l.tipGrowsBody(m.format(
                    ((value.monthlyInterest * 11 ~/ 10) ~/ m.unit + 1) *
                        m.unit))
                : l.debtEnds(context.dates.month(end.end!)),
            style: TextStyle(
              fontSize: 16,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: end.end == null ? AppColors.warnText : AppColors.green,
            ),
          ),
        FilledButton(onPressed: _save, child: Text(l.save)),
        if (widget.debt != null)
          _delete(context,
              () => Navigator.of(context).pop(const FormResult<Debt>(null))),
      ],
    );
  }
}

// ------------------------------------------------------------- Birikim

Future<void> editGoal(BuildContext context, {Goal? goal}) async {
  final store = AppScope.read(context).store;
  final result = await showFormSheet<FormResult<Goal>>(
    context,
    GoalSheet(
      money: context.money(store.data!.currency),
      suggest: suggestPerPay(store.plan!),
      goal: goal,
    ),
  );
  if (result == null) return;
  final value = result.value;
  if (value != null) {
    await store.saveGoal(value);
  } else if (goal != null) {
    await store.removeGoal(goal.id);
  }
}

class GoalSheet extends StatefulWidget {
  const GoalSheet({
    super.key,
    required this.money,
    required this.suggest,
    this.goal,
  });

  final Money money;
  final int suggest;
  final Goal? goal;

  @override
  State<GoalSheet> createState() => _GoalSheetState();
}

class _GoalSheetState extends State<GoalSheet> {
  late final _name = TextEditingController(text: widget.goal?.name ?? '');
  late final _target = TextEditingController(
    text: widget.goal == null || widget.goal!.target < widget.money.unit
        ? ''
        : widget.money.toField(widget.goal!.target),
  );
  late final _saved = TextEditingController(
    text: widget.goal == null || widget.goal!.saved == 0
        ? ''
        : widget.money.toField(widget.goal!.saved),
  );
  late final _perPay = TextEditingController(
    text: switch (widget.goal?.perPay ?? widget.suggest) {
      0 => '',
      final v => widget.money.toField(v),
    },
  );
  late bool _inAccount = widget.goal?.inAccount ?? true;
  bool _tried = false;

  @override
  void dispose() {
    for (final c in [_name, _target, _saved, _perPay]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _named => !(widget.goal?.isCushion ?? false);

  int? _read(TextEditingController c, {bool zero = false}) {
    if (zero && c.text.trim().isEmpty) return 0;
    final v = widget.money.parse(c.text);
    return v != null && (v > 0 || (zero && v == 0)) ? v : null;
  }

  void _save() {
    setState(() => _tried = true);
    final target = _read(_target);
    final saved = _read(_saved, zero: true);
    final perPay = _read(_perPay, zero: true);
    final name = _name.text.trim();
    if (target == null || saved == null || perPay == null) return;
    if (_named && name.isEmpty) return;
    Navigator.of(context).pop(FormResult(Goal(
      id: widget.goal?.id ?? newId(),
      name: name,
      target: target,
      saved: saved,
      perPay: perPay,
      inAccount: _inAccount,
      // Hedefi elle değiştiren kendi hedefini koymuş olur.
      auto: widget.goal != null &&
          widget.goal!.auto &&
          widget.goal!.target == target,
    )));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = widget.money;
    String? err(int? v) => _tried && v == null ? l.errAmount : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Heading(
          widget.goal == null ? l.addGoal : goalName(l, widget.goal!),
          size: 24,
        ),
        if (_named)
          NameField(
            controller: _name,
            hint: l.goalHint,
            error: _tried && _name.text.trim().isEmpty ? l.errName : null,
            onChanged: (_) => setState(() {}),
          ),
        MoneyField(
          label: l.goalTarget,
          controller: _target,
          money: m,
          error: err(_read(_target)),
          onChanged: (_) => setState(() {}),
        ),
        MoneyField(
          label: l.goalSaved,
          controller: _saved,
          money: m,
          error: err(_read(_saved, zero: true)),
          onChanged: (_) => setState(() {}),
        ),
        MoneyField(
          label: l.goalPerPay,
          controller: _perPay,
          money: m,
          error: err(_read(_perPay, zero: true)),
          onChanged: (_) => setState(() {}),
        ),
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: SwitchListTile(
            value: _inAccount,
            onChanged: (on) => setState(() => _inAccount = on),
            title: Text(l.goalSame),
            subtitle: Text(l.goalSameHint),
          ),
        ),
        FilledButton(onPressed: _save, child: Text(l.save)),
        if (widget.goal != null)
          _delete(context,
              () => Navigator.of(context).pop(const FormResult<Goal>(null))),
      ],
    );
  }
}

// ------------------------------------------------------ Bakiye kontrolü

/// Tek rakam: aradaki harcamayı uygulama bulur ve sonucu söyler.
Future<void> checkBalance(BuildContext context, {int? typed}) async {
  final scope = AppScope.read(context);
  final store = scope.store;
  final plan = store.plan!;
  final money = context.money(store.data!.currency);
  final l = context.l10n;
  final (int, bool)? done = await showFormSheet<(int, bool)>(
    context,
    Builder(
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Heading(l.checkTitle, size: 24),
          BalanceForm(
            initial: typed ?? plan.inAccount,
            typed: typed != null,
            bills: plan.upcomingBills,
            money: money,
            hint: l.checkHint,
            button: l.save,
            autofocus: true,
            askPaidEarly: plan.daysLeft <= 7,
            expectedPay: plan.daysLeft <= 7
                ? plan.input.payFor(plan.input.nextPay)
                : null,
            incomes: store.incomesDue,
            onSave: (v, paid, early, got, arrived) {
              if (early) {
                store.confirmPayday(v, 
                    alreadyPaid: paid, received: got, arrived: arrived);
              } else {
                store.setBalance(v, alreadyPaid: paid, arrived: arrived);
              }
              Navigator.of(sheet).pop((v, early));
            },
          ),
        ],
      ),
    ),
  );
  if (done == null || done.$2 || !context.mounted) return;
  final data = store.data;
  if (data == null) return;
  final diff = data.lastDiff;
  final amount = money.format(diff.abs() ~/ money.unit * money.unit);
  showNote(
    context,
    diff.abs() < money.unit
        ? l.checkSame
        : diff > 0
            ? l.checkLess(amount)
            : l.checkMore(amount),
  );
}
