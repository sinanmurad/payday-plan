import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../engine/advisor.dart';
import '../engine/cards.dart';
import '../engine/chats.dart';
import '../engine/day.dart';
import '../engine/flow.dart';
import '../engine/ledger.dart';
import '../engine/money.dart';
import '../engine/planner.dart';
import '../engine/recurrence.dart';

/// Kullanıcının girdiği her şey. Yalnızca telefonda durur.
@immutable
class PlanData {
  const PlanData({
    required this.currency,
    required this.balance,
    required this.asOf,
    required this.paycheck,
    required this.pay,
    required this.nextPay,
    this.delayedTo,
    this.living = const [],
    this.bills = const [],
    this.paid = const {},
    this.accepted = const [],
    this.debts = const [],
    this.cards = const [],
    this.goals = const [],
    this.spends = const [],
    this.cycles = const [],
    this.cycleStart,
    this.billsPaid = 0,
    this.checkAt = 0,
    this.lastDiff = 0,
    this.log = const {},
    this.pays = const {},
    this.raises = const {},
    this.received = const {},
    this.lowPay = 0,
    this.incomes = const [],
    this.got = const {},
    this.words = const {},
  });

  /// Harcama yazarken öğrenilen: kelime → tür.
  final Map<String, String> words;

  /// Maaş dışındaki gelirler; geldiği onaylananlar: anahtar → tutar.
  final List<Bill> incomes;
  final Map<String, int> got;

  final String currency;
  final int balance;
  final Day asOf;
  final int paycheck;
  final Recurrence pay;
  final Day nextPay;
  final Day? delayedTo;
  final List<Living> living;

  /// Son bakiyeden beri hesaptan yapılan, günlük gider payının içinden sayılan.
  int get spentEssentials => _open.where((s) => s.living && !s.auto).fold(0, _add);

  /// Son bakiyeden beri hesaptan yapılan, serbest paradan düşen. Değişen günlük
  /// giderlerin eski payı da buradadır. Sayaç değil, kayıtların kendisi: ekran
  /// ile kayıt ayrışamaz.
  int get spentOther =>
      _open.where((s) => s.auto ? s.closed : !s.living).fold(0, _add);

  /// Bu harcama hangi günlük giderin içinden; eski kayıtta türünden bulunur.
  String? planOf(Spend s) =>
      s.plan ??
      living
          .where((x) => x.cat == s.cat && !onCard(x.pay))
          .firstOrNull
          ?.id;

  Iterable<Spend> get _open => spends
      .where((s) => s.id > checkAt && s.card == null && s.bill == null);
  static int _add(int sum, Spend s) => sum + s.amount;
  final List<Bill> bills;

  /// Ödeme anahtarı → bakiyeden bizim düştüğümüz tutar (0: kullanıcı zaten
  /// düşülmüş bakiyeyi yazdı).
  final Map<String, int> paid;
  final List<Day> accepted;

  final List<Debt> debts;
  final List<CreditCard> cards;
  final List<Goal> goals;
  final List<Spend> spends;
  final List<Cycle> cycles;

  /// Bu maaş döneminin ilk günü.
  final Day? cycleStart;

  /// Bu dönemde bakiyeden çıkmış ve kapatılmış ödemeler.
  final int billsPaid;

  /// Son bakiye kontrolünün harcama sırasındaki yeri: bundan büyük kimlikli
  /// harcamalar hâlâ bakiyeden düşülüyor.
  final int checkAt;

  /// Son kontrolde plana göre fark: artı az, eksi çok harcanmış.
  final int lastDiff;

  /// Hesaptan çıkmış ödemeler: fatura anahtarı → ödeme.
  final Map<String, Paid> log;

  /// Tek maaşa özel tutar, o günden sonra geçerli zam, geçmişte yatan.
  final Map<Day, int> pays;
  final Map<Day, int> raises;
  final Map<Day, int> received;

  /// Beklenenden az yatan en düşük maaş; plan ona göre güncellenince 0.
  final int lowPay;

  /// Var olmayan bir kart hesaptan sayılır (temkinli).
  bool onCard(String? pay) => pay == Living.anyCard
      ? cards.isNotEmpty
      : pay != null && pay.isNotEmpty && cards.any((c) => c.id == pay);

  /// Fatura kart ödemesinin içinde mi? Yılda bir gelen büyük ödeme olağan
  /// ekstreye sığmaz, ayrıca düşülür.
  bool cardPaid(Bill b) => !b.isRare && onCard(b.pay);

  /// Yalnızca hesaptan ödenenler; kartla ödenen ekstrede sayılır.
  int get essentialsPerWeek => living
      .where((l) => !onCard(l.pay))
      .fold(0, (sum, l) => sum + l.perWeek);

  CardLoad loadOf(CreditCard c) {
    final (total, listed) = cardTotals(
        cards,
        living.where((x) => onCard(x.pay)).toList(),
        bills.where(cardPaid).toList(),
        Money.unitOf(currency));
    return CardLoad(
      total: total,
      listed: listed,
      card: c.id,
      living: living,
      bills: bills,
      spends: spends,
      unit: Money.unitOf(currency),
    );
  }

  /// Bu ödeme için açılmış birikim hedefi.
  Goal? goalFor(Bill b) =>
      goals.where((g) => g.id == 'bill:${b.id}').firstOrNull;

  /// Büyük bir ödeme için biriktirilen para, ödeme bu döneme gelince serbest
  /// kalır; 60 güne girince yalnızca eksik kısmı aranır.
  PlanInput inputAt(Day today) {
    final near = today.addDays(Plan.horizonDays);
    final payday =
        delayedTo != null && delayedTo! > nextPay ? delayedTo! : nextPay;
    var reserved = 0;
    final saving = <Pace>[];
    final net = <String, int>{};
    for (final g in goals) {
      final bill = bills.where((b) => 'bill:${b.id}' == g.id).firstOrNull;
      final day = bill?.due.firstAfter(asOf.addDays(-1));
      final now = day != null && day < payday;
      if (g.inAccount && !now) reserved += g.saved;
      if (bill != null && day != null && day < near) {
        if (!now) net[bill.id] = g.saved;
      } else if (g.perPay > 0 && g.remaining > 0) {
        saving.add(Pace(g.perPay, g.remaining));
      }
    }
    // Her günlük gider ayrı: kahveye yazılan, yemeğin payını azaltmaz.
    var adj = 0;
    final planned = <String, int>{};
    final gone = <String, int>{};
    for (final x in living) {
      if (onCard(x.pay)) continue;
      final since = x.from(asOf);
      final all = x.between(since, payday);
      adj += all - (x.perWeek * since.daysUntil(payday) + 6) ~/ 7;
      adj -= x.perWeek * asOf.daysUntil(since) ~/ 7;
      planned[x.id] = all;
      gone[x.id] = x.between(since, today < payday ? today : payday) +
          (x.every == Every.day ? x.actual[today] ?? 0 : 0);
    }
    var inside = 0;
    var over = 0;
    for (final s in _open) {
      if (!s.living || s.auto) continue;
      final id = planOf(s);
      final left = planned[id] ?? 0;
      final take = s.amount < left ? s.amount : left;
      if (id != null && take > 0) {
        planned[id] = left - take;
        gone[id] = (gone[id] ?? 0) - take;
      }
      inside += take;
      over += s.amount - take;
    }
    return PlanInput(
      balance: balance,
      asOf: asOf,
      paycheck: paycheck,
      pay: pay,
      nextPay: nextPay,
      delayedTo: delayedTo,
      essentialsPerWeek: essentialsPerWeek,
      spentEssentials: inside,
      spentOther: spentOther + over,
      livingAdj: adj,
      livingGone: gone.values.fold<int>(0, (a, v) => v > 0 ? a + v : a),
      bills: [
        for (final b in bills)
          if (cardPaid(b))
            ...const <Bill>[]
          else if (net[b.id] case final int saved)
            if (b.amount > saved)
              b.copyWith(amount: b.amount - saved)
            else
              ...const <Bill>[]
          else
            b,
        for (final c in cards)
          ...c.bills(
              (today > payday ? today : payday).addDays(400), loadOf(c)),
        for (final d in debts) d.bill,
      ],
      paid: paid.keys.toSet(),
      accepted: accepted,
      unit: Money.unitOf(currency),
      reserved: reserved,
      saving: saving,
      pays: pays,
      raises: raises,
      incomes: incomes,
      got: got.keys.toSet(),
    );
  }

