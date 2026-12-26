import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/cards.dart';
import '../engine/day.dart';
import '../engine/ledger.dart';
import '../engine/money.dart';
import '../engine/planner.dart';
import '../engine/recurrence.dart';
import '../l10n/app_localizations.dart';
import '../theme.dart';
import '../widgets/backup.dart';
import '../widgets/card_forms.dart';
import '../widgets/common.dart';
import '../widgets/forms.dart';
import '../widgets/labels.dart';

String repeatLabel(AppLocalizations l, Repeat r) => switch (r) {
      Repeat.once => l.repeatOnce,
      Repeat.weekly => l.repeatWeekly,
      Repeat.biweekly => l.repeatBiweekly,
      Repeat.fourweekly => l.repeatFourWeekly,
      Repeat.semimonthly => l.repeatSemimonthly,
      Repeat.monthly => l.repeatMonthly,
      Repeat.yearly => l.repeatYearly,
    };

Future<Day?> pickDay(BuildContext context, {Day? initial, required Day first}) async {
  final last = first.addDays(366);
  var start = initial ?? first;
  if (start < first) start = first;
  if (start > last) start = last;
  final picked = await showDatePicker(
    context: context,
    initialDate: start.toLocal(),
    firstDate: first.toLocal(),
    lastDate: last.toLocal(),
  );
  return picked == null ? null : Day.fromLocal(picked);
}

