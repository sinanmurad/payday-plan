import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../app_scope.dart';
import '../engine/command.dart';
import '../engine/ledger.dart';
import '../engine/quick.dart';
import '../screens/ask_screen.dart';
import '../services/plan_store.dart';
import '../theme.dart';
import 'card_forms.dart';
import 'command_rows.dart';
import 'common.dart';
import 'forms.dart';
import 'labels.dart';

/// Harcama yazma: yazıyla, sesle (klavye mikrofonu) ya da tuşlarla.
class SpendSheet extends StatefulWidget {
  const SpendSheet({super.key, required this.host});

  /// Bu sayfa kapandıktan sonra açılacak formların bağlamı.
  final BuildContext host;

  @override
  State<SpendSheet> createState() => _SpendSheetState();
}

class _SpendSheetState extends State<SpendSheet> {
  final _amount = TextEditingController();

  /// null: yazıdan anlaşılan.
  Cat? _pickedCat;

  /// null: bu türün planda yazan ödeme biçimi.
  String? _picked;
  bool _tried = false;

  /// Öneriler çıktı ama kullanıcı harcama olarak yazmak istedi.
  bool _asSpend = false;

  List<Command> get _commands => _asSpend
      ? const []
      : commandsFor(context, _amount.text);

  /// Soru işareti var ya da yazı harcamaya da işe de benzemiyor.
  bool get _asks {
    final t = _amount.text.trim();
    return RegExp(r'[?？؟]').hasMatch(t) ||
        t.contains(RegExp(r'\p{L}', unicode: true)) &&
            _value == null &&
            _commands.isEmpty;
  }

  void _changed() => setState(() {
        if (_amount.text.trim().isEmpty) _asSpend = false;
      });

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Quick get _read {
    final l = context.l10n;
    final data = AppScope.read(context).store.data!;
    return readSpend(
      _amount.text,
      money: context.planMoney,
      cards: data.cards,
      learned: data.words,
      names: {for (final c in spendCats) c: catLabel(l, c)},
    );
  }

  int? get _value => _read.amount;
  Cat get _cat => _pickedCat ?? _read.cat ?? Cat.other;

  /// Aynı türde günlük gider var ve kişi "onun içinden" dedi.
  bool _in = false;
  Living? _plan(PlanData d) {
    final p = _pay(d);
    return AppScope.read(context)
        .store
        .planFor(_cat, p == Living.cash ? null : p);
  }
  bool _planned(PlanData d) => _in && _plan(d) != null;

  String _pay(PlanData d) {
    final p = _picked ??
        _read.card ??
        d.living.where((x) => x.cat == _cat).firstOrNull?.pay ??
        Living.cash;
    return d.onCard(p) ? p : Living.cash;
  }

  /// Kartın limiti yetmiyorsa kaydedilmez.
  bool get _short {
    final store = AppScope.read(context).store;
    return limitShort(store.cardsLeft[_pay(store.data!)], _value);
  }

  void _save() {
    if (_commands.isNotEmpty) return;
    setState(() => _tried = true);
    final read = _read;
    final value = read.amount;
    if (value == null || _short) return;
    final l = context.l10n;
    final m = context.planMoney;
    final store = AppScope.read(context).store;
    final before = store.data!;
    final pay = _pay(before);
    final card = before.cards.where((c) => c.id == pay).firstOrNull;
    final day = card?.dueFor(store.today);
    store.spend(value,
        essentials: _planned(before),
        cat: _cat,
        card: card?.id,
        note: read.note,
        word: read.word);
    // Alt sayfa kapandıktan sonra mesaj ana ekranda görünür.
    showNote(
      context,
      withChange(
          context,
          day == null
              ? l.takenOff(m.format(value))
              : l.onCard(m.format(value), context.dates.short(day)),
          before),
      action: l.undo,
      onAction: () => store.restore(before),
    );
    Navigator.of(context).pop();
  }