  PlanData copyWith({
    String? currency,
    int? balance,
    Day? asOf,
    int? paycheck,
    Recurrence? pay,
    Day? nextPay,
    Day? Function()? delayedTo,
    List<Living>? living,
    List<Bill>? bills,
    Map<String, int>? paid,
    List<Day>? accepted,
    List<Debt>? debts,
    List<CreditCard>? cards,
    List<Goal>? goals,
    List<Spend>? spends,
    List<Cycle>? cycles,
    Day? cycleStart,
    int? billsPaid,
    int? checkAt,
    int? lastDiff,
    Map<String, Paid>? log,
    Map<Day, int>? pays,
    Map<Day, int>? raises,
    Map<Day, int>? received,
    int? lowPay,
    List<Bill>? incomes,
    Map<String, int>? got,
    Map<String, String>? words,
  }) =>
      PlanData(
        currency: currency ?? this.currency,
        balance: balance ?? this.balance,
        asOf: asOf ?? this.asOf,
        paycheck: paycheck ?? this.paycheck,
        pay: pay ?? this.pay,
        nextPay: nextPay ?? this.nextPay,
        delayedTo: delayedTo == null ? this.delayedTo : delayedTo(),
        living: living ?? this.living,
        bills: bills ?? this.bills,
        paid: paid ?? this.paid,
        accepted: accepted ?? this.accepted,
        debts: debts ?? this.debts,
        cards: cards ?? this.cards,
        goals: goals ?? this.goals,
        spends: spends ?? this.spends,
        cycles: cycles ?? this.cycles,
        cycleStart: cycleStart ?? this.cycleStart,
        billsPaid: billsPaid ?? this.billsPaid,
        checkAt: checkAt ?? this.checkAt,
        lastDiff: lastDiff ?? this.lastDiff,
        log: log ?? this.log,
        pays: pays ?? this.pays,
        raises: raises ?? this.raises,
        received: received ?? this.received,
        lowPay: lowPay ?? this.lowPay,
        incomes: incomes ?? this.incomes,
        got: got ?? this.got,
        words: words ?? this.words,
      );

  /// Para biriminin kuruş sayısı değişti: aynı rakam, yeni birim.
  PlanData scaled(int to, int from) => to == from
      ? this
      : copyWith(
          debts: [
            for (final d in debts)
              if (d.owed * to >= from && d.payment * to >= from)
                d.scaled(to, from),
          ],
          cards: [for (final c in cards) c.scaled(to, from)],
          goals: [
            for (final g in goals)
              if (g.target * to >= from) g.scaled(to, from),
          ],
          spends: [
            for (final s in spends)
              if (s.amount * to >= from) s.scaled(to, from),
          ],
          cycles: [for (final c in cycles) c.scaled(to, from)],
          billsPaid: billsPaid * to ~/ from,
          lastDiff: 0,
          log: {
            for (final e in log.entries) e.key: e.value.scaled(to, from),
          },
          pays: _times(pays, to, from),
          raises: _times(raises, to, from),
          received: _times(received, to, from),
          lowPay: lowPay * to ~/ from,
          incomes: [
            for (final x in incomes)
              if (x.amount * to >= from)
                x.copyWith(amount: x.amount * to ~/ from),
          ],
          got: {for (final e in got.entries) e.key: e.value * to ~/ from},
        );

  Map<String, Object?> toJson() => {
        'currency': currency,
        'balance': balance,
        'asOf': '$asOf',
        'paycheck': paycheck,
        'pay': pay.toJson(),
        'nextPay': '$nextPay',
        if (delayedTo != null) 'delayedTo': '$delayedTo',
        'living': [for (final l in living) l.toJson()],
        'bills': [for (final b in bills) b.toJson()],
        'paid': paid,
        'accepted': [for (final d in accepted) '$d'],
        'debts': [for (final d in debts) d.toJson()],
        'cards': [for (final c in cards) c.toJson()],
        'goals': [for (final g in goals) g.toJson()],
        'spends': [for (final s in spends) s.toJson()],
        'cycles': [for (final c in cycles) c.toJson()],
        if (cycleStart != null) 'cycleStart': '$cycleStart',
        'billsPaid': billsPaid,
        'checkAt': checkAt,
        'lastDiff': lastDiff,
        'pays': _days(pays),
        'raises': _days(raises),
        'received': _days(received),
        'lowPay': lowPay,
        'incomes': [for (final x in incomes) x.toJson()],
        'got': got,
        'words': words,
        'log': {for (final e in log.entries) e.key: e.value.toJson()},
      };

  static Map<Day, int> _times(Map<Day, int> m, int to, int from) =>
      {for (final e in m.entries) e.key: e.value * to ~/ from};

  static Map<String, int> _days(Map<Day, int> m) =>
      {for (final e in m.entries) '${e.key}': e.value};

  static Map<Day, int> _readDays(Object? j) => {
        if (j is Map)
          for (final e in j.entries)
            if (Day.tryParse(e.key) case final Day d)
              if (e.value case final int v when v >= 0) d: v,
      };

  /// Eksik veya bozuk kayıtta null döner; yanlış rakam göstermektense
  /// kurulumu yeniden sormak daha güvenlidir.
  static PlanData? tryParse(String? text) {
    if (text == null) return null;
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      return null;
    }
    if (json is! Map<String, dynamic>) return null;
    int nonNegative(Object? v) => v is int && v > 0 ? v : 0;
    final currency = json['currency'];
    final balance = json['balance'];
    final asOf = Day.tryParse(json['asOf']);
    final paycheck = json['paycheck'];
    final pay = Recurrence.tryParse(json['pay']);
    final nextPay = Day.tryParse(json['nextPay']);
    final bills = json['bills'];
    final paid = json['paid'];
    final accepted = json['accepted'];
    if (currency is! String ||
        balance is! int ||
        paycheck is! int ||
        asOf == null ||
        pay == null ||
        nextPay == null ||
        bills is! List) {
      return null;
    }
    final parsedBills = bills.map(Bill.tryParse).toList();
    if (parsedBills.contains(null)) return null;
    final map = json;
    List<T>? list<T>(String key, T? Function(Object?) parse) {
      final v = map[key];
      if (v is! List) return null;
      return [
        for (final x in v)
          if (parse(x) case final T item) item,
      ];
    }

