import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../engine/day.dart';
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
    this.essentialsPerWeek = 0,
    this.spentEssentials = 0,
    this.spentOther = 0,
    this.bills = const [],
    this.paid = const {},
    this.accepted = const [],
  });

  final String currency;
  final int balance;
  final Day asOf;
  final int paycheck;
  final Recurrence pay;
  final Day nextPay;
  final Day? delayedTo;
  final int essentialsPerWeek;
  final int spentEssentials;
  final int spentOther;
  final List<Bill> bills;

  /// Ödeme anahtarı → bakiyeden bizim düştüğümüz tutar (0: kullanıcı zaten
  /// düşülmüş bakiyeyi yazdı).
  final Map<String, int> paid;
  final List<Day> accepted;

  PlanInput get input => PlanInput(
        balance: balance,
        asOf: asOf,
        paycheck: paycheck,
        pay: pay,
        nextPay: nextPay,
        delayedTo: delayedTo,
        essentialsPerWeek: essentialsPerWeek,
        spentEssentials: spentEssentials,
        spentOther: spentOther,
        bills: bills,
        paid: paid.keys.toSet(),
        accepted: accepted,
        unit: Money.unitOf(currency),
      );

  PlanData copyWith({
    String? currency,
    int? balance,
    Day? asOf,
    int? paycheck,
    Recurrence? pay,
    Day? nextPay,
    Day? Function()? delayedTo,
    int? essentialsPerWeek,
    int? spentEssentials,
    int? spentOther,
    List<Bill>? bills,
    Map<String, int>? paid,
    List<Day>? accepted,
  }) =>
      PlanData(
        currency: currency ?? this.currency,
        balance: balance ?? this.balance,
        asOf: asOf ?? this.asOf,
        paycheck: paycheck ?? this.paycheck,
        pay: pay ?? this.pay,
        nextPay: nextPay ?? this.nextPay,
        delayedTo: delayedTo == null ? this.delayedTo : delayedTo(),
        essentialsPerWeek: essentialsPerWeek ?? this.essentialsPerWeek,
        spentEssentials: spentEssentials ?? this.spentEssentials,
        spentOther: spentOther ?? this.spentOther,
        bills: bills ?? this.bills,
        paid: paid ?? this.paid,
        accepted: accepted ?? this.accepted,
      );

  Map<String, Object?> toJson() => {
        'currency': currency,
        'balance': balance,
        'asOf': '$asOf',
        'paycheck': paycheck,
        'pay': pay.toJson(),
        'nextPay': '$nextPay',
        if (delayedTo != null) 'delayedTo': '$delayedTo',
        'essentialsPerWeek': essentialsPerWeek,
        'spentEssentials': spentEssentials,
        'spentOther': spentOther,
        'bills': [for (final b in bills) b.toJson()],
        'paid': paid,
        'accepted': [for (final d in accepted) '$d'],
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
    if (json is! Map) return null;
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
    return PlanData(
      currency: currency,
      balance: balance,
      asOf: asOf,
      paycheck: paycheck,
      pay: pay,
      nextPay: nextPay,
      delayedTo: Day.tryParse(json['delayedTo']),
      essentialsPerWeek: nonNegative(json['essentialsPerWeek']),
      spentEssentials: nonNegative(json['spentEssentials']),
      spentOther: nonNegative(json['spentOther']),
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

/// Uygulamanın tek durum kaynağı.
class PlanStore extends ChangeNotifier {
  PlanStore(this._prefs, {Day Function()? today})
      : _today = today ?? Day.today {
    _data = PlanData.tryParse(_prefs.getString(_dataKey));
    _remindersOn = _prefs.getBool(_remindersKey);
  }

  static const _dataKey = 'plan_v1';
  static const _remindersKey = 'reminders';

  final SharedPreferences _prefs;
  final Day Function() _today;

  PlanData? _data;
  PlanData? get data => _data;

  /// null: henüz sorulmadı.
  bool? _remindersOn;
  bool? get remindersOn => _remindersOn;

  Day get today => _today();
  Plan? get plan => _data == null ? null : Plan.build(_data!.input, today);

  /// Gün değişmiş olabilir; ekranlar bugüne göre yeniden hesaplansın.
  void refreshDay() => notifyListeners();

  Future<void> _set(PlanData next) async {
    _data = next;
    notifyListeners();
    await _prefs.setString(_dataKey, jsonEncode(next.toJson()));
  }

  Future<void> setReminders(bool on) async {
    _remindersOn = on;
    notifyListeners();
    await _prefs.setBool(_remindersKey, on);
  }

  /// Kurulum ve "rakamlarımı değiştir". Bakiye bugünün bakiyesidir.
  /// Maaş düzeni değişmediyse [pay] kayıttakiyle aynı nesnedir; böylece
  /// ayın 31'i ve gecikme bilgisi korunur.
  Future<void> saveSetup({
    required String currency,
    required int balance,
    required int paycheck,
    required Recurrence pay,
    required int essentialsPerWeek,
    required List<Bill> bills,
  }) {
    final old = _data;
    // Bakiye değişmediyse dönem ortasındaki sayımı bozma.
    final sameBalance = old != null &&
        plan!.accountNow == balance &&
        old.currency == currency &&
        !plan!.paydayDue;
    final base = sameBalance
        ? _settlePassed(old)
        : PlanData(
            currency: currency,
            balance: balance,
            asOf: today,
            paycheck: paycheck,
            pay: pay,
            nextPay: pay.anchor,
            paid: _keepFrom(old?.paid ?? const {}, today),
            accepted: old?.accepted ?? const [],
          );
    final samePay = old != null && identical(old.pay, pay);
    return _set(base.copyWith(
      paycheck: paycheck,
      pay: pay,
      nextPay: samePay ? old.nextPay : pay.anchor,
      delayedTo: () => samePay ? old.delayedTo : null,
      essentialsPerWeek: essentialsPerWeek,
      bills: bills,
    ));
  }

  /// Vadesi geçen ödemeleri bakiyeye işler. Fatura sonradan değişse ya da
  /// silinse bile ödenmiş para geri gelmez.
  PlanData _settlePassed(PlanData d) {
    final passed = Plan.build(d.input, today).passedBills;
    if (passed.isEmpty) return d;
    return d.copyWith(
      balance:
          d.balance - passed.fold<int>(0, (sum, b) => sum + b.bill.amount),
      paid: {...d.paid, for (final b in passed) b.key: b.bill.amount},
    );
  }

  /// Kullanıcı hesabındaki parayı yazdı. [alreadyPaid]: bu bakiyeden çoktan
  /// çıkmış yaklaşan ödemeler.
  Future<void> setBalance(int balance, {Set<String> alreadyPaid = const {}}) {
    final d = _data!;
    final kept = _keepFrom(d.paid, today);
    return _set(d.copyWith(
      balance: balance,
      asOf: today,
      spentEssentials: 0,
      spentOther: 0,
      paid: {
        for (final key in kept.keys) key: 0,
        for (final key in alreadyPaid) key: 0,
      },
    ));
  }

  /// Maaş geldi (erken de gelmiş olabilir): yeni dönem, kullanıcının
  /// doğruladığı bakiyeyle başlar.
  Future<void> confirmPayday(int balance,
      {Set<String> alreadyPaid = const {}}) {
    final d = _data!;
    final received = today > d.nextPay ? today : d.nextPay;
    final next = d.pay.firstAfter(received);
    return _set(d.copyWith(
      balance: balance,
      asOf: today,
      nextPay: next ?? received.addDays(14),
      delayedTo: () => null,
      spentEssentials: 0,
      spentOther: 0,
      paid: {
        for (final key in _keepFrom(d.paid, today).keys) key: 0,
        for (final key in alreadyPaid) key: 0,
      },
      accepted: d.accepted.where((day) => day > received).toList(),
      // Geçmişte kalan tek seferlik ödemeler listeden çıkar.
      bills: d.bills
          .where((b) =>
              b.due.repeat != Repeat.once || b.due.anchor >= today)
          .toList(),
    ));
  }

  Future<void> payIsLate() =>
      _set(_data!.copyWith(delayedTo: () => today.addDays(1)));

  Future<void> spend(int amount, {required bool essentials}) {
    final d = _data!;
    return _set(essentials
        ? d.copyWith(spentEssentials: d.spentEssentials + amount)
        : d.copyWith(spentOther: d.spentOther + amount));
  }

  /// Geri alma için tam kopya.
  Future<void> restore(PlanData previous) => _set(previous);

  /// Fatura erken ödendi: tutar bakiyeden çıkar, serbest para değişmez.
  Future<void> markPaid(DueBill due) {
    final d = _data!;
    if (d.paid.containsKey(due.key)) return Future.value();
    return _set(d.copyWith(
      balance: d.balance - due.bill.amount,
      paid: {...d.paid, due.key: due.bill.amount},
    ));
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
    notifyListeners();
    await _prefs.remove(_dataKey);
    await _prefs.remove(_remindersKey);
  }

  static Map<String, int> _keepFrom(Map<String, int> paid, Day day) => {
        for (final e in paid.entries)
          if (Day.tryParse(e.key.split('|').last) case final Day d
              when d >= day)
            e.key: e.value,
      };
}