  void _key(String k) {
    typeKey(_amount, k);
    _changed();
  }

  void _beforeTyping() {
    if (RegExp(r'\d$').hasMatch(_amount.text)) _key(' ');
  }

  /// Bu sayfayı kapatıp başka bir formu açar.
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
    final value = _value;
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final commands = _commands;
    final empty = _amount.text.trim().isEmpty;
    // Yalnız soruysa harcama alanı çizilmez.
    final asks = _asks && store.economistOn != false;
    final only = asks && value == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Semantics(
          label: l.spendTitle,
          child: TextField(
            controller: _amount,
            maxLength: 120,
            onTap: _beforeTyping,
            onChanged: (_) => _changed(),
            onSubmitted: (_) => _save(),
            textInputAction: TextInputAction.done,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              counterText: '',
              hintText: l.spendHint,
              suffixIcon: const Icon(Icons.keyboard_alt_outlined,
                  color: AppColors.green),
              errorText: _tried && value == null ? l.errAmount : null,
            ),
          ),
        ),
        if (asks)
          Panel(children: [
            LookRow(
              first: true,
              look: Look.of(Icons.forum_rounded, Look.yellow),
              title: l.ecoTitle,
              below: _amount.text.trim(),
              amount: '',
              onTap: () {
                final q = _amount.text;
                _go((host) => Navigator.of(host).push(MaterialPageRoute<void>(
                    builder: (_) => AskScreen(initial: q))));
              },
            ),
          ]),
        if (empty) ...[
          Text(
            l.spendTalk,
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 15, height: 1.35, color: AppColors.muted),
          ),
          _Doors([
            (Icons.receipt_long_rounded, Look.violet, l.addBill, addBill),
            (Icons.credit_card_rounded, Look.blue, l.addCard, editCard),
            (Icons.account_balance_rounded, Look.pink, l.addDebt, editDebt),
            (Icons.shopping_basket_rounded, Look.green, l.addCost, addLiving),
            (Icons.savings_rounded, Look.yellow, l.addGoal, editGoal),
            (Icons.sync_rounded, Look.grey, l.checkBalance, checkBalance),
          ], _go),
        ] else if (commands.isNotEmpty) ...[
          CommandRows(commands, onDone: _go),
          if (value != null)
            OutlinedButton(
              onPressed: () => setState(() => _asSpend = true),
              child: Text(l.cmdSpend, textAlign: TextAlign.center),
            ),
        ] else if (!only) ...[
        Column(
          children: [
            Tile(catLook(_cat), size: 52),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                m.format(value ?? 0),
                textScaler: TextScaler.noScaling,
                style: display(54,
                    color: value == null ? AppColors.border : AppColors.ink),
              ),
            ),
            Text(
              value == null
                  ? l.errAmount
                  : context.pair(
                          catLabel(l, _cat), payLabel(l, data.cards, _pay(data))),
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 15, height: 1.35, color: AppColors.muted),
            ),
          ],
        ),
        _Strip(children: [
          // Yazıdan anlaşılan tür başta.
          for (final c in [
            ?_read.cat,
            for (final c in spendCats)
              if (c != _read.cat) c,
          ])
            PickPill(
              icon: catIcon(c),
              label: catLabel(l, c),
              on: c == _cat,
              onTap: () => setState(() => _pickedCat = c),
            ),
        ]),
        if (data.cards.isNotEmpty)
          _Strip(children: [
            for (final p in [Living.cash, for (final c in data.cards) c.id])
              PickPill(
                icon: payIcon(p),
                label: payLabel(l, data.cards, p),
                on: p == _pay(data),
                onTap: () => setState(() => _picked = p),
              ),
          ]),
        if (value != null)
          if (_plan(data) case final Living x)
            InsideChoice(x, _in, (v) => setState(() => _in = v)),
        if (_short)
          LimitBlock(data.cards.firstWhere((c) => c.id == _pay(data))),
        ],
        if (!typing) NumberKeys(m.digits > 0, _key),
        if (!empty && !only && commands.isEmpty) DecoratedBox(
          decoration: BoxDecoration(
            gradient: AppColors.gold,
            borderRadius: BorderRadius.circular(32),
          ),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: AppColors.ink,
              shadowColor: Colors.transparent,
            ),
            onPressed: _save,
            icon: const Icon(Icons.check_rounded),
            label: Text(l.save),
          ),
        ),
      ],
    );
  }
}