/// İlk kurulum ve "rakamlarımı değiştir".
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key, this.editing = false});
  final bool editing;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _balance = TextEditingController();
  final _paycheck = TextEditingController();
  List<Living> _living = [];
  Repeat _repeat = Repeat.monthly;
  Day? _nextPay;
  int? _secondDay;
  Weekend _weekend = Weekend.same;
  int? _usualDay;
  List<Bill> _incomes = [];
  List<Bill> _bills = [];
  List<CreditCard> _cards = [];
  String _currency = 'USD';
  /// Kullanıcı maaş günü, sıklık ya da ikinci güne dokundu mu?
  bool _payChanged = false;
  bool _loaded = false;
  bool _tried = false;
  bool _saving = false;

  /// İlk kurulumda sıradaki soru: maaş, bakiye, ödemeler.
  int _step = 0;

  /// Bu ekranda sorulan soru mu? Düzenlerken hepsi birden görünür.
  bool _on(int step) => widget.editing || _step == step;

  void _next() {
    final ok = switch (_step) {
      0 => _paycheckValue != null && _nextPay != null && !_secondDayMissing,
      1 => _balanceValue != null,
      _ => false,
    };
    setState(() {
      _tried = !ok;
      if (ok) _step++;
    });
    if (ok) FocusScope.of(context).unfocus();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final store = AppScope.of(context).store;
    final d = store.data;
    if (d == null) {
      final device = View.of(context).platformDispatcher.locale;
      _currency = currencyForRegion(device.countryCode, device.languageCode);
      _repeat = payRepeatForRegion(device.countryCode);
      return;
    }
    _currency = d.currency;
    final m = context.money(_currency);
    final plan = store.plan!;
    _balance.text = m.toField(plan.accountNow);
    // Zam geldiyse bugün geçerli olan maaş.
    _paycheck.text = m.toField(d.inputAt(_today).rateAt(d.nextPay));
    _living = [...d.living];
    _repeat = d.pay.repeat;
    _secondDay = d.pay.secondDay;
    _weekend = d.pay.weekend;
    _usualDay = d.pay.usualDay;
    _incomes = [...d.incomes];
    // Gecikme bildirildiyse beklenen gün.
    _nextPay = plan.nextPayday > store.today ? plan.nextPayday : null;
    _payChanged = _nextPay == null;
    _bills = [...d.bills];
    _cards = [...d.cards];
  }

  @override
  void dispose() {
    _balance.dispose();
    _paycheck.dispose();
    super.dispose();
  }

  Money get _money => context.money(_currency);
  Day get _today => AppScope.of(context).store.today;

  int? get _balanceValue => _money.parse(_balance.text);
  int? get _paycheckValue {
    final v = _money.parse(_paycheck.text);
    return v != null && v > 0 ? v : null;
  }

  Future<void> _changeCurrency() async {
    final picked = await pickFrom<String>(
      context,
      options: supportedCurrencies,
      selected: _currency,
      label: (c) {
        final symbol = context.money(c).symbol;
        return symbol == c ? c : '$c  $symbol';
      },
    );
    if (picked == null || picked == _currency || !mounted) return;
    final from = context.money(_currency).unit;
    final to = context.money(picked).unit;
    setState(() {
      // Rakam aynı kalır, yalnızca birimi değişir (kur çevirisi yok).
      _bills = [
        for (final b in _bills)
          if (b.amount * to ~/ from > 0)
            b.copyWith(amount: b.amount * to ~/ from),
      ];
      _incomes = [
        for (final x in _incomes)
          if (x.amount * to ~/ from > 0)
            x.copyWith(amount: x.amount * to ~/ from),
      ];
      _cards = [for (final c in _cards) c.scaled(to, from)];
      _living = [
        for (final x in _living)
          if (x.amount * to >= from) x.scaled(to, from),
      ];
      _currency = picked;
    });
  }

  Future<void> _pickNextPay() async {
    final day = await pickDay(
      context,
      initial: _nextPay,
      first: _today.addDays(1),
    );
    if (day != null && day != _nextPay && mounted) {
      setState(() {
        _nextPay = day;
        _payChanged = true;
      });
    }
  }

  Future<void> _pickRepeat() async {
    final r = await pickFrom<Repeat>(
      context,
      options: const [
        Repeat.weekly,
        Repeat.biweekly,
        Repeat.fourweekly,
        Repeat.semimonthly,
        Repeat.monthly,
      ],
      selected: _repeat,
      label: (r) => repeatLabel(context.l10n, r),
    );
    if (r != null && r != _repeat && mounted) {
      setState(() {
        _repeat = r;
        _payChanged = true;
      });
    }
  }

  Future<void> _pickSecondDay() async {
    final d = await pickFrom<int>(
      context,
      options: [for (var i = 1; i <= 31; i++) i],
      selected: _secondDay,
      label: (i) => '$i',
    );
    if (d != null && d != _secondDay && mounted) {
      setState(() {
        _secondDay = d;
        _payChanged = true;
      });
    }
  }

  /// Ayın belirli gününde yatan maaş hafta sonuna gelebilir.
  bool get _byMonthDay =>
      _repeat == Repeat.monthly || _repeat == Repeat.semimonthly;

  Future<void> _pickWeekend() async {
    final w = await pickFrom<Weekend>(
      context,
      options: Weekend.values,
      selected: _weekend,
      label: (w) => _weekendLabel(context.l10n, w),
    );
    if (w != null && w != _weekend && mounted) {
      setState(() {
        _weekend = w;
        _payChanged = true;
      });
    }
  }

  static String _weekendLabel(AppLocalizations l, Weekend w) => switch (w) {
        Weekend.same => l.weekendSame,
        Weekend.before => l.weekendBefore,
        Weekend.after => l.weekendAfter,
      };

  Future<void> _pickUsualDay() async {
    final l = context.l10n;
    final d = await pickFrom<int>(
      context,
      options: [for (var i = 1; i <= 31; i++) i],
      selected: _usualDay ?? _nextPay?.day,
      label: (i) => i == 31 ? l.lastDayOfMonth : '$i',
    );
    if (d != null && d != _usualDay && mounted) {
      setState(() {
        _usualDay = d;
        _payChanged = true;
      });
    }
  }

  Future<void> _editIncome({Bill? item, String? name, Repeat? repeat}) async {
    final result = await showFormSheet<BillResult>(
      context,
      BillSheet(
        bill: item,
        initialName: name,
        money: _money,
        today: _today,
        cards: const [],
        income: true,
        initialRepeat: repeat,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      final saved = result.bill;
      final i = item == null ? -1 : _incomes.indexWhere((x) => x.id == item.id);
      if (saved == null) {
        if (i >= 0) _incomes.removeAt(i);
      } else if (i >= 0) {
        _incomes[i] = saved;
      } else {
        _incomes.add(saved);
      }
    });
  }

  Future<void> _editBill([Bill? bill, String? name]) async {
    final result = await showFormSheet<BillResult>(
      context,
      BillSheet(
        bill: bill,
        initialName: name,
        money: _money,
        today: _today,
        cards: _cards,
      ),
    );
    if (result == null || !mounted) return;
    if (result.daily case (final String name, final int? amount)) {
      final added = await _editLiving(
        cat: dailyCat(context, name) ?? Cat.other,
        name: name,
        amount: amount,
        every: Every.day,
      );
      if (added && mounted) {
        setState(() => _bills.removeWhere((b) => b.id == bill?.id));
      }
      return;
    }
    setState(() {
      if (result.toCard) {
        _bills.removeWhere((b) => b.id == bill?.id);
        _cards.add(cardFromBill(
            result.bill!, _today, defaultCloseDays(_currency)));
        return;
      }
      final saved = result.bill;
      final i = bill == null ? -1 : _bills.indexWhere((b) => b.id == bill.id);
      if (saved == null) {
        if (i >= 0) _bills.removeAt(i);
      } else if (i >= 0) {
        _bills[i] = saved;
      } else {
        _bills.add(saved);
      }
    });
  }

  Future<CreditCard?> _editCard([CreditCard? card]) async {
    final result = await showFormSheet<FormResult<CreditCard>>(
      context,
      CardSheet(
        money: _money,
        today: _today,
        currency: _currency,
        card: card,
        load: card == null
            ? null
            : CardLoad(
                card: card.id,
                living: _living,
                bills: _bills,
                spends: AppScope.read(context).store.data?.spends ?? const [],
                unit: _money.unit),
      ),
    );
    if (result == null || !mounted) return null;
    final saved = result.value;
    setState(() {
      final i = _cards.indexWhere((c) => c.id == card?.id);
      if (saved == null) {
        if (i >= 0) _cards.removeAt(i);
        _living = [
          for (final x in _living)
            x.pay == card?.id ? x.copyWith(pay: () => null) : x,
        ];
        _bills = [
          for (final b in _bills)
            b.pay == card?.id ? b.copyWith(pay: () => null) : b,
        ];
      } else if (i >= 0) {
        _cards[i] = saved;
      } else {
        _cards.add(saved);
      }
    });
    return saved;
  }

  String? get _region =>
      WidgetsBinding.instance.platformDispatcher.locale.countryCode;

  final _question = GlobalKey();

  bool get _payMissing => _living.any((x) => x.pay == null);

  /// Bütün giderler aynı yoldan ödeniyorsa o yol.
  String? get _commonPay {
    if (_living.isEmpty) return null;
    final first = _living.first.pay;
    return _living.every((x) => x.pay == first) ? first : null;
  }

  /// "Neyle ödüyorsun?": cevap bütün günlük giderlere yazılır.
  Future<void> _payAll(String pay) async {
    if (pay == PayChoice.newCard) {
      final likely = likelyCards(_bills);
      final id = await chooseCard(context,
          cards: const [], likely: [for (final b in likely) (b.id, b.name)]);
      if (id == null || !mounted) return;
      if (id.isEmpty) {
        final card = await _editCard();
        if (card == null || !mounted) return;
        pay = card.id;
      } else {
        pay = id;
        setState(() {
          _bills.removeWhere(likely.contains);
          _cards.addAll([
            for (final b in likely)
              cardFromBill(b, _today, defaultCloseDays(_currency)),
          ]);
        });
      }
    }
    setState(() => _living = [
          for (final x in _living) x.copyWith(pay: () => pay),
        ]);
  }

  /// Bir gider kaydedildiyse true.
  Future<bool> _editLiving({
    Living? item,
    Cat cat = Cat.other,
    String? name,
    int? amount,
    Every? every,
  }) async {
    final result = await showFormSheet<FormResult<Living>>(
      context,
      LivingSheet(
        money: _money,
        item: item,
        cat: cat,
        cards: _cards,
        pay: _living.lastOrNull?.pay,
        name: name,
        amount: amount,
        every: every,
      ),
    );
    if (result == null || !mounted) return false;
    setState(() {
      final saved = result.value;
      final i = item == null ? -1 : _living.indexWhere((x) => x.id == item.id);
      if (saved == null) {
        if (i >= 0) _living.removeAt(i);
      } else if (i >= 0) {
        _living[i] = saved;
      } else {
        _living.add(saved);
      }
    });
    return result.value != null;
  }

  bool get _secondDayMissing =>
      (_payChanged || !widget.editing) &&
      _repeat == Repeat.semimonthly &&
      (_secondDay == null || _secondDay == _nextPay?.day);

  Future<void> _save() async {
    setState(() => _tried = true);
    final balance = _balanceValue;
    final paycheck = _paycheckValue;
    final next = _nextPay;
    if (balance != null &&
        paycheck != null &&
        next != null &&
        _payMissing) {
      // Soru aşağıda kalmış olabilir: oraya götür.
      final target = _question.currentContext;
      if (target != null) {
        await Scrollable.ensureVisible(target,
            alignment: 0.2, duration: const Duration(milliseconds: 300));
      }
      return;
    }
    if (balance == null ||
        paycheck == null ||
        next == null ||
        _secondDayMissing ||
        _saving) {
      return;
    }
    _saving = true;
    FocusScope.of(context).unfocus();
    final navigator = Navigator.of(context);
    final store = AppScope.read(context).store;
    final kept = _payChanged ? null : store.data?.pay;
    await store.saveSetup(
          currency: _currency,
          balance: balance,
          paycheck: paycheck,
          pay: kept ??
              Recurrence(
                _repeat,
                next,
                secondDay: _repeat == Repeat.semimonthly ? _secondDay : null,
                weekend: _weekend,
                country: _weekend == Weekend.same
                    ? null
                    : payCountry(_currency, _region),
                usualDay: _byMonthDay && _weekend != Weekend.same
                    ? _usualDay ?? next.day
                    : null,
                fridayOff: fridayOffCurrencies.contains(_currency),
              ),
          living: _living,
          bills: _bills,
          cards: _cards,
          incomes: _incomes,
        );
    _saving = false;
    if (widget.editing) navigator.popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = _money;
    final dates = context.dates;
    final today = _today;
    final sorted = [
      for (final b in _bills) (bill: b, next: nextDue(b, today)),
    ]..sort((a, b) => (a.next ?? a.bill.due.anchor)
        .compareTo(b.next ?? b.bill.due.anchor));

    final frame = PageFrame(
      key: ValueKey(_step),
      top: Row(
        children: [
          if (widget.editing)
            const BackRow()
          else if (_step > 0)
            IconButton(
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              iconSize: 26,
              onPressed: () => setState(() {
                _step--;
                _tried = false;
              }),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
          const Spacer(),
          TextButton.icon(
            onPressed: _changeCurrency,
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.expand_more_rounded, size: 20),
            label: Text(_currency),
          ),
        ],
      ),
      bottom: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            l.privacyLine,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, color: AppColors.muted),
          ),
        ),
        FilledButton(
          onPressed: widget.editing || _step == 2 ? _save : _next,
          child: Text(
            widget.editing
                ? l.save
                : _step == 2
                    ? l.checkPaydays
                    : l.goOn,
            textAlign: TextAlign.center,
          ),
        ),
      ],
      children: [
        if (widget.editing)
          Heading(l.setupTitle)
        else ...[
          _Progress(_step),
          Row(
            children: [
              Tile(
                switch (_step) {
                  0 => Look.of(Icons.payments_rounded, Look.yellow),
                  1 => Look.of(
                      Icons.account_balance_wallet_rounded, Look.green),
                  _ => Look.of(Icons.receipt_long_rounded, Look.violet),
                },
                size: 64,
              ),
            ],
          ),
          Heading(
            switch (_step) {
              0 => l.askPayday,
              1 => l.askBalance,
              _ => l.askBills,
            },
            size: 34,
          ),
          if (_step == 0)
            Text(
              l.askIntro,
              style: const TextStyle(
                  fontSize: 17, height: 1.4, color: AppColors.muted),
            ),
        ],
        if (_on(1))
          MoneyField(
            label: l.balanceLabel,
            controller: _balance,
            money: m,
            allowNegative: true,
            error: _tried && _balanceValue == null ? l.errAmount : null,
            onChanged: (_) => setState(() {}),
          ),
        if (_on(0)) ...[
        MoneyField(
          label: l.paycheckLabel,
          controller: _paycheck,
          money: m,
          error: _tried && _paycheckValue == null ? l.errAmount : null,
          onChanged: (_) => setState(() {}),
        ),
        Text(
          l.payLowHint,
          style: const TextStyle(
            fontSize: 15,
            height: 1.4,
            color: AppColors.muted,
          ),
        ),
        PickerField(
          label: l.howOftenLabel,
          value: repeatLabel(l, _repeat),
          onTap: _pickRepeat,
        ),
        PickerField(
          label: l.nextPaydayLabel,
          value: _nextPay == null ? l.pickDate : dates.long(_nextPay!),
          placeholder: _nextPay == null,
          error: _tried && _nextPay == null ? l.errDate : null,
          onTap: _pickNextPay,
        ),
        if (_repeat == Repeat.semimonthly)
          PickerField(
            label: l.secondPaydayLabel,
            value: _secondDay == null ? l.pickDate : '$_secondDay',
            placeholder: _secondDay == null,
            error: _tried && _secondDayMissing ? l.errDate : null,
            onTap: _pickSecondDay,
          ),
        ],
        if (widget.editing) ...[
        PickerField(
          label: l.weekendLabel,
          value: _weekendLabel(l, _weekend),
          onTap: _pickWeekend,
        ),
        if (_byMonthDay && _weekend != Weekend.same)
          PickerField(
            label: l.usualDayLabel,
            value: switch (_usualDay ?? _nextPay?.day) {
              null => l.pickDate,
              31 => l.lastDayOfMonth,
              final d => '$d',
            },
            placeholder: _usualDay == null && _nextPay == null,
            onTap: _pickUsualDay,
          ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Row(
              children: [
                Expanded(child: Heading(l.incomesTitle, size: 20)),
                TextButton(
                  onPressed: _editIncome,
                  child: Text(l.addIncome),
                ),
              ],
            ),
            if (_incomes.isNotEmpty)
              Panel(
                children: [
                  for (final (i, x) in _incomes.indexed)
                    AmountRow(
                      first: i == 0,
                      label: '${x.name} · ${repeatLabel(l, x.due.repeat)}',
                      amount: m.formatPlus(x.amount),
                      onTap: () => _editIncome(item: x),
                    ),
                ],
              ),
            Wrap(
              spacing: 8,
              children: [
                for (final (name, r) in [
                  (l.incomePartner, Repeat.monthly),
                  (l.incomeSide, Repeat.monthly),
                  (l.incomeBonus, Repeat.yearly),
                ])
                  if (!_incomes.any((x) => x.name == name))
                    ActionChip(
                      avatar: const Icon(Icons.add_rounded, size: 18),
                      label: Text(name),
                      onPressed: () => _editIncome(name: name, repeat: r),
                    ),
              ],
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Row(
              children: [
                Expanded(child: Heading(l.essentialsRow, size: 20)),
                TextButton(
                  onPressed: _editLiving,
                  child: Text(l.addCost),
                ),
              ],
            ),
            if (_living.isEmpty) ...[
              Text(
                l.livingHint,
                style: const TextStyle(
                  fontSize: 16,
                  height: 1.4,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: 4),
            ] else
              Panel(
                children: [
                  for (final (i, x) in _living.indexed)
                    AmountRow(
                      first: i == 0,
                      label: '${livingName(l, x)} · ${everyLabel(l, x.every)}'
                          '${_cards.any((c) => c.id == x.pay) ? ' · ${payLabel(l, _cards, x.pay!)}' : ''}',
                      amount: m.format(x.amount),
                      onTap: () => _editLiving(item: x),
                    ),
                ],
              ),
            Wrap(
              spacing: 8,
              children: [
                for (final c in const [
                  Cat.food,
                  Cat.transport,
                  Cat.eatingOut,
                  Cat.smoking,
                  Cat.kids,
                  Cat.subs,
                ])
                  if (!_living.any((x) => x.cat == c))
                    ActionChip(
                      avatar: Icon(catIcon(c), size: 18),
                      label: Text(catLabel(l, c)),
                      onPressed: () => _editLiving(cat: c),
                    ),
              ],
            ),
            if (_living.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                l.payHow,
                key: _question,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: _tried && _payMissing ? AppColors.warnText : null,
                ),
              ),
              PayChoice(
                cards: _cards,
                selected: _commonPay,
                onPick: _payAll,
                offerNew: true,
              ),
              Text(
                l.payHowHint,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.4,
                  color: AppColors.muted,
                ),
              ),
            ],
          ],
        ),
        ],
        if (_on(2) && _cards.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Row(
                children: [
                  Expanded(child: Heading(l.cardsTitle, size: 20)),
                  TextButton(
                    onPressed: () => _editCard(),
                    child: Text(l.addCard),
                  ),
                ],
              ),
              Panel(
                children: [
                  for (final (i, c) in _cards.indexed)
                    AmountRow(
                      first: i == 0,
                      label: context.pair(
                        c.name,
                        dates.short(c.nextDue(today) ?? c.statementDue),
                      ),
                      amount: m.format(c.statement),
                      onTap: () => _editCard(c),
                    ),
                ],
              ),
            ],
          ),
        if (_on(2))
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Row(
              children: [
                Expanded(child: Heading(l.yourBills, size: 20)),
                TextButton(
                  onPressed: () => _editBill(),
                  child: Text(l.addBill),
                ),
              ],
            ),
            if (_bills.isEmpty) ...[
              Text(
                l.noBills,
                style: const TextStyle(
                  fontSize: 16,
                  height: 1.4,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: 4),
            ],
            if (_bills.isNotEmpty)
              Panel(
                children: [
                  for (final (i, e) in sorted.indexed)
                    AmountRow(
                      first: i == 0,
                      label: context.pair(
                        e.bill.name,
                        dates.short(e.next ?? e.bill.due.anchor),
                      ),
                      amount: m.format(e.bill.amount),
                      onTap: () => _editBill(e.bill),
                    ),
                ],
              ),
            Wrap(
              spacing: 8,
              children: [
                if (_cards.isEmpty)
                  ActionChip(
                    avatar: const Icon(Icons.credit_card_rounded, size: 18),
                    label: Text(l.debtCard),
                    onPressed: () => _editCard(),
                  ),
                for (final name in [
                  l.billRent,
                  l.billPhone,
                  l.billElectric,
                  l.billInternet,
                  l.billInsurance,
                  l.billLoan,
                ])
                  if (!_bills.any((b) => b.name == name))
                    ActionChip(
                      avatar: const Icon(Icons.add_rounded, size: 18),
                      label: Text(name),
                      onPressed: () => _editBill(null, name),
                    ),
              ],
            ),
          ],
        ),
        if (!widget.editing && _step == 0)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => restoreBackup(context),
              icon: const Icon(Icons.restore_rounded, size: 20),
              label: Text(l.backupRestore),
            ),
          ),
      ],
    );
    if (widget.editing) return frame;
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _step > 0) setState(() => _step--);
      },
      child: frame,
    );
  }
}

