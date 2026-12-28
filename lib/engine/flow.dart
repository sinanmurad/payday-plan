import 'advisor.dart';
import 'cards.dart';
import 'day.dart';
import 'ledger.dart';
import 'planner.dart';

/// PARA NEREYE GİDİYOR — gün, hafta ya da ay.
///  1. Her harcama yapıldığı gün sayılır. Kart ödemesinin içindeki yazılı
///     giderler ayrıca eklenmez; yalnızca neye gittiği yazılmamış kısmı kalır.
///  2. Kesin: yazılan harcama, bakiye kontrolünde bulunan, vadesi geçen ödeme.
///     Tahmini: planda yazan ama henüz doğrulanmamış ya da günü gelmemiş olan.
///  3. Yazılan gider tahminin yerine geçer, üstüne eklenmez.

/// Hesaptan çıkmış bir ödeme.
class Paid {
  const Paid(this.day, this.name, this.amount, this.rest);
  final Day day;
  final String name;
  final int amount;

  /// Kart ödemesinde neye gittiği bilinmeyen kısım; öbürlerinde tutarın kendisi.
  final int rest;

  Paid scaled(int to, int from) =>
      Paid(day, name, amount * to ~/ from, rest * to ~/ from);

  Map<String, Object?> toJson() =>
      {'day': '$day', 'name': name, 'amount': amount, 'rest': rest};

  static Paid? tryParse(Object? j) {
    if (j is! Map || j['name'] is! String) return null;
    final day = Day.tryParse(j['day']);
    final amount = j['amount'];
    final rest = j['rest'];
    if (day == null || amount is! int || rest is! int) return null;
    return Paid(day, j['name'] as String, amount, rest);
  }
}

class FlowSource {
  const FlowSource({
    required this.facts,
    required this.start,
    required this.checkAt,
    required this.paid,
    this.received = const {},
    this.got = const {},
  });

  /// Geldiği onaylanan diğer gelirler: anahtar → tutar.
  final Map<String, int> got;

  final Facts facts;

  /// Kaydın tutulmaya başlandığı gün.
  final Day start;
  final int checkAt;

  /// Fatura anahtarı → ödeme.
  final Map<String, Paid> paid;

  /// Maaş günü → yatan.
  final Map<Day, int> received;
}

enum FlowKind { bills, cards, debts, spending }

class FlowLine {
  const FlowLine(this.day, this.amount, {this.name, this.spend, this.sure = true});
  final Day day;
  final int amount;
  final String? name;
  final Spend? spend;
  final bool sure;
}

class FlowItem {
  FlowItem(this.kind, [this.cat]);
  final FlowKind kind;
  final Cat? cat;
  int sure = 0;
  int guess = 0;
  final List<FlowLine> lines = [];

  /// Tahminin neyden oluştuğu: günlük gider → bu dönemdeki payı.
  final List<(Living, int)> plans = [];

  /// Bakiye kontrolünde bulunan, tek tek yazılmamış kısım.
  int get found =>
      sure - lines.fold(0, (sum, x) => sum + (x.sure ? x.amount : 0));

  /// Dönemin kaçıncı günü → o gün giden.
  final Map<int, int> byDay = {};
  int get total => sure + guess;
}

class MoneyFlow {
  const MoneyFlow(this.from, this.to, this.items, this.daily, this.income);
  final Day from;

  /// Hariç.
  final Day to;

  /// Büyükten küçüğe.
  final List<FlowItem> items;

  /// Gün gün harcama (faturalar hariç): kesin, tahmini.
  final List<(int, int)> daily;
  final int income;

  int get total => items.fold(0, (sum, x) => sum + x.total);
  int get sure => items.fold(0, (sum, x) => sum + x.sure);
  int get guess => total - sure;
  int get spending => items
      .where((x) => x.kind == FlowKind.spending)
      .fold(0, (sum, x) => sum + x.total);
}

/// O gün için beklenen: daha başlamamış gider yok, bilinen gün gerçek tutar.
int _livingOn(Living x, Day d) => x.since != null && d < x.since!
    ? 0
    : (x.every == Every.day ? x.actual[d] : null) ?? _usualOn(x, d);

int _usualOn(Living x, Day d) => switch (x.every) {
      Every.day => x.amount,
      Every.week => x.amount * (d.number + 1) ~/ 7 - x.amount * d.number ~/ 7,
      Every.month => x.amount * d.day ~/ Day.daysInMonth(d.year, d.month) -
          x.amount * (d.day - 1) ~/ Day.daysInMonth(d.year, d.month),
    };