    final oldWeekly = nonNegative(json['essentialsPerWeek']);
    return PlanData(
      currency: currency,
      balance: balance,
      asOf: asOf,
      paycheck: paycheck,
      pay: pay,
      nextPay: nextPay,
      delayedTo: Day.tryParse(json['delayedTo']),
      living: list('living', Living.tryParse) ?? weeklyLiving(oldWeekly),
      debts: list('debts', Debt.tryParse) ?? const [],
      cards: list('cards', CreditCard.tryParse) ?? const [],
      goals: list('goals', Goal.tryParse) ?? const [],
      spends: list('spends', Spend.tryParse) ?? const [],
      cycles: list('cycles', Cycle.tryParse) ?? const [],
      cycleStart: Day.tryParse(json['cycleStart']),
      billsPaid: nonNegative(json['billsPaid']),
      checkAt: nonNegative(json['checkAt']),
      lastDiff: json['lastDiff'] is int ? json['lastDiff'] as int : 0,
      pays: _readDays(json['pays']),
      raises: _readDays(json['raises']),
      received: _readDays(json['received']),
      lowPay: nonNegative(json['lowPay']),
      incomes: list('incomes', Bill.tryParse) ?? const [],
      words: {
        if (json['words'] case final Map w)
          for (final e in w.entries)
            if (e.key is String && e.value is String)
              e.key as String: e.value as String,
      },
      got: {
        if (json['got'] case final Map got)
          for (final e in got.entries)
            if (e.key is String)
              if (e.value case final int v when v >= 0) e.key as String: v,
      },
      log: {
        if (json['log'] case final Map log)
          for (final e in log.entries)
            if (e.key is String)
              if (Paid.tryParse(e.value) case final Paid p) e.key as String: p,
      },
      bills: parsedBills.cast<Bill>(),
      paid: {
        if (paid is Map)
          for (final e in paid.entries)
            if (e.key is String && e.value is int)
              e.key as String: e.value as int,
      },
      accepted: [
        if (accepted is List)
          for (final d in accepted)
            if (Day.tryParse(d) case final Day day) day,
      ],
    );
  }
}

/// Tek satırlık haftalık market gideri (eski kayıtlar için de).
List<Living> weeklyLiving(int perWeek) => perWeek <= 0
    ? const []
    : [
        Living(
            id: 'food',
            name: '',
            cat: Cat.food,
            amount: perWeek,
            every: Every.week,
            pay: Living.cash),
      ];

/// Uygulamanın tek durum kaynağı.
class PlanStore extends ChangeNotifier {
  PlanStore(this._prefs, {Day Function()? today})
      : _today = today ?? Day.today {
    // Son kayıt okunamazsa bir önceki sağlam kayıttan devam.
    _data = _load(_dataKey) ?? _load(_backupKey);
    _remindersOn = _prefs.getBool(_remindersKey);
    _economistOn = _prefs.getBool(_economistKey);
    _insight = Insight.tryParse(_prefs.getString(_insightKey));
    _chats = Chat.parseAll(_prefs.getString(_chatsKey));
  }

  static const _dataKey = 'plan_v1';
  static const _backupKey = 'plan_v1_prev';
  static const _remindersKey = 'reminders';
  // "2": günde bir kez bakmayı da söyleyen izin; eskisi geçmez.
  static const _economistKey = 'economist2';
  static const _insightKey = 'insight';
  static const _chatsKey = 'chats';
  static const _maxChats = 50;

  /// Okunan veriyle plan gerçekten kurulabiliyor mu, onu da dener.
  PlanData? _load(String key) {
    try {
      final d = PlanData.tryParse(_prefs.getString(key));
      if (d != null) Plan.build(d.inputAt(today), today);
      return d;
    } catch (_) {
      return null;
    }
  }

  final SharedPreferences _prefs;
  final Day Function() _today;

  PlanData? _data;
  PlanData? get data => _data;

  /// null: henüz sorulmadı.
  bool? _remindersOn;
  bool? get remindersOn => _remindersOn;

  /// Yapay zeka izni; null: henüz sorulmadı.
  bool? _economistOn;
  bool? get economistOn => _economistOn;

  /// Ekonomistin günlük sözü.
  Insight? _insight;
  Insight? get insight => _insight;
  bool _insightBusy = false;
  bool get insightBusy => _insightBusy;

  /// Alınamadıysa bu gün, uygulama yeniden açılana dek bir daha denenmez.
  Day? _insightFailed;

  bool wantsInsight(String lang) =>
      _economistOn == true &&
      _data != null &&
      !_insightBusy &&
      _insightFailed != today &&
      (_insight == null ||
          _insight!.day != today ||
          _insight!.lang != lang ||
          _insight!.stamp != stamp && _insight!.asks < 4);

  /// Planın kendisi ya da durumu değişti mi? Sıradan harcama bunu değiştirmez;
  /// sözün içindeki rakamlar zaten her çizimde yenilenir.
  String get stamp {
    final d = _data;
    if (d == null) return '';
    final j = d.toJson();
    final text = jsonEncode([
      for (final k in const [
        'currency', 'paycheck', 'pay', 'living', 'bills', 'debts', 'goals', //
        'incomes', 'pays', 'raises',
      ])
        j[k],
      for (final c in d.cards) c.id,
      // Söylenecek şeyi değiştiren durumlar: eksik açıldı, para bitti.
      plan!.current.openGap > 0,
      plan!.safeToSpend > 0,
      '${plan!.nextPayday}',
    ]);
    var h = 7;
    for (final c in text.codeUnits) {
      h = (h * 31 + c) & 0x3fffffff;
    }
    return h.toRadixString(36);
  }

  void insightStarted() {
    _insightBusy = true;
    notifyListeners();
  }

  /// null: alınamadı; varsa önceki söz kalır.
  Future<void> insightDone(Insight? x) async {
    _insightBusy = false;
    final keep = x != null && _economistOn == true && _data != null;
    if (keep) {
      _insight = x;
    } else {
      _insightFailed = today;
    }
    notifyListeners();
    if (keep) await _prefs.setString(_insightKey, jsonEncode(x.toJson()));
  }

  /// Ekonomistle sohbetler; en son konuşulan başta.
  List<Chat> _chats = const [];
  List<Chat> get chats => _chats;

  Chat? chat(String? id) => _chats.where((c) => c.id == id).firstOrNull;

  Future<void> _setChats(List<Chat> all) async {
    _chats = all.take(_maxChats).toList();
    notifyListeners();
    await _prefs.setString(
        _chatsKey, jsonEncode([for (final c in _chats) c.toJson()]));
  }

  /// Sohbeti başa alıp kaydeder. Bütün veriler bu arada silindiyse yazmaz.
  Future<void> saveChat(Chat c) async {
    if (_data == null || _economistOn != true) return;
    await _setChats([c, ..._chats.where((x) => x.id != c.id)]);
  }

  Future<void> renameChat(String id, String title) => _setChats([
        for (final c in _chats) c.id == id ? c.copyWith(title: title) : c,
      ]);

  /// Silinen sohbet, bağlandığı sohbetlerden de düşer.
  Future<void> deleteChat(String id) => _setChats([
        for (final c in _chats)
          if (c.id != id)
            c.linked.contains(id)
                ? c.copyWith(linked: [...c.linked]..remove(id))
                : c,
      ]);

  Day get today => _today();

  // Ekran çizimi aynı planı defalarca ister; veri ve gün aynıysa saklanan.
  Plan? _plan;
  PlanData? _planOf;
  Plan? get plan {
    final d = _data;
    if (d == null) return null;
    final cached = _plan;
    if (cached != null && identical(_planOf, d) && cached.today == today) {
      return cached;
    }
    _planOf = d;
    return _plan = Plan.build(d.inputAt(today), today);
  }

  /// Gün değişmiş olabilir; ekranlar bugüne göre yeniden hesaplansın.
  void refreshDay() => notifyListeners();

  /// Bütün değişiklikler buradan geçer. [exact]: geri alma, olduğu gibi döner.
  Future<void> _set(PlanData changed, {bool exact = false}) async {
    final old = _data;
    final next = old == null
        ? changed
        : exact
            ? changed
            : _logged(_closed(changed, old), old);
    _data = next;
    if (!exact) _followCosts();
    notifyListeners();
    if (old != null) {
      await _prefs.setString(_backupKey, jsonEncode(old.toJson()));
    }
    // Arada yeni bir kayıt geldiyse sonuncusu yazılsın; silindiyse hiç.
    final last = _data;
    if (last == null) return;
    await _prefs.setString(_dataKey, jsonEncode(last.toJson()));
  }