/// Üç sorudan kaçıncısı.
class _Progress extends StatelessWidget {
  const _Progress(this.step);
  final int step;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '${step + 1} / 3',
        child: Row(
          spacing: 8,
          children: [
            for (var i = 0; i < 3; i++)
              Expanded(
                child: Container(
                  height: 7,
                  decoration: BoxDecoration(
                    color: i <= step ? AppColors.sun : const Color(0xFFD5E2E3),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
          ],
        ),
      );
}

/// Bugünden itibaren ilk ödeme günü; tek seferlik ve geçmişse null.
Day? nextDue(Bill bill, Day today) => bill.due.firstAfter(today.addDays(-1));

class BillResult {
  const BillResult(this.bill, {this.toCard = false, this.daily});
  final bool toCard;

  /// "Her gün" seçildi: fatura değil, günlük gider olarak sürer.
  final (String, int?)? daily;

  /// null: silindi.
  final Bill? bill;
}

class BillSheet extends StatefulWidget {
  const BillSheet({
    super.key,
    required this.bill,
    required this.initialName,
    required this.money,
    required this.today,
    required this.cards,
    this.income = false,
    this.initialRepeat,
    this.initialAmount,
    this.initialDate,
  });

  final int? initialAmount;
  final Day? initialDate;

  /// Ödeme değil, maaş dışı gelir.
  final bool income;
  final Repeat? initialRepeat;
  final List<CreditCard> cards;
  final Bill? bill;
  final String? initialName;
  final Money money;
  final Day today;

  @override
  State<BillSheet> createState() => _BillSheetState();
}

class _BillSheetState extends State<BillSheet> {
  late final _name = TextEditingController(
    text: widget.bill?.name ?? widget.initialName ?? '',
  );
  late final _amount = TextEditingController(
    text: switch (widget.bill?.amount ?? widget.initialAmount) {
      null => '',
      final int v => widget.money.toField(v),
    },
  );
  late Repeat _repeat = widget.bill?.due.repeat ??
      widget.initialRepeat ??
      Repeat.monthly;
  late Day? _date =
      widget.bill == null
          ? widget.initialDate
          : nextDue(widget.bill!, widget.today);
  late final Day? _originalDate = _date;
  late String? _pay = widget.bill?.pay;
  bool _tried = false;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  int? get _value {
    final v = widget.money.parse(_amount.text);
    return v != null && v > 0 ? v : null;
  }

  void _save({bool toCard = false}) {
    setState(() => _tried = true);
    final name = _name.text.trim();
    final amount = _value;
    final date = _date;
    if (name.isEmpty || amount == null || date == null) return;
    final old = widget.bill;
    // Tarih ve sıklık aynıysa ilk tarihi koru (31'i 28 yapmasın).
    final due =
        old != null && date == _originalDate && _repeat == old.due.repeat
            ? old.due
            : Recurrence(_repeat, date);
    Navigator.of(context).pop(
      BillResult(
        Bill(
          id: old?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
          name: name,
          amount: amount,
          due: due,
          last: old?.last,
          pay: toCard || _pay == Living.cash ? null : _pay,
        ),
        toCard: toCard,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Heading(
          widget.income
              ? (widget.bill == null ? l.addIncome : l.incomesTitle)
              : (widget.bill == null ? l.addBill : l.changeBill),
          size: 24,
        ),
        if (widget.income)
          Text(
            l.incomeHint,
            style: const TextStyle(
              fontSize: 15,
              height: 1.4,
              color: AppColors.muted,
            ),
          ),
        Labeled(
          label: l.billName,
          child: TextField(
            controller: _name,
            maxLength: 30,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              counterText: '',
              hintText: widget.income ? l.incomeSide : l.billRent,
              errorText:
                  _tried && _name.text.trim().isEmpty ? l.errName : null,
            ),
          ),
        ),
        MoneyField(
          label: l.billAmount,
          controller: _amount,
          money: widget.money,
          autofocus: widget.initialName != null && widget.initialAmount == null,
          error: _tried && _value == null ? l.errAmount : null,
          onChanged: (_) => setState(() {}),
        ),
        PickerField(
          label: widget.income ? l.incomeDate : l.billDue,
          value: _date == null ? l.pickDate : context.dates.long(_date!),
          placeholder: _date == null,
          error: _tried && _date == null ? l.errDate : null,
          onTap: () async {
            final d = await pickDay(
              context,
              initial: _date,
              first: widget.today,
            );
            if (d != null && mounted) setState(() => _date = d);
          },
        ),
        PickerField(
          label: l.howOftenLabel,
          value: repeatLabel(l, _repeat),
          onTap: () async {
            // null: her gün. Günü olmayan ödeme günlük giderdir.
            final r = await pickFrom<(Repeat?,)>(
              context,
              options: [
                if (!widget.income) (null,),
                for (final r in const [
                Repeat.monthly,
                Repeat.weekly,
                Repeat.biweekly,
                Repeat.fourweekly,
                Repeat.yearly,
                Repeat.once,
                ])
                  (r,),
              ],
              selected: (_repeat,),
              label: (r) => r.$1 == null ? l.repeatDaily : repeatLabel(l, r.$1!),
            );
            if (r == null || !context.mounted) return;
            if (r.$1 case final Repeat x) {
              setState(() => _repeat = x);
            } else {
              Navigator.of(context).pop(
                  BillResult(null, daily: (_name.text.trim(), _value)));
            }
          },
        ),
        if (widget.cards.isNotEmpty)
          ...[
            Choices<bool>(
              options: const [false, true],
              selected: _pay != null && _pay != Living.cash,
              label: (x) => x ? l.payCard : l.payCash,
              icon: (x) => payIcon(x ? Living.anyCard : Living.cash),
              onPick: (x) =>
                  setState(() => _pay = x ? Living.anyCard : null),
            ),
            if (_pay != null && _pay != Living.cash)
              Text(
                l.anyCardHint,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.4,
                  color: AppColors.muted,
                ),
              ),
          ],
        // Kart ödemesi sıradan fatura değildir: ekstre ve giderler içindedir.
        if (!widget.income &&
            _repeat == Repeat.monthly &&
            looksLikeCard(_name.text))
          OutlinedButton.icon(
            onPressed: () => _save(toCard: true),
            icon: const Icon(Icons.credit_card_rounded),
            label: Text(l.isCard, textAlign: TextAlign.center),
          ),
        FilledButton(onPressed: _save, child: Text(l.save)),
        if (widget.bill != null)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.warnText),
            onPressed: () =>
                Navigator.of(context).pop(const BillResult(null)),
            child: Text(l.delete),
          ),
      ],
    );
  }
}