/// Tuş takımı yazı satırına yazar; yazıyla karışık kullanılabilir.
void typeKey(TextEditingController c, String k) {
  final t = c.text;
  // Son karakter harfse rakam yeni kelime olur.
  final join = t.isEmpty || RegExp(r'[\d\s.,]$').hasMatch(t);
  final next = k == '<'
      ? (t.isEmpty ? t : t.characters.skipLast(1).toString())
      : t.length < 60
          ? t + (join ? k : ' $k')
          : t;
  c.value = TextEditingValue(
      text: next, selection: TextSelection.collapsed(offset: next.length));
}

/// Gider kapıları: her biri kendi formunu açar.
class _Doors extends StatelessWidget {
  const _Doors(this.doors, this.go);
  final List<
      (IconData, (Color, Color), String, Future<void> Function(BuildContext))>
      doors;
  final void Function(Future<void> Function(BuildContext)) go;

  @override
  Widget build(BuildContext context) => Column(
        spacing: 8,
        children: [
          for (var i = 0; i < doors.length; i += 3)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  for (final (icon, tone, label, open) in doors.sublist(i, i + 3))
                    Expanded(
                      child: Semantics(
                        button: true,
                        child: Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => go(open),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
                              child: Column(
                                spacing: 5,
                                children: [
                                  Tile(Look.of(icon, tone), size: 34),
                                  Text(
                                    label,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                        fontSize: 14,
                                        height: 1.2,
                                        fontWeight: FontWeight.w700),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      );
}

/// Yana kayan seçenek satırı.
class _Strip extends StatelessWidget {
  const _Strip({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(spacing: 8, children: children),
      );
}

class PickPill extends StatelessWidget {
  const PickPill({
    super.key,
    required this.icon,
    required this.label,
    required this.on,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = on ? Colors.white : AppColors.ink;
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? AppColors.ink : Colors.white,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
            child: Row(
              spacing: 7,
              children: [
                Icon(icon, size: 19, color: ink),
                Text(label,
                    style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: ink)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class NumberKeys extends StatelessWidget {
  const NumberKeys(this.decimals, this.onKey, {super.key});
  final bool decimals;
  final ValueChanged<String> onKey;

  @override
  Widget build(BuildContext context) {
    final dot = NumberFormat.decimalPattern(context.lang).symbols.DECIMAL_SEP;
    final rows = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      [decimals ? dot : '', '0', '<'],
    ];
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        spacing: 7,
        children: [
          for (final r in rows)
            Row(
              spacing: 7,
              children: [
                for (final k in r)
                  Expanded(
                    child: k.isEmpty
                        ? const SizedBox(height: 48)
                        : Material(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(15),
                            clipBehavior: Clip.antiAlias,
                            elevation: 1,
                            shadowColor: const Color(0x330D3640),
                            child: InkWell(
                              onTap: () => onKey(k),
                              child: SizedBox(
                                height: 48,
                                child: Center(
                                  child: k == '<'
                                      ? Icon(Icons.backspace_outlined,
                                          size: 22,
                                          semanticLabel:
                                              MaterialLocalizations.of(context)
                                                  .deleteButtonTooltip)
                                      : Text(k,
                                          textScaler: TextScaler.noScaling,
                                          style: const TextStyle(
                                              fontSize: 25,
                                              fontWeight: FontWeight.w600)),
                                ),
                              ),
                            ),
                          ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