Day _later(Day a, Day b) => a > b ? a : b;
Day _sooner(Day a, Day b) => a < b ? a : b;

MoneyFlow flowOf(FlowSource s, Day from, Day to) {
  final f = s.facts;
  final today = f.plan.today;
  final asOf = f.plan.input.asOf;
  final tomorrow = today.addDays(1);
  final items = <Object, FlowItem>{};
  FlowItem at(FlowKind kind, [Cat? cat]) =>
      items.putIfAbsent(cat ?? kind, () => FlowItem(kind, cat));
  final sure = List.filled(from.daysUntil(to), 0);
  final guess = List.filled(from.daysUntil(to), 0);

  void bill(FlowKind kind, Day day, String name, int amount, bool certain) {
    if (amount <= 0) return;
    final x = at(kind);
    certain ? x.sure += amount : x.guess += amount;
    final i = from.daysUntil(day);
    x.byDay[i] = (x.byDay[i] ?? 0) + amount;
    x.lines.add(FlowLine(day, amount, name: name, sure: certain));
  }

  FlowKind kindOf(String key) => key.startsWith(CreditCard.prefix)
      ? FlowKind.cards
      : key.startsWith('debt:')
          ? FlowKind.debts
          : FlowKind.bills;

  // Ödemeler: kayıtlı olanlar, sonra vadesi gelecekler.
  for (final e in s.paid.entries) {
    final p = e.value;
    if (p.day >= from && p.day < to) {
      bill(kindOf(e.key), p.day, p.name, p.rest, true);
    }
  }
  void due(Bill b, Day since, {bool card = false}) {
    for (final d in b.due.between(_later(from, since), to)) {
      if (b.last != null && d > b.last!) continue;
      final key = DueBill.keyOf(b.id, d);
      if (s.paid.containsKey(key) || f.plan.input.paid.contains(key)) continue;
      bill(kindOf(b.id), d, b.name, b.amount,
          !card && d < today);
    }
  }

  // Kartla ödenen fatura, "ödedim" denene kadar tahmindir.
  for (final b in f.bills) {
    f.cardPaid(b) ? due(b, s.start, card: true) : due(b, asOf);
  }
  for (final d in f.debts) {
    due(d.bill, asOf);
  }
  for (final c in f.cards) {
    for (final x in c.dues(to, f.loadOf(c))) {
      if (x.day < from || x.day < asOf) continue;
      final key = DueBill.keyOf(c.billId, x.day);
      if (s.paid.containsKey(key) || f.plan.input.paid.contains(key)) continue;
      bill(FlowKind.cards, x.day, c.name, x.rest, x.day < today);
    }
  }

  void add(Cat cat, Day day, int amount, bool certain) {
    if (amount <= 0 || day < from || day >= to) return;
    final x = at(FlowKind.spending, cat);
    final i = from.daysUntil(day);
    x.byDay[i] = (x.byDay[i] ?? 0) + amount;
    if (certain) {
      x.sure += amount;
      sure[i] += amount;
    } else {
      x.guess += amount;
      guess[i] += amount;
    }
  }

  final cash = f.living.where((x) => !f.onCard(x.pay)).toList();
  for (final x in f.spends) {
    if (x.bill != null) continue; // faturalarda sayıldı
    if (!x.auto) {
      if (x.day < from || x.day >= to) continue;
      final certain = x.day <= today;
      add(x.cat, x.day, x.amount, certain);
      at(FlowKind.spending, x.cat)
          .lines
          .add(FlowLine(x.day, x.amount,
              name: x.note, spend: x, sure: certain));
      continue;
    }
    // Bakiye kontrolünde bulunan: iki kontrol arasındaki günlere yayılır.
    final first = x.from != null && x.from! < x.day ? x.from! : x.day;
    final n = x.from != null && x.from! < x.day ? first.daysUntil(x.day) : 1;
    if (x.closed) {
      // Değişen giderin eski payı: tahmindir, kendi türünde kalır.
      var inside = 0;
      for (var i = 0; i < n; i++) {
        final d = first.addDays(i);
        if (d < from || d >= to) continue;
        final part = x.amount * (i + 1) ~/ n - x.amount * i ~/ n;
        add(x.cat, d, part, false);
        inside += part;
      }
      if (inside > 0) {
        at(FlowKind.spending, x.cat).plans.add((
          Living(
              id: '', name: '', cat: x.cat, amount: x.amount ~/ n,
              every: Every.day),
          inside,
        ));
      }
      continue;
    }
    for (var i = 0; i < n; i++) {
      final d = first.addDays(i);
      if (d < from || d >= to) continue;
      final part = x.amount * (i + 1) ~/ n - x.amount * i ~/ n;
      final weights = [for (final c in cash) _usualOn(c, d)];
      final all = weights.fold(0, (a, b) => a + b);
      if (!x.living || all == 0) {
        add(Cat.auto, d, part, true);
        continue;
      }
      var sum = 0;
      var given = 0;
      for (final (j, c) in cash.indexed) {
        sum += weights[j];
        final upTo = part * sum ~/ all;
        add(c.cat, d, upTo - given, true);
        given = upTo;
      }
    }
  }

  // Doğrulanmamış günlük giderler.
  for (final onCard in [false, true]) {
    final since = _later(from, onCard ? s.start : _later(s.start, asOf));
    if (since >= to) continue;
    final group = f.living.where((x) => f.onCard(x.pay) == onCard);
    for (final cat in group.map((x) => x.cat).toSet()) {
      final list = group.where((x) => x.cat == cat).toList();
      final days = since.daysUntil(to);
      final plan = [
        for (var i = 0; i < days; i++)
          list.fold(0, (a, x) => a + _livingOn(x, since.addDays(i))),
      ];
      final all = plan.fold(0, (a, b) => a + b);
      final typed = f.spends
          .where((x) =>
              x.living &&
              x.bill == null &&
              !x.auto &&
              x.cat == cat &&
              (x.card != null) == onCard &&
              (onCard || x.id > s.checkAt) &&
              x.day >= since &&
              x.day < _sooner(to, tomorrow))
          .fold(0, (a, x) => a + x.amount);
      final left = all - typed;
      if (left <= 0) continue;
      final parts = [
        for (final x in list)
          (
            x,
            [for (var i = 0; i < days; i++) _livingOn(x, since.addDays(i))]
                .fold(0, (a, b) => a + b),
          ),
      ];
      var upto = 0;
      var share = 0;
      for (final (x, whole) in parts) {
        upto += whole;
        final to = left * upto ~/ all;
        if (to > share) at(FlowKind.spending, cat).plans.add((x, to - share));
        share = to;
      }
      var sum = 0;
      var given = 0;
      for (var i = 0; i < days; i++) {
        sum += plan[i];
        final upTo = left * sum ~/ all;
        add(cat, since.addDays(i), upTo - given, false);
        given = upTo;
      }
    }
  }

  final input = f.plan.input;
  var income = 0;
  for (final c in f.cycles) {
    if (c.end >= from && c.end < to) {
      income += s.received[c.end] ?? input.paycheck;
    }
  }
  final next = f.plan.nextPayday;
  if (next >= from && next < to) income += input.payFor(input.nextPay);
  for (final d in input.pay.between(_later(from, next.addDays(1)), to)) {
    income += input.payFor(d);
  }

  for (final e in s.got.entries) {
    final d = Day.tryParse(e.key.split('|').last);
    if (d != null && d >= from && d < to) income += e.value;
  }
  for (final x in input.incomes) {
    for (final d in x.due.between(_later(from, today), to)) {
      if (!s.got.containsKey(DueBill.keyOf(x.id, d))) income += x.amount;
    }
  }

  final list = items.values.where((x) => x.total > 0).toList()
    ..sort((a, b) => b.total.compareTo(a.total));
  for (final x in list) {
    x.lines.sort((a, b) => b.day.compareTo(a.day));
  }
  return MoneyFlow(
    from,
    to,
    list,
    [for (var i = 0; i < sure.length; i++) (sure[i], guess[i])],
    income,
  );
}

enum FlowUnit { day, week, month }

/// Bugünden [shift] dönem ötedeki aralık. [firstWeekday]: 0 pazar, 1 pazartesi.
(Day, Day) flowRange(FlowUnit unit, Day today, int shift, int firstWeekday) {
  switch (unit) {
    case FlowUnit.day:
      return (today.addDays(shift), today.addDays(shift + 1));
    case FlowUnit.week:
      // 1970-01-01 perşembeydi.
      final weekday = (today.number + 4) % 7;
      final start =
          today.addDays(-((weekday - firstWeekday) % 7) + shift * 7);
      return (start, start.addDays(7));
    case FlowUnit.month:
      final m = today.year * 12 + today.month - 1 + shift;
      final n = m + 1;
      return (Day(m ~/ 12, m % 12 + 1, 1), Day(n ~/ 12, n % 12 + 1, 1));
  }
}
