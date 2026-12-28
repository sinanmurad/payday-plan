import 'day.dart';
import 'planner.dart';
import 'recurrence.dart';

/// Harcama türleri. [auto]: bakiye kontrolünde kendiliğinden bulunan.
enum Cat {
  food, transport, eatingOut, smoking, kids, health, home, clothes, fun, //
  subs, other, auto;

  /// Kısılabilir alışkanlıklar; kira ya da ilaç için "azalt" denmez.
  bool get isHabit =>
      this == eatingOut || this == smoking || this == fun || this == subs;

  static Cat parse(Object? v) => Cat.values.asNameMap()[v] ?? Cat.other;
}

enum Every { day, week, month }

bool _isAmount(Object? v) => v is int && v > 0;
int _count(Object? v) => v is int && v > 0 ? v : 0;

/// Sürekli yapılan harcama: sigara günde 130, market haftada 1.500.
class Living {
  const Living({
    required this.id,
    required this.name,
    required this.cat,
    required this.amount,
    required this.every,
    this.pay,
    this.since,
    this.actual = const {},
  });

  /// Bu haliyle hangi günden beri geçerli; null: baştan beri. Sonradan eklenen
  /// ya da değişen gider, geçmiş günler için para düşmez.
  final Day? since;

  /// "Bugün farklı tuttu": gün → o gün gerçekten harcanan (0: hiç).
  final Map<Day, int> actual;

  /// [pay] değeri: hesaptan (nakit ya da banka kartı).
  static const cash = '';

  /// [pay] değeri: kredi kartı, hangisi olduğu öderken seçilir.
  static const anyCard = 'any';

  final String id;
  final String name;
  final Cat cat;
  final int amount;
  final Every every;

  /// Neyle ödeniyor: null henüz sorulmadı, [cash] hesaptan, yoksa kartın
  /// kimliği.
  final String? pay;

  /// Yıllık tutar (365 gün, 12 ay).
  int get perYear => switch (every) {
        Every.day => amount * 365,
        Every.week => (amount * 365 + 6) ~/ 7,
        Every.month => amount * 12,
      };

  /// Haftalık karşılığı, yukarı yuvarlanmış.
  int get perWeek => switch (every) {
        Every.day => amount * 7,
        Every.week => amount,
        Every.month => (amount * 84 + 364) ~/ 365,
      };

  Living copyWith(
          {String? name,
          Cat? cat,
          int? amount,
          Every? every,
          String? Function()? pay,
          Day? since,
          Map<Day, int>? actual}) =>
      Living(
          id: id,
          name: name ?? this.name,
          cat: cat ?? this.cat,
          amount: amount ?? this.amount,
          every: every ?? this.every,
          pay: pay == null ? this.pay : pay(),
          since: since ?? this.since,
          actual: actual ?? this.actual);

  Living scaled(int to, int from) => copyWith(
      amount: amount * to ~/ from,
      actual: {for (final e in actual.entries) e.key: e.value * to ~/ from});

  /// [day] günü gerçekte [spent] tuttu; olağan tutar yazılırsa kayıt kalkar.
  Living onDay(Day day, int spent) => copyWith(actual: {
        for (final e in actual.entries)
          if (e.key != day && e.key >= day.addDays(-62)) e.key: e.value,
        if (spent != amount) day: spent,
      });

  /// [a] gününden [b] gününe kadar (hariç) giden; bilinen günler gerçek
  /// tutarıyla.
  int between(Day a, Day b) {
    if (a >= b) return 0;
    var total = (perWeek * a.daysUntil(b) + 6) ~/ 7;
    if (every == Every.day) {
      for (final e in actual.entries) {
        if (e.key >= a && e.key < b) total += e.value - amount;
      }
    }
    return total;
  }

  /// Hesaba [asOf] gününden mi, daha sonra mı girdi?
  Day from(Day asOf) => since != null && since! > asOf ? since! : asOf;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'cat': cat.name,
        'amount': amount,
        'every': every.name,
        if (pay != null) 'pay': pay,
        if (since != null) 'since': '$since',
        if (actual.isNotEmpty)
          'actual': {for (final e in actual.entries) '${e.key}': e.value},
      };

  static Living? tryParse(Object? j) {
    if (j is! Map || j['id'] is! String || j['name'] is! String) return null;
    final every = Every.values.asNameMap()[j['every']];
    if (!_isAmount(j['amount']) || every == null) return null;
    return Living(
      id: j['id'] as String,
      name: j['name'] as String,
      cat: Cat.parse(j['cat']),
      amount: j['amount'] as int,
      every: every,
      pay: j['pay'] is String ? j['pay'] as String : null,
      since: Day.tryParse(j['since']),
      actual: {
        if (j['actual'] case final Map all)
          for (final e in all.entries)
            if (Day.tryParse(e.key) case final Day d)
              if (e.value case final int v when v >= 0) d: v,
      },
    );
  }
}