  /// Güvenlik payının kendi hedefi yoksa bir aylık gideri izler.
  void _followCosts() {
    final d = _data!;
    if (!d.goals.any((g) => g.isCushion && g.auto)) return;
    final month = pathFor(facts!)
        .firstWhere((s) => s.kind == StepKind.monthAhead)
        .need;
    final target = month > 0 ? month : 1;
    if (d.goals.any((g) => g.isCushion && g.target != target)) {
      _data = d.copyWith(goals: [
        for (final g in d.goals)
          g.isCushion ? g.copyWith(target: target) : g,
      ]);
    }
  }

  /// Günlük gider eklendi, değişti ya da silindi: bugüne kadarki payı olduğu
  /// gibi kapanır, yenisi bugünden başlar. Geçmiş günler yeni tutarla
  /// yeniden hesaplanmaz.
  PlanData _closed(PlanData next, PlanData old) {
    if (next.asOf != old.asOf || next.currency != old.currency) return next;
    if (identical(next.living, old.living) &&
        identical(next.cards, old.cards)) {
      return next;
    }
    var spends = next.spends;
    var id = _nextId();
    for (final s in spends) {
      if (s.id >= id) id = s.id + 1;
    }
    final living = [...next.living];
    void put(Living x) => living[living.indexWhere((y) => y.id == x.id)] = x;
    for (final x in old.living) {
      final y = next.living.where((y) => y.id == x.id).firstOrNull;
      final was = !old.onCard(x.pay);
      final now = y != null && !next.onCard(y.pay);
      if (y != null &&
          was == now &&
          x.amount == y.amount &&
          x.every == y.every &&
          x.cat == y.cat) {
        continue;
      }
      if (y != null && (was || now)) {
        // Bugünkü payı bakiyenin içindeyse yarından sürer.
        final from = x.since != null && x.since! > today ? x.since! : today;
        put(y.copyWith(since: from, actual: {
          if (y.actual[today] case final int v
              when now && y.every == Every.day)
            today: v,
        }));
      }
      if (!was) continue;
      final since = x.from(old.asOf);
      var gone = x.between(since, today);
      final spent = !now || y.every != Every.day ? x.actual[today] ?? 0 : 0;
      // Payın içinden yazılanlar artık kendi başına sayılır.
      spends = [
        for (final s in spends)
          if (s.id > next.checkAt &&
              s.card == null &&
              s.living &&
              !s.auto &&
              old.planOf(s) == x.id)
            () {
              gone -= s.amount;
              return s.asExtra();
            }()
          else
            s,
        if (gone > 0)
          Spend(
              id: id++,
              day: today,
              amount: gone,
              cat: x.cat,
              living: true,
              auto: true,
              from: since),
        if (spent > 0)
          Spend(
              id: id++,
              day: today,
              amount: spent,
              cat: x.cat,
              living: true,
              auto: true,
              from: today),
      ];
    }
    for (final y in next.living) {
      if (!old.living.any((x) => x.id == y.id)) put(y.copyWith(since: today));
    }
    return next.copyWith(living: living, spends: spends);
  }

  /// "Bugün şu kadar tuttu" denen gider, az önce yazılan bakiyenin içindedir:
  /// bugün bir daha düşmez.
  static List<Living> _included(List<Living> all, Day today) => [
        for (final x in all)
          x.actual.containsKey(today)
              ? x.copyWith(since: today.addDays(1), actual: {
                  for (final e in x.actual.entries)
                    if (e.key != today) e.key: e.value,
                })
              : x,
      ];

  /// Kapanmış paylar bakiye kontrolünde gerçeğiyle değişir.
  static (PlanData, int) _reopened(PlanData d) {
    final est = d.spends.where((s) => s.closed && s.id > d.checkAt).toList();
    if (est.isEmpty) return (d, 0);
    return (
      d.copyWith(spends: [
        for (final s in d.spends)
          if (!est.contains(s)) s,
      ]),
      est.fold<int>(0, (a, s) => a + s.amount),
    );
  }

  /// Bu ödemenin en son yapıldığı gün (son 40 gün); günü değişen fatura aynı
  /// ay ikinci kez sayılmasın.
  Day? lastPaid(String billId) {
    final d = _data!;
    Day? last;
    void see(Day? x) {
      if (x != null &&
          x >= today.addDays(-40) &&
          (last == null || x > last!)) {
        last = x;
      }
    }

    for (final k in [...d.paid.keys, ...d.log.keys]) {
      if (k.startsWith('$billId|')) see(Day.tryParse(k.split('|').last));
    }
    for (final b in plan!.passedBills) {
      if (b.bill.id == billId) see(b.date);
    }
    return last;
  }

  /// Bu tür hesaptan mı, hangi karttan ödeniyorsa oradan günlük gider var mı?
  Living? planFor(Cat cat, String? card) {
    final d = _data!;
    return d.living
        .where((x) =>
            x.cat == cat && (d.onCard(x.pay) ? x.pay : null) == card)
        .firstOrNull;
  }

  /// Bugün [id] gideri [spent] tuttu; yalnızca fark işlenir.
  Future<void> setToday(String id, int spent) => _set(_data!.copyWith(living: [
        for (final x in _data!.living)
          x.id == id && !(x.since != null && x.since! > today)
              ? x.onDay(today, spent)
              : x,
      ]));

  /// Bu değişiklikle hesaptan çıkmış sayılan ödemeleri deftere yazar.
  PlanData _logged(PlanData next, PlanData old) {
    final p = plan!; // _data hâlâ eski veri
    final to = Money.unitOf(next.currency);
    final from = Money.unitOf(old.currency);
    final added = <String, Paid>{};
    final opened = <String, int>{};
    void add(DueBill b) {
      if (next.log.containsKey(b.key) || added.containsKey(b.key)) return;
      var amount = b.bill.amount;
      var rest = amount;
      final card = old.cards.where((c) => c.billId == b.bill.id).firstOrNull;
      if (card != null) {
        opened[card.id] = (opened[card.id] ?? 0) + amount * to ~/ from;
        rest = card
                .dues(b.date.addDays(1), old.loadOf(card))
                .where((x) => x.day == b.date)
                .firstOrNull
                ?.rest ??
            0;
      } else {
        // Birikimle ödenen kısım dahil bütün tutar.
        amount = old.bills
                .where((x) => x.id == b.bill.id)
                .firstOrNull
                ?.amount ??
            amount;
        rest = amount;
      }
      added[b.key] = Paid(
              b.date < today ? b.date : today, b.bill.name, amount, rest)
          .scaled(to, from);
    }

    p.passedBills.forEach(add);
    for (final period in p.periods) {
      for (final b in period.bills) {
        if (next.paid.containsKey(b.key)) add(b);
      }
    }
    final since = today.addDays(-400);
    if (added.isEmpty && next.log.values.every((x) => x.day >= since)) {
      return next;
    }
    return next.copyWith(
      log: {
        for (final e in next.log.entries)
          if (e.value.day >= since) e.key: e.value,
        ...added,
      },
      cards: [
        for (final c in next.cards)
          opened[c.id] == null ? c : c.freed(opened[c.id]!),
      ],
    );
  }

  /// Kartta şu an kullanılabilir limit; null: limit yazılmadı.
  int? leftOn(CreditCard c) {
    if (c.limit == 0) return null;
    var left = c.free;
    // Vadesi geçen kart ödemesi limiti açar.
    for (final b in plan!.passedBills) {
      if (b.bill.id == c.billId && !_data!.log.containsKey(b.key)) {
        left += b.bill.amount;
      }
    }
    return left > c.limit ? c.limit : left;
  }

  Map<String, int> get cardsLeft => {
        for (final c in _data?.cards ?? const <CreditCard>[])
          if (leftOn(c) case final int v) c.id: v,
      };