/// Borcun ne zaman biteceği.
class Payoff {
  const Payoff(this.end, this.interest);

  /// null: bu ödemeyle hiç bitmez.
  final Day? end;
  final int interest;
}

/// Kart, kredi ya da taksit.
class Debt {
  const Debt({
    required this.id,
    required this.name,
    required this.owed,
    required this.asOf,
    required this.payment,
    required this.due,
    this.rateBps = 0,
  });

  final String id;
  final String name;

  /// [asOf] günü kalan borç.
  final int owed;
  final Day asOf;
  final int payment;
  final Recurrence due;

  /// Yıllık faiz, on binde (%24,5 = 2450).
  final int rateBps;

  static int _interest(int owed, int rateBps, int days) =>
      (owed * rateBps / 10000 * days / 365).ceil();

  /// [day] günü (o günkü ödeme hariç) kalan borç.
  int owedAt(Day day) {
    var left = owed;
    var from = asOf;
    for (final d in due.between(asOf, day)) {
      left += _interest(left, rateBps, from.daysUntil(d)) - payment;
      from = d;
      if (left <= 0) return 0;
    }
    return left;
  }

  /// Bir ödeme aralığında işleyen faiz; ödeme bunu aşmalı.
  int get monthlyInterest => _interest(owed, rateBps, 30);

  /// [extra]: ilk ödemeyle birlikte bir kez fazladan yatırılan.
  Payoff payoff({int extra = 0}) {
    var left = owed - extra;
    var from = asOf;
    var interest = 0;
    if (left <= 0) return Payoff(asOf, 0);
    for (final date in due.between(asOf, asOf.addDays(365 * 40))) {
      final add = _interest(left, rateBps, from.daysUntil(date));
      interest += add;
      left += add - payment;
      if (left <= 0) return Payoff(date, interest);
      if (left > owed * 4) break;
      from = date;
    }
    return Payoff(null, interest);
  }

  static const _prefix = 'debt:';
  static bool isDebtBill(Bill b) => b.id.startsWith(_prefix);

  Bill get bill => Bill(
        id: '$_prefix$id',
        name: name,
        amount: payment,
        due: due,
        last: payoff().end,
      );

  Debt copyWith({int? owed, Day? asOf}) => Debt(
        id: id,
        name: name,
        owed: owed ?? this.owed,
        asOf: asOf ?? this.asOf,
        payment: payment,
        due: due,
        rateBps: rateBps,
      );

  Debt scaled(int to, int from) => Debt(
        id: id,
        name: name,
        owed: owed * to ~/ from,
        asOf: asOf,
        payment: payment * to ~/ from,
        due: due,
        rateBps: rateBps,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'owed': owed,
        'asOf': '$asOf',
        'payment': payment,
        'due': due.toJson(),
        'rate': rateBps,
      };

  static Debt? tryParse(Object? j) {
    if (j is! Map || j['id'] is! String || j['name'] is! String) return null;
    final asOf = Day.tryParse(j['asOf']);
    final due = Recurrence.tryParse(j['due']);
    if (asOf == null || due == null) return null;
    if (!_isAmount(j['owed']) || !_isAmount(j['payment'])) return null;
    return Debt(
      id: j['id'] as String,
      name: j['name'] as String,
      owed: j['owed'] as int,
      asOf: asOf,
      payment: j['payment'] as int,
      due: due,
      rateBps: _count(j['rate']),
    );
  }
}

/// Birikim hedefi. [cushionId] güvenlik payıdır.
class Goal {
  const Goal({
    required this.id,
    required this.name,
    required this.target,
    this.saved = 0,
    this.perPay = 0,
    this.inAccount = true,
    this.auto = false,
  });

  /// Hedefi uygulama belirler: bir aylık gider, giderler değiştikçe değişir.
  final bool auto;

  static const cushionId = 'cushion';

  final String id;
  final String name;
  final int target;
  final int saved;
  final int perPay;

  /// Para aynı hesapta mı duruyor?
  final bool inAccount;

  bool get isCushion => id == cushionId;
  int get remaining => saved >= target ? 0 : target - saved;

  Goal copyWith({int? target, int? saved, int? perPay, bool? inAccount, bool? auto}) =>
      Goal(
        auto: auto ?? this.auto,
        id: id,
        name: name,
        target: target ?? this.target,
        saved: saved ?? this.saved,
        perPay: perPay ?? this.perPay,
        inAccount: inAccount ?? this.inAccount,
      );