  /// Ödenmeyi bekleyen faturalar: her birinin sıradaki günü. Kartla
  /// ödenenlerde bir hafta geçmişe de bakılır; ödendiği varsayılmaz.
  List<DueBill> get billsAhead {
    final d = _data!;
    final start = flowSource!.start;
    final list = <DueBill>[];
    for (final b in d.bills) {
      final back = today.addDays(-7);
      final from = !d.cardPaid(b)
          ? today
          : back > start
              ? back
              : start;
      for (final day in b.due.between(from, today.addDays(35))) {
        if (b.last != null && day > b.last!) break;
        final due = DueBill(b, day);
        if (d.paid.containsKey(due.key) || d.log.containsKey(due.key)) continue;
        list.add(due);
        break;
      }
    }
    return list..sort((a, b) => a.date.compareTo(b.date));
  }

  /// Günü gelmiş ama geldiği söylenmemiş gelirler (bu dönem, son on gün).
  List<DueBill> get incomesDue {
    final d = _data!;
    final start = d.cycleStart ?? d.asOf;
    final back = today.addDays(-10);
    return [
      for (final x in d.incomes)
        for (final day in x.due
            .between(back > start ? back : start, today.addDays(1)))
          if ((x.last == null || day <= x.last!) &&
              !d.got.containsKey(DueBill.keyOf(x.id, day)))
            DueBill(x, day),
    ]..sort((a, b) => a.date.compareTo(b.date));
  }

  /// Gelir geldi: şimdi bakiyeye eklenir.
  Future<void> receive(DueBill x, int amount) {
    final d = _data!;
    if (d.got.containsKey(x.key)) return Future.value();
    return _set(d.copyWith(
      balance: d.balance + amount,
      got: {...d.got, x.key: amount},
    ));
  }

  /// Yazılan bakiyenin içinde olan gelirler.
  static Map<String, int> _arrived(
      PlanData d, List<DueBill> due, Set<String> keys, Day today) {
    final since = today.addDays(-400);
    return {
      for (final e in d.got.entries)
        if (Day.tryParse(e.key.split('|').last) case final Day day
            when day >= since)
          e.key: e.value,
      for (final x in due)
        if (keys.contains(x.key)) x.key: x.bill.amount,
    };
  }

  static int _arrivedSum(List<DueBill> due, Set<String> keys) => due
      .where((x) => keys.contains(x.key))
      .fold(0, (sum, x) => sum + x.bill.amount);

  static const _backupApp = 'saldovero';

  /// Yedek dosyasının içeriği.
  String? exportText() => _data == null
      ? null
      : jsonEncode({'app': _backupApp, 'v': 1, 'plan': _data!.toJson()});

  /// Yedeği açar; dosya geçersizse hiçbir şey değişmez ve false döner.
  Future<bool> importText(String text) async {
    try {
      final j = jsonDecode(text);
      if (j is! Map || j['app'] != _backupApp || j['plan'] is! Map) {
        return false;
      }
      final d = PlanData.tryParse(jsonEncode(j['plan']));
      if (d == null ||
          !supportedCurrencies.contains(d.currency) ||
          d.paycheck <= 0 ||
          d.paycheck > Money.maxAmount ||
          d.balance.abs() > Money.maxAmount) {
        return false;
      }
      Plan.build(d.inputAt(today), today);
      final old = _data;
      _data = d;
      _plan = null;
      try {
        // Ekranların isteyeceği her şey gerçekten hesaplanabiliyor mu?
        tipsFor(facts!);
        flowSource;
        billsAhead;
      } catch (_) {
        _data = old;
        _plan = null;
        return false;
      }
      if (old != null) {
        await _prefs.setString(_backupKey, jsonEncode(old.toJson()));
      }
      await _prefs.setString(_dataKey, jsonEncode(d.toJson()));
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Gün, hafta ve ay analizi için.
  FlowSource? get flowSource {
    final d = _data;
    if (d == null) return null;
    final f = facts!;
    var start = f.cycleStart;
    if (d.cycles.isNotEmpty && d.cycles.first.start < start) {
      start = d.cycles.first.start;
    }
    return FlowSource(
        facts: f,
        start: start,
        checkAt: d.checkAt,
        paid: d.log,
        received: d.received,
        got: d.got);
  }

  Future<void> setReminders(bool on) async {
    _remindersOn = on;
    notifyListeners();
    await _prefs.setBool(_remindersKey, on);
  }

  Future<void> setEconomist(bool on) async {
    _economistOn = on;
    if (on) {
      _insightFailed = null;
    } else {
      _insight = null;
    }
    notifyListeners();
    await _prefs.setBool(_economistKey, on);
    if (!on) await _prefs.remove(_insightKey);
  }

  /// Bu faturanın ödenecek bir günü var mı?
  bool canPay(String billId) =>
      [...billsAhead, ...plan!.upcomingBills].any((b) => b.bill.id == billId);

  /// Analiz için bütün veriler; borçlar bugünkü haliyle.
  Facts? get facts {
    final d = _data;
    if (d == null) return null;
    return Facts(
      plan: plan!,
      bills: d.bills,
      living: d.living,
      debts: [
        for (final x in d.debts)
          if (x.owedAt(today) case final left when left > 0)
            x.copyWith(owed: left, asOf: today),
      ],
      cards: d.cards,
      goals: d.goals,
      lowPay: d.lowPay,
      lateIncomes: incomesDue,
      spends: d.spends,
      cycles: d.cycles,
      cycleStart: d.cycleStart ?? d.asOf,
      lastDiff: d.lastDiff,
    );
  }

  /// Bu dönemde şimdiye kadar çıkan ödemeler.
  int get billsSoFar => _data == null ? 0 : _billsOut(_data!, const {});

  /// Kurulum ve "rakamlarımı değiştir". Bakiye bugünün bakiyesidir.
  /// Maaş düzeni değişmediyse [pay] kayıttakiyle aynı nesnedir; böylece
  /// ayın 31'i ve gecikme bilgisi korunur.
  Future<void> saveSetup({
    required String currency,
    required int balance,
    required int paycheck,
    required Recurrence pay,
    List<Living>? living,
    int essentialsPerWeek = 0,
    required List<Bill> bills,
    List<CreditCard>? cards,
    List<Bill>? incomes,
  }) {
    final old = _data?.scaled(
        Money.unitOf(currency), Money.unitOf(_data!.currency));
    // Bakiye değişmediyse dönem ortasındaki sayımı bozma.
    final sameBalance = old != null &&
        plan!.inAccount == balance &&
        _data!.currency == currency &&
        !plan!.paydayDue;
    final PlanData base;
    if (sameBalance) {
      base = _settlePassed(old);
    } else if (old != null) {
      base = old.copyWith(
        currency: currency,
        balance: balance,
        asOf: today,
        billsPaid: _data!.currency == currency
            ? _billsOut(_data!, const {})
            : old.billsPaid,
        paid: {for (final k in _keepFrom(old.paid, today).keys) k: 0},
        checkAt: _nextId(),
        lastDiff: 0,
      );
    } else {
      base = PlanData(
        currency: currency,
        balance: balance,
        asOf: today,
        paycheck: paycheck,
        pay: pay,
        nextPay: pay.anchor,
        cycleStart: today,
      );
    }
    final samePay = old != null && identical(old.pay, pay);
    return _set(_renamePaid(base.copyWith(
      cards: cards,
      incomes: incomes,
      paycheck: paycheck,
      lowPay: 0,
      pay: pay,
      nextPay: samePay ? old.nextPay : pay.anchor,
      delayedTo: () => samePay ? old.delayedTo : null,
      pays: samePay ? old.pays : const {},
      raises: {
        if (samePay)
          for (final e in old.raises.entries)
            if (e.key > old.nextPay) e.key: e.value,
      },
      living: living ?? weeklyLiving(essentialsPerWeek),
      bills: bills,
    )));
  }

  /// Ödeme karta çevrildiyse "ödendi" işareti de onunla gider.
  static PlanData _renamePaid(PlanData d) {
    final moved = {
      for (final c in d.cards)
        if (!d.bills.any((b) => b.id == c.id)) c.id,
    };
    if (moved.isEmpty) return d;
    return d.copyWith(paid: {
      for (final e in d.paid.entries)
        moved.contains(e.key.split('|').first)
            ? '${CreditCard.prefix}${e.key}'
            : e.key: e.value,
    });
  }

  /// "Neyle ödüyorsun?" cevabı, cevapsız bütün giderlere yazılır.
  /// [pay]: [Living.cash] ya da kart kimliği. Kart henüz sıradan bir ödeme
  /// olarak yazılıysa karta benzeyen ödemeler karta çevrilir.
  Future<void> payWith(String pay) {
    var d = _settlePassed(_data!);
    if (pay != Living.cash && !d.cards.any((c) => c.id == pay)) {
      final turn = [
        for (final b in d.bills)
          if (b.id == pay || likelyCards([b]).isNotEmpty) b,
      ];
      d = _renamePaid(d.copyWith(
        bills: [
          for (final b in d.bills)
            if (!turn.contains(b)) b,
        ],
        cards: [
          ...d.cards,
          for (final b in turn)
            cardFromBill(b, today, defaultCloseDays(d.currency)),
        ],
        goals: [
          for (final g in d.goals)
            if (!turn.any((b) => g.id == 'bill:${b.id}')) g,
        ],
      ));
    }
    return _set(d.copyWith(living: [
      for (final x in d.living) x.pay == null ? x.copyWith(pay: () => pay) : x,
    ]));
  }

  Future<void> saveCard(CreditCard card) {
    // Önce geçmiş ödemeler işlenir ki yazılan limit yeniden değişmesin.
    final d = _logged(_settlePassed(_data!), _data!);
    return _set(d.copyWith(
        cards: _upsert(d.cards, card, (x) => x.id)));
  }

  /// Bankada görünen kullanılabilir limit; hesap oradan sürer.
  Future<void> setFree(String id, int amount) {
    final d = _logged(_settlePassed(_data!), _data!);
    return _set(d.copyWith(cards: [
      for (final c in d.cards)
        c.id == id
            ? c.copyWith(
                free: amount > c.limit ? c.limit : amount, limitAt: today)
            : c,
    ]));
  }

  /// Kart silinince ona yazılı giderler için yeniden sorulur.
  Future<void> removeCard(String id) {
    final d = _settlePassed(_data!);
    return _set(d.copyWith(
      cards: d.cards.where((x) => x.id != id).toList(),
      living: [
        for (final x in d.living)
          x.pay == id ? x.copyWith(pay: () => null) : x,
      ],
      bills: [
        for (final b in d.bills)
          b.pay == id ? b.copyWith(pay: () => null) : b,
      ],
    ));
  }

  /// Kesilen ekstrenin gerçek tutarı.
  Future<void> setStatement(String id, int amount) {
    final d = _settlePassed(_data!);
    final c = d.cards.where((x) => x.id == id).firstOrNull;
    final day = c?.waiting(today);
    if (c == null || day == null) return Future.value();
    final close = c.closeOf(day);
    final before =
        c.due.between(c.statementDue, day).lastOrNull ?? day.addDays(-30);
    // Tek tek girilmiş harcamalar olağan aya sayılmaz.
    final known = d.loadOf(c).extra(c.closeOf(before), close);
    final next = c.copyWith(
      statement: amount,
      statementDue: day,
      asOf: today,
      base: amount > known ? amount - known : 0,
      past: day == c.statementDue
          ? c.past
          : [c.base < 0 ? c.statement : c.base, ...c.past].take(2).toList(),
      seen: _nextId(),
    );
    return _set(d.copyWith(cards: _upsert(d.cards, next, (x) => x.id)));
  }

  /// [key] maaş gününün tutarı; [onward]: o günden sonraki bütün maaşlar.
  Future<void> setPay(Day key, int amount, {required bool onward}) {
    final d = _data!;
    final pays = {...d.pays}..remove(key);
    if (onward) {
      return _set(d.copyWith(pays: pays, lowPay: 0, raises: {
        for (final e in d.raises.entries)
          if (e.key < key) e.key: e.value,
        key: amount,
      }));
    }
    if (plan!.input.rateAt(key) != amount) pays[key] = amount;
    return _set(d.copyWith(pays: pays));
  }

  /// Olağan (en düşük) maaş.
  Future<void> setBasePay(int amount) => _set(_data!.copyWith(
        paycheck: amount,
        lowPay: 0,
        raises: {
          for (final e in _data!.raises.entries)
            if (e.key > _data!.nextPay) e.key: e.value,
        },
      ));

  Future<void> removeBill(String id) {
    final d = _settlePassed(_data!);
    return _set(d.copyWith(
      bills: d.bills.where((b) => b.id != id).toList(),
      goals: d.goals.where((g) => g.id != 'bill:$id').toList(),
    ));
  }

  Future<void> saveBill(Bill bill) {
    final d = _settlePassed(_data!);
    return _set(d.copyWith(bills: _upsert(d.bills, bill, (x) => x.id)));
  }

  Future<void> saveIncome(Bill income) => _set(_data!.copyWith(
      incomes: _upsert(_data!.incomes, income, (x) => x.id)));

  Future<void> removeIncome(String id) => _set(_data!
      .copyWith(incomes: _data!.incomes.where((x) => x.id != id).toList()));

  Future<void> saveLiving(Living item) {
    final d = _data!;
    return _set(
        d.copyWith(living: _upsert(d.living, item, (x) => x.id)));
  }

  Future<void> removeLiving(String id) => _set(_data!
      .copyWith(living: _data!.living.where((x) => x.id != id).toList()));

  /// Vadesi geçen ödemeleri bakiyeye işler. Fatura sonradan değişse ya da
  /// silinse bile ödenmiş para geri gelmez.
  PlanData _settlePassed(PlanData d) {
    final passed = Plan.build(d.inputAt(today), today).passedBills;
    if (passed.isEmpty) return d;
    return d.copyWith(
      balance:
          d.balance - passed.fold<int>(0, (sum, b) => sum + b.bill.amount),
      paid: {...d.paid, for (final b in passed) b.key: b.bill.amount},
    );
  }

  /// Ödemesi yapılan büyük fatura için biriken para harcanmış olur.
  PlanData _settleGoals(PlanData next, PlanData old, Set<String> keys) {
    if (old.goals.every((g) => !g.id.startsWith('bill:'))) return next;
    final goals = <Goal>[];
    for (final g in next.goals) {
      final bill = old.bills.where((b) => 'bill:${b.id}' == g.id).firstOrNull;
      if (bill == null) {
        goals.add(g);
        continue;
      }
      final done = bill.due.between(old.asOf, today).isNotEmpty ||
          keys.any((k) => k.startsWith('${bill.id}|'));
      if (!done) {
        goals.add(g);
      } else if (bill.due.repeat == Repeat.yearly) {
        goals.add(g.copyWith(saved: 0));
      }
    }
    return next.copyWith(goals: goals);
  }

  /// Artan harcama kimliği (mikrosaniye).
  int _nextId() {
    final now = DateTime.now().microsecondsSinceEpoch;
    final d = _data;
    if (d == null) return now;
    var last = d.checkAt;
    for (final s in d.spends) {
      if (s.id > last) last = s.id;
    }
    return now > last ? now : last + 1;
  }

  /// Bu dönemde bakiyeden çıkmış ödemeler; [keys]: şimdi "ödendi" denenler.
  int _billsOut(PlanData d, Set<String> keys) {
    final p = Plan.build(d.inputAt(today), today);
    return d.billsPaid +
        p.passedBills.fold<int>(0, (sum, b) => sum + b.bill.amount) +
        d.paid.values.fold<int>(0, (sum, v) => sum + v) +
        _amountOf(p, keys);
  }

  static int _amountOf(Plan p, Set<String> keys) {
    var total = 0;
    for (final period in p.periods) {
      for (final b in period.bills) {
        if (keys.contains(b.key)) total += b.bill.amount;
      }
    }
    return total;
  }

  /// Beklenen ile gerçek bakiye arasındaki farkı geçmişe yazar:
  /// önce günlük giderlere, kalanı "kontroller arasında".
  (List<Spend>, int) _reconcile(
      PlanData d, int expected, int living, int actual) {
    final gone = expected - actual;
    final diff = living - gone;
    if (gone <= 0) return (d.spends, diff);
    final onLiving = gone < living ? gone : living;
    final other = gone - onLiving;
    final id = _nextId();
    final list = [
      ...d.spends,
      if (onLiving > 0)
        Spend(
            id: id,
            day: today,
            amount: onLiving,
            cat: Cat.auto,
            living: true,
            auto: true,
            from: d.asOf),
      if (other > 0)
        Spend(
            id: id + 1,
            day: today,
            amount: other,
            cat: Cat.auto,
            auto: true,
            from: d.asOf),
    ];
    return (list, diff);
  }

  /// Yaklaşık bir yıl; kayıt büyümesin.
  static List<Spend> _trim(List<Spend> list, Day today) {
    final from = today.addDays(-400);
    final kept = list.where((s) => s.day >= from).toList();
    return kept.length > 3000 ? kept.sublist(kept.length - 3000) : kept;
  }

  /// Kullanıcı hesabındaki parayı yazdı. [alreadyPaid]: bu bakiyeden çoktan
  /// çıkmış yaklaşan ödemeler.
  /// [arrived]: bu bakiyenin içinde olan diğer gelirler.
  Future<void> setBalance(int balance,
      {Set<String> alreadyPaid = const {}, Set<String> arrived = const {}}) {
    final due = incomesDue;
    final (d, closed) = _reopened(_data!);
    final p = plan!;
    final kept = _keepFrom(d.paid, today);
    final (spends, diff) = _reconcile(
        d,
        p.accountNow +
            closed +
            _arrivedSum(due, arrived) -
            _amountOf(p, alreadyPaid),
        p.livingSoFar + closed,
        balance);
    final next = d.copyWith(
      balance: balance,
      asOf: today,
      living: _included(d.living, today),
      billsPaid: _billsOut(d, alreadyPaid),
      spends: _trim(spends, today),
      lastDiff: diff,
      got: _arrived(d, due, arrived, today),
      paid: {
        for (final key in kept.keys) key: 0,
        for (final key in alreadyPaid) key: 0,
      },
    );
    return _set(_settleGoals(
        next.copyWith(checkAt: _lastId(next)), d, alreadyPaid));
  }

  int _lastId(PlanData d) => d.spends.isEmpty
      ? _nextId()
      : [_nextId(), d.spends.last.id].reduce((a, b) => a > b ? a : b);

  /// Maaş geldi (erken de gelmiş olabilir): yeni dönem, kullanıcının
  /// doğruladığı bakiyeyle başlar. Birikim payı burada kenara ayrılır.
  Future<void> confirmPayday(int balance,
      {Set<String> alreadyPaid = const {},
      Set<String> arrived = const {},
      int? received}) {
    final due = incomesDue;
    final (d, closed) = _reopened(_data!);
    final p = plan!;
    final usual = p.input.payFor(d.nextPay);
    final got = received ?? usual;
    final day = today > d.nextPay ? today : d.nextPay;
    final next = d.pay.firstAfter(day);
    final open = p.paydayDue ? p.estimatedLiving : p.livingSoFar;
    final living = open + closed;
    final expected = closed +
        (p.paydayDue
            ? p.estimatedBalance + open + got - usual
            : p.accountNow + got);
    final (spends, _) = _reconcile(
        d,
        expected + _arrivedSum(due, arrived) - _amountOf(p, alreadyPaid),
        living,
        balance);
    var fresh = d.copyWith(
      balance: balance,
      asOf: today,
      living: _included(d.living, today),
      nextPay: next ?? day.addDays(14),
      paycheck: p.input.rateAt(day),
      raises: {
        for (final e in d.raises.entries)
          if (e.key > day) e.key: e.value,
      },
      pays: {
        for (final e in d.pays.entries)
          if (e.key > day) e.key: e.value,
      },
      received: {
        for (final e in d.received.entries)
          if (e.key >= today.addDays(-400)) e.key: e.value,
        today: got,
      },
      lowPay: got < usual && (d.lowPay == 0 || got < d.lowPay) ? got : null,
      delayedTo: () => null,
      got: _arrived(d, due, arrived, today),
      spends: _trim(spends, today),
      cycleStart: today,
      billsPaid: 0,
      lastDiff: 0,
      paid: {
        for (final key in _keepFrom(d.paid, today).keys) key: 0,
        for (final key in alreadyPaid) key: 0,
      },
      accepted: d.accepted.where((x) => x > day).toList(),
      // Geçmişte kalan tek seferlik ödemeler listeden çıkar.
      bills: d.bills
          .where((b) =>
              b.due.repeat != Repeat.once || b.due.anchor >= today)
          .toList(),
    );
    fresh = _settleGoals(fresh, d, alreadyPaid);
    // Birikim: yalnızca bu dönemin faturalarından artan paradan.
    var room = Plan.build(fresh.inputAt(today), today).current.room;
    var moved = 0;
    var put = 0;
    final goals = <Goal>[];
    for (final g in fresh.goals) {
      var take = g.perPay < g.remaining ? g.perPay : g.remaining;
      if (take > room) take = room > 0 ? room : 0;
      room -= take;
      put += take;
      if (!g.inAccount) moved += take;
      goals.add(g.copyWith(saved: g.saved + take));
    }
    final start = d.cycleStart ?? d.asOf;
    fresh = fresh.copyWith(
      balance: balance - moved,
      goals: goals,
      cycles: [
        ...d.cycles.length > 60 ? d.cycles.sublist(1) : d.cycles,
        if (start < today)
          Cycle(
              start: start,
              end: today,
              bills: _billsOut(d, alreadyPaid),
              saved: put),
      ],
    );
    return _set(fresh.copyWith(checkAt: _lastId(fresh)));
  }

  Future<void> payIsLate() =>
      _set(_data!.copyWith(delayedTo: () => today.addDays(1)));

  /// [essentials]: kişi "bu, günlük giderimin içinden" dedi. Yoksa harcama,
  /// adı bir günlük giderle aynı olsa da serbest paradan düşer. [card]: kartla yapıldı;
  /// hesaptan para çıkmaz, kartın ödemesine eklenir. [parts] > 1: her ekstreye
  /// bir taksit.
  Future<void> spend(int amount,
      {required bool essentials,
      Cat cat = Cat.other,
      String? card,
      int parts = 1,
      String? note,
      String? word}) {
    if (amount <= 0) return Future.value();
    final d = word == null ? _data! : _learn(_data!, word, cat);
    if (card != null) {
      final id = _nextId();
      return _set(_use(d, card, amount).copyWith(spends: [
        ...d.spends,
        for (var i = 0; i < parts; i++)
          Spend(
              id: id + i,
              day: i == 0
                  ? today
                  : Day.clamped(today.year, today.month + i, today.day),
              amount: (amount + parts - 1) ~/ parts,
              cat: cat,
              living: essentials,
              card: card,
              note: note),
      ]));
    }
    final spends = [
      ...d.spends,
      Spend(
          id: _nextId(),
          day: today,
          amount: amount,
          cat: cat,
          living: essentials,
          plan: essentials ? planFor(cat, null)?.id : null,
          note: note),
    ];
    return _set(d.copyWith(spends: spends));
  }

  static PlanData _learn(PlanData d, String word, Cat cat) {
    if (cat == Cat.other || d.words[word] == cat.name) return d;
    final words = {...d.words}..remove(word);
    while (words.length >= 300) {
      words.remove(words.keys.first);
    }
    return d.copyWith(words: {...words, word: cat.name});
  }

  /// Karttan [amount] kadar limit kullanır.
  static PlanData _use(PlanData d, String card, int amount) => d.copyWith(
        cards: [
          for (final c in d.cards) c.id == card ? c.freed(-amount) : c,
        ],
      );

  /// Yanlış giriş: son kontrolden sonraysa para da geri gelir.
  Future<void> removeSpend(Spend s) {
    var d = _data!;
    if (!d.spends.any((x) => x.id == s.id)) return Future.value();
    if (s.card case final String card when !s.counted) {
      d = _use(d, card, -s.amount);
    }
    if (s.bill case final String key) {
      d = d.copyWith(
        log: {...d.log}..remove(key),
        paid: {...d.paid}..remove(key),
      );
    }
    return _set(d.copyWith(
      spends: d.spends.where((x) => x.id != s.id).toList(),
    ));
  }

  /// Yazılmış harcamayı düzeltir; günü ve sırası değişmez.
  Future<void> editSpend(Spend s,
      {required int amount,
      required Cat cat,
      String? card,
      String? note,
      bool inside = false}) async {
    if (amount <= 0 || !_data!.spends.any((x) => x.id == s.id)) return;
    await removeSpend(s);
    var d = _data!;
    final counted = s.counted && card == s.card;
    final living = inside && planFor(cat, card) != null;
    if (card != null && !counted) d = _use(d, card, amount);
    await _set(d.copyWith(
      spends: [
        ...d.spends,
        Spend(
            id: s.id,
            day: s.day,
            amount: amount,
            cat: cat,
            living: living,
            plan: !living || card != null
                ? null
                : s.plan != null && s.cat == cat
                    ? s.plan
                    : planFor(cat, null)?.id,
            card: card,
            note: note,
            counted: counted),
      ]..sort((a, b) => a.id.compareTo(b.id)),
    ));
  }

  static List<T> _upsert<T>(List<T> list, T item, String Function(T) id) {
    final i = list.indexWhere((x) => id(x) == id(item));
    return i < 0 ? [...list, item] : ([...list]..[i] = item);
  }

  /// Geçmişte kalan taksitler önce bakiyeye işlenir ki değişince geri gelmesin.
  Future<void> saveDebt(Debt debt) {
    final d = _settlePassed(_data!);
    return _set(d.copyWith(debts: _upsert(d.debts, debt, (x) => x.id)));
  }

  Future<void> removeDebt(String id) {
    final d = _settlePassed(_data!);
    return _set(
        d.copyWith(debts: d.debts.where((x) => x.id != id).toList()));
  }

  Future<void> saveGoal(Goal goal) =>
      _set(_data!.copyWith(goals: _upsert(_data!.goals, goal, (x) => x.id)));

  Future<void> removeGoal(String id) => _set(_data!
      .copyWith(goals: _data!.goals.where((x) => x.id != id).toList()));

  /// Borca bir kerelik fazladan ödeme.
  Future<void> payExtra(String debtId, int amount) {
    final d = _settlePassed(_data!);
    final debt = d.debts.where((x) => x.id == debtId).firstOrNull;
    if (debt == null) return Future.value();
    final left = debt.owedAt(today) - amount;
    return _set(d.copyWith(
      balance: d.balance - amount,
      billsPaid: d.billsPaid + amount,
      log: {
        ...d.log,
        'debt:$debtId|$today|${_nextId()}':
            Paid(today, debt.name, amount, amount),
      },
      debts: left <= 0
          ? d.debts.where((x) => x.id != debtId).toList()
          : _upsert(
              d.debts, debt.copyWith(owed: left, asOf: today), (x) => x.id),
    ));
  }

  /// Geri alma için tam kopya.
  Future<void> restore(PlanData previous) => _set(previous, exact: true);

  /// Fatura ödendi. [amount]: gerçek tutar. [card]: kartla ödendiyse para
  /// hesaptan çıkmaz, kartın limitinden düşer.
  /// [counted]: kartın yazılan limiti bunu zaten içeriyor.
  Future<void> markPaid(DueBill due,
      {int? amount, String? card, bool counted = false}) {
    final d = _data!;
    if (d.paid.containsKey(due.key) || d.log.containsKey(due.key)) {
      return Future.value();
    }
    final real = d.bills.where((b) => b.id == due.bill.id).firstOrNull;
    final paid = amount ?? due.bill.amount;
    final whole = amount ?? real?.amount ?? paid;
    final day = due.date < today ? due.date : today;
    final log = CreditCard.isCardBill(due.bill)
        ? d.log // kart ödemesini defter kendisi yazar
        : {...d.log, due.key: Paid(day, due.bill.name, whole, whole)};
    final PlanData next;
    if (card == null) {
      next = d.copyWith(
        balance: d.balance - paid,
        paid: {...d.paid, due.key: paid},
        log: log,
      );
    } else {
      next = (counted ? d : _use(d, card, paid)).copyWith(
        paid: {...d.paid, due.key: 0},
        log: log,
        spends: [
          ...d.spends,
          Spend(
              id: _nextId(),
              day: today,
              amount: paid,
              cat: Cat.other,
              // Olağan ekstrede olmayan ödeme kart ödemesini büyütür.
              living: counted || d.cardPaid(real ?? due.bill),
              counted: counted,
              card: card,
              bill: due.key),
        ],
      );
    }
    return _set(_settleGoals(next, d, {due.key}));
  }

  Future<void> hold(Day gap) {
    final d = _data!;
    if (d.accepted.contains(gap)) return Future.value();
    return _set(d.copyWith(accepted: [...d.accepted, gap]));
  }

  Future<void> undoHold(Day gap) {
    final d = _data!;
    return _set(
        d.copyWith(accepted: d.accepted.where((x) => x != gap).toList()));
  }

  Future<void> eraseAll() async {
    _data = null;
    _remindersOn = null;
    _economistOn = null;
    _insight = null;
    _insightFailed = null;
    _chats = const [];
    notifyListeners();
    await _prefs.remove(_chatsKey);
    await _prefs.remove(_dataKey);
    await _prefs.remove(_backupKey);
    await _prefs.remove(_remindersKey);
    await _prefs.remove(_economistKey);
    await _prefs.remove(_insightKey);
  }

  static Map<String, int> _keepFrom(Map<String, int> paid, Day day) => {
        for (final e in paid.entries)
          if (Day.tryParse(e.key.split('|').last) case final Day d
              when d >= day)
            e.key: e.value,
      };
}

/// Ekonomistin bir güne ait sözü. [raw] kayıt kodlarıyla, ertesi gün aynı şeyi
/// söylememesi için.
class Insight {
  const Insight({
    required this.day,
    required this.lang,
    required this.raw,
    required this.text,
    this.stamp = '',
    this.asks = 1,
  });

  /// Söylendiği andaki planın izi; plan değişince söz yenilenir.
  final String stamp;

  /// Bugün kaçıncı söz.
  final int asks;

  final Day day;
  final String lang;
  final String raw;
  final String text;

  Map<String, Object?> toJson() =>
      {
        'day': '$day', 'lang': lang, 'raw': raw, 'text': text, //
        'stamp': stamp, 'asks': asks,
      };

  static Insight? tryParse(String? s) {
    if (s == null) return null;
    try {
      final j = jsonDecode(s);
      if (j is! Map) return null;
      final day = Day.tryParse(j['day']);
      if (day == null ||
          j['lang'] is! String ||
          j['raw'] is! String ||
          j['text'] is! String) {
        return null;
      }
      return Insight(
        day: day,
        lang: j['lang'] as String,
        raw: j['raw'] as String,
        text: j['text'] as String,
        stamp: j['stamp'] is String ? j['stamp'] as String : '',
        asks: j['asks'] is int ? j['asks'] as int : 1,
      );
    } on FormatException {
      return null;
    }
  }
}