  Goal scaled(int to, int from) => copyWith(
        target: target * to ~/ from,
        saved: saved * to ~/ from,
        perPay: perPay * to ~/ from,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'target': target,
        'saved': saved,
        'perPay': perPay,
        'inAccount': inAccount,
        if (auto) 'auto': true,
      };

  static Goal? tryParse(Object? j) {
    if (j is! Map || j['id'] is! String || j['name'] is! String) return null;
    if (!_isAmount(j['target'])) return null;
    return Goal(
      id: j['id'] as String,
      name: j['name'] as String,
      target: j['target'] as int,
      saved: _count(j['saved']),
      perPay: _count(j['perPay']),
      inAccount: j['inAccount'] != false,
      // Eski sürüm gider yokken hedefi 0,01 yazmıştı.
      auto: j['auto'] == true || j['id'] == cushionId && j['target'] == 1,
    );
  }
}

/// Geçmişteki bir harcama.
class Spend {
  const Spend({
    required this.id,
    required this.day,
    required this.amount,
    required this.cat,
    this.living = false,
    this.auto = false,
    this.card,
    this.from,
    this.bill,
    this.note,
    this.counted = false,
    this.plan,
  });

  /// [living] ise hangi günlük giderin içinden: onun kimliği.
  final String? plan;

  /// Kartın yazılan limiti bunu zaten düşmüştü; bir daha düşülmedi.
  final bool counted;

  /// Kullanıcının yazdığı: "migros".
  final String? note;

  final int id;
  final Day day;
  final int amount;
  final Cat cat;

  /// Günlük gider payından mı düştü?
  final bool living;

  /// Bakiye kontrolünde uygulama buldu; kullanıcı yazmadı.
  final bool auto;

  /// Değişen ya da silinen günlük giderin o güne kadarki tahmini payı.
  bool get closed => auto && cat != Cat.auto;

  /// Yazılan harcama, günlük gider payının içinden mi?
  Spend asExtra() => Spend(
      id: id, day: day, amount: amount, cat: cat, auto: auto, card: card, //
      from: from, bill: bill, note: note, counted: counted);

  /// Kredi kartıyla yapıldıysa kartın kimliği; hesaptan o gün para çıkmaz.
  final String? card;

  /// Kendiliğinden bulunanlarda: önceki bakiye kontrolünün günü.
  final Day? from;

  /// Kartla ödenen faturanın anahtarı; analizde fatura olarak sayılır.
  final String? bill;

  Spend scaled(int mul, int div) => Spend(
      id: id, day: day, amount: amount * mul ~/ div, cat: cat, //
      living: living, auto: auto, card: card, from: from, bill: bill, note: note,
      counted: counted, plan: plan);

  Map<String, Object?> toJson() => {
        'id': id,
        'day': '$day',
        'amount': amount,
        'cat': cat.name,
        if (living) 'living': true,
        if (auto) 'auto': true,
        if (card != null) 'card': card,
        if (from != null) 'from': '$from',
        if (bill != null) 'bill': bill,
        if (note != null) 'note': note,
        if (counted) 'counted': true,
        if (plan != null) 'plan': plan,
      };

  static Spend? tryParse(Object? j) {
    if (j is! Map || j['id'] is! int || !_isAmount(j['amount'])) return null;
    final day = Day.tryParse(j['day']);
    if (day == null) return null;
    return Spend(
      id: j['id'] as int,
      day: day,
      amount: j['amount'] as int,
      cat: Cat.parse(j['cat']),
      living: j['living'] == true,
      auto: j['auto'] == true,
      card: j['card'] is String ? j['card'] as String : null,
      from: Day.tryParse(j['from']),
      bill: j['bill'] is String ? j['bill'] as String : null,
      note: j['note'] is String ? j['note'] as String : null,
      counted: j['counted'] == true,
      plan: j['plan'] is String ? j['plan'] as String : null,
    );
  }
}

/// Kapanmış bir maaş dönemi.
class Cycle {
  const Cycle({
    required this.start,
    required this.end,
    required this.bills,
    required this.saved,
  });

  final Day start;

  /// Sonraki dönemin ilk günü (hariç).
  final Day end;
  final int bills;
  final int saved;

  Cycle scaled(int to, int from) => Cycle(
      start: start,
      end: end,
      bills: bills * to ~/ from,
      saved: saved * to ~/ from);

  Map<String, Object?> toJson() =>
      {'start': '$start', 'end': '$end', 'bills': bills, 'saved': saved};

  static Cycle? tryParse(Object? j) {
    if (j is! Map) return null;
    final start = Day.tryParse(j['start']);
    final end = Day.tryParse(j['end']);
    if (start == null || end == null) return null;
    return Cycle(
        start: start,
        end: end,
        bills: _count(j['bills']),
        saved: _count(j['saved']));
  }
}
