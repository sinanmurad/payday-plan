import 'cards.dart';
import 'day.dart';
import 'economist.dart';
import 'ledger.dart';
import 'planner.dart';
import 'recurrence.dart';

/// AKILLI ANALİZ — telefonda çalışır, veri dışarı çıkmaz.
/// Her öneri hesaplanmış bir tutar ya da tarih taşır; tahmini sınıflama yok.
///
/// Önem sırası:
///  0 neyle ödediğini sor · ekstre tutarını iste · her ay açık · büyüyen kart ·
///  1 açık · 2 hız (para maaştan önce biter) · 3 eskimiş bakiye ·
///  4 faizi karşılamayan borç · 5 faturayı kaydır · 6 yaklaşan büyük ödeme ·
///  7 fazlayla borç kapat · 8 artan harcama · 9 plandan iyi · 10 alışkanlık

class Facts {
  Facts({
    required this.plan,
    this.bills = const [],
    this.living = const [],
    this.debts = const [],
    this.cards = const [],
    this.goals = const [],
    this.lowPay = 0,
    this.lateIncomes = const [],
    this.spends = const [],
    this.cycles = const [],
    required this.cycleStart,
    this.lastDiff = 0,
  });

  final Plan plan;

  /// Borç taksitleri hariç, kullanıcının yazdığı ödemeler.
  final List<Bill> bills;
  final List<Living> living;

  /// Bugünkü kalan borçlarıyla.
  final List<Debt> debts;
  final List<CreditCard> cards;

  bool onCard(String? pay) => pay == Living.anyCard
      ? cards.isNotEmpty
      : pay != null && pay.isNotEmpty && cards.any((c) => c.id == pay);

  /// Fatura kart ödemesinin içinde mi?
  bool cardPaid(Bill b) => !b.isRare && onCard(b.pay);

  /// (kartlara ayda ödenen, kartlara yazılı giderler)
  late final (int, int) cardSums = cardTotals(
      cards,
      living.where((x) => onCard(x.pay)).toList(),
      bills.where(cardPaid).toList(),
      plan.input.unit);

  CardLoad loadOf(CreditCard c) => CardLoad(
      card: c.id,
      living: living,
      bills: bills,
      spends: spends,
      total: cardSums.$1,
      listed: cardSums.$2,
      unit: plan.input.unit);
  final List<Goal> goals;

  /// Beklenenden az yatan en düşük maaş; 0: yok.
  final int lowPay;

  /// Günü gelmiş, geldiği henüz onaylanmamış gelirler.
  final List<DueBill> lateIncomes;
  final List<Spend> spends;
  final List<Cycle> cycles;
  final Day cycleStart;

  /// Son bakiye kontrolünde plana göre artı (az harcamış) ya da eksi.
  final int lastDiff;
}

enum TipKind {
  income, twice, lowPay, askPay, statement, deficit, cardGrows, //
  gap, pace, stale, debtGrows, moveBill, bigBill, payExtra, catUp, //
  ahead, habit, cushion,
}

class Tip {
  const Tip(
    this.kind, {
    this.amount = 0,
    this.amount2 = 0,
    this.day,
    this.name = '',
    this.cat,
    this.period,
    this.bill,
    this.debt,
    this.card,
    this.due,
  });

  final DueBill? due;
  final TipKind kind;
  final int amount;
  final int amount2;
  final Day? day;
  final String name;
  final Cat? cat;
  final Period? period;
  final Bill? bill;
  final Debt? debt;
  final CreditCard? card;

  bool get warns => const {
        TipKind.deficit,
        TipKind.cardGrows,
        TipKind.gap,
        TipKind.pace,
        TipKind.debtGrows,
      }.contains(kind);
}

const int staleDays = 4;

/// Aşağı doğru iki anlamlı basamak: 4.873 → 4.800.
int roundDown(int amount, int unit) {
  final whole = amount ~/ unit;
  if (whole <= 0) return 0;
  var step = 1;
  while (whole ~/ step >= 100) {
    step *= 10;
  }
  return whole ~/ step * step * unit;
}

/// Bugün için pay: gün içinde harcadıkça azalır, yarının payı oynamaz.
int todayLeft(Plan plan, List<Spend> spends) {
  final spent = spends
      .where((s) => 
          s.day == plan.today && !s.living && !s.auto && s.card == null)
      .fold(0, (sum, s) => sum + s.amount);
  return (plan.safeToSpend + spent) ~/ plan.daysLeft - spent;
}

/// Dönem başından beri günlük giderler dışında harcanan.
int freeSpent(Facts f) => f.spends
    .where((s) => !s.living && s.card == null && s.day >= f.cycleStart)
    .fold(0, (sum, s) => sum + s.amount);

List<Tip> tipsFor(Facts f) {
  final plan = f.plan;
  final today = plan.today;
  final unit = plan.input.unit;
  final tips = <Tip>[];

  final gaps = plan.openGaps;
  for (final x in f.lateIncomes) {
    tips.add(Tip(TipKind.income,
        name: x.bill.name, amount: x.bill.amount, day: x.date, due: x));
  }
  // Cevap bilinmeden hesap güvenilir değil: aynı para iki kez sayılabilir.
  for (final c in f.cards) {
    for (final b in f.bills) {
      if (!f.cardPaid(b) && sameCard(b.name, c.name)) {
        tips.add(Tip(TipKind.twice, name: c.name, bill: b, card: c));
      }
    }
  }
  if (f.living.any((x) => x.pay == null)) tips.add(const Tip(TipKind.askPay));
  // Plan en düşük maaşa göre yapılır; daha azı yattıysa taban iner.
  final low = f.lowPay;
  final rate = plan.input.rateAt(plan.input.nextPay);
  if (low >= unit && rate - low >= unit) {
    tips.add(Tip(TipKind.lowPay, amount: low, amount2: rate));
  }
  for (final c in f.cards) {
    final d = c.waiting(today);
    if (d != null && !plan.input.paid.contains(DueBill.keyOf(c.billId, d))) {
      tips.add(Tip(TipKind.statement, name: c.name, card: c, day: d));
    }
  }
  final left = monthOf(f).left;
  final urgent = gaps.isNotEmpty && gaps.first.index == 0;
  void addStale() {
    if (plan.input.asOf.daysUntil(today) >= staleDays) {
      tips.add(const Tip(TipKind.stale));
    }
  }

  // Aylık açık haftalarca sürer; eski bakiye onun arkasında kalmasın.
  if (!urgent) addStale();
  final deficit = left <= -unit;
  // Maaştan önce bitecek para her şeyden acil; sonrası için asıl sorun aylık
  // açıktır, tarih kaydırmak çözmez.
  if (deficit && (gaps.isEmpty || gaps.first.index > 0)) {
    tips.add(Tip(TipKind.deficit, amount: -left));
  } else if (gaps.isNotEmpty) {
    tips.add(Tip(TipKind.gap, period: gaps.first, amount: gaps.first.openGap));
  }

  if (deficit && gaps.isNotEmpty && gaps.first.index == 0) {
    tips.add(Tip(TipKind.deficit, amount: -left));
  }
  for (final c in f.cards) {
    final load = f.loadOf(c);
    final growth = c.growth(load);
    if (growth >= unit) {
      tips.add(Tip(TipKind.cardGrows,
          name: c.name,
          card: c,
          amount: growth ~/ unit * unit,
          amount2: c.holdSteady(load, unit)));
    }
  }
  if (urgent) addStale();

  // Hız: en az 3 günlük veriyle.
  final elapsed = f.cycleStart.daysUntil(today);
  final spent = freeSpent(f);
  if (elapsed >= 3 && spent > 0 && plan.safeToSpend > 0) {
    final reach = plan.safeToSpend * elapsed ~/ spent;
    if (reach < plan.daysLeft) {
      tips.add(Tip(TipKind.pace,
          day: today.addDays(reach), amount: plan.perDay));
    }
  }

  for (final d in f.debts) {
    if (d.owed > 0 && d.payoff().end == null) {
      tips.add(Tip(TipKind.debtGrows,
          name: d.name,
          debt: d,
          amount: ((d.monthlyInterest * 11 ~/ 10) ~/ unit + 1) * unit));
      break;
    }
  }

  // Açığa düşen faturayı bir sonraki maaşa almak yeter mi?
  for (final p in deficit ? const <Period>[] : gaps) {
    if (p.index + 1 >= plan.periods.length) break;
    final next = plan.periods[p.index + 1];
    final candidates = p.bills
        .where((b) =>
            b.date >= today &&
            b.bill.amount >= p.openGap &&
            !CreditCard.isCardBill(b.bill))
        .toList()
      ..sort((a, b) => a.bill.amount.compareTo(b.bill.amount));
    final fits = candidates
        .where((b) => next.surplus + p.openGap >= b.bill.amount)
        .firstOrNull;
    if (fits != null) {
      tips.add(Tip(TipKind.moveBill,
          name: fits.bill.name, day: next.start, amount: p.openGap));
      break;
    }
  }

  // 60 günün ötesindeki yıllık ya da tek seferlik büyük ödeme.
  final horizon = plan.periods.last.end;
  final perPay = plan.input.rateAt(plan.input.nextPay);
  Tip? big;
  for (final b in f.bills) {
    if (b.due.repeat != Repeat.yearly && b.due.repeat != Repeat.once) continue;
    if (f.goals.any((g) => g.id == 'bill:${b.id}')) continue;
    final day = b.due.firstAfter(horizon.addDays(-1));
    if (day == null || today.daysUntil(day) > 330) continue;
    if (b.amount * 5 < perPay) continue;
    final pays = plan.input.pay.between(plan.nextPayday, day).length;
    if (pays < 1 || (big != null && big.amount2 >= b.amount)) continue;
    big = Tip(TipKind.bigBill,
        name: b.name,
        day: day,
        bill: b,
        amount: (b.amount + pays * unit - 1) ~/ (pays * unit) * unit,
        amount2: b.amount);
  }
  if (big != null) tips.add(big);

  if (gaps.isEmpty && !deficit) {
    // Eldeki serbest paranın yarısına kadarıyla bir haftalık güvenlik payı:
    // "harcayabilirsin" ile "harcaman iyi olur" aynı şey değil.
    final step = pathFor(f).firstWhere((x) => x.kind == StepKind.cushion);
    final put = _min(
        roundDown(plan.current.free ~/ 2, unit),
        (step.need - step.have) ~/ unit * unit);
    if (!step.done && put * 5 >= step.need) {
      tips.add(Tip(TipKind.cushion, amount: put));
    }
    // En bol maaştan en pahalı borca.
    final target = [...f.debts.where((d) => d.owed > 0 && d.rateBps > 0)]
      ..sort((a, b) => b.rateBps.compareTo(a.rateBps));
    if (target.isNotEmpty) {
      final d = target.first;
      final extra = _min(roundDown(plan.current.free ~/ 5, unit), d.owed);
      final before = d.payoff();
      final after = d.payoff(extra: extra);
      // Önemsiz tutarla oyalama: en az bir taksitin beşte biri.
      if (extra * 5 >= d.payment && before.end != null && after.end != null) {
        final saves = before.interest - after.interest;
        if (saves >= unit) {
          tips.add(Tip(TipKind.payExtra,
              name: d.name,
              debt: d,
              amount: extra,
              amount2: saves ~/ unit * unit,
              day: after.end));
        }
      }
    }
  }

  // Geçen dönemin aynı günlerine göre en çok artan tür.
  if (f.cycles.isNotEmpty && elapsed >= 5) {
    final last = f.cycles.last;
    final until = last.start.addDays(elapsed);
    Map<Cat, int> sum(Day from, Day to) {
      final m = <Cat, int>{};
      for (final s in f.spends) {
        if (s.auto || s.day < from || s.day > to) continue;
        m[s.cat] = (m[s.cat] ?? 0) + s.amount;
      }
      return m;
    }

    final now = sum(f.cycleStart, today);
    final then = sum(last.start, until < last.end ? until : last.end);
    Cat? worst;
    var diff = 0;
    for (final e in now.entries) {
      final was = then[e.key] ?? 0;
      if (was > 0 && e.value - was > diff && e.value * 4 >= was * 5) {
        worst = e.key;
        diff = e.value - was;
      }
    }
    if (worst != null) tips.add(Tip(TipKind.catUp, cat: worst, amount: diff));
  }

  if (f.lastDiff >= 10 * unit &&
      plan.input.asOf == today &&
      gaps.isEmpty) {
    tips.add(Tip(TipKind.ahead, amount: f.lastDiff));
  }

  final habits = f.living.where((l) => l.cat.isHabit).toList()
    ..sort((a, b) => b.perYear.compareTo(a.perYear));
  if (habits.isNotEmpty) {
    final h = habits.first;
    tips.add(Tip(TipKind.habit,
        name: h.name,
        amount: h.perYear ~/ unit * unit,
        amount2: h.perYear ~/ 24 ~/ unit * unit));
  }
  return tips;
}

int _min(int a, int b) => a < b ? a : b;

// ---------------------------------------------------------------- Yol

enum StepKind { payday, horizon, cushion, debt, monthAhead }

class PathStep {
  const PathStep(
    this.kind, {
    required this.done,
    this.have = 0,
    this.need = 0,
    this.day,
    this.suggest = 0,
    this.debt,
  });

  final StepKind kind;
  final bool done;
  final int have;
  final int need;
  final Day? day;

  /// Her maaştan ayrılabilecek öneri.
  final int suggest;
  final Debt? debt;

  double get progress =>
      done ? 1 : (need <= 0 ? 0 : (have / need).clamp(0, 1).toDouble());
}

/// Bir aylık zorunlu gider: faturalar + günlük giderler.
int monthlyCost(List<Bill> bills, int essentialsPerWeek) {
  var year = essentialsPerWeek * 365 ~/ 7;
  for (final b in bills) {
    year += b.perYear;
  }
  return year ~/ 12;
}

/// Önümüzdeki maaşların en darından ayrılabilecek: serbest paranın beşte biri.
int suggestPerPay(Plan plan) {
  if (plan.openGaps.isNotEmpty || plan.periods.length < 2) return 0;
  final least = plan.periods
      .skip(1)
      .map((p) => p.room)
      .reduce((a, b) => a < b ? a : b);
  return roundDown(least ~/ 5, plan.input.unit);
}

/// [need] tutarına hangi maaşta ulaşılır.
Day? reachDay(Plan plan, int need, int perPay) {
  if (need <= 0) return plan.today;
  if (perPay <= 0) return null;
  var count = (need + perPay - 1) ~/ perPay;
  if (count > 600) return null;
  Day? d = plan.nextPayday;
  while (--count > 0 && d != null) {
    d = plan.input.pay.firstAfter(d);
  }
  // On yıldan uzak bir tarih yol göstermez.
  return d != null && plan.today.daysUntil(d) > 3650 ? null : d;
}

/// Sırayla gidilen yol. İlk bitmemiş adım "şimdi"dir.
List<PathStep> pathFor(Facts f) {
  final plan = f.plan;
  final cost = monthlyCost(plan.input.bills, plan.input.essentialsPerWeek) +
      f.cards.fold<int>(0, (sum, c) => sum + c.monthly(f.loadOf(c)));
  final unit = plan.input.unit;
  int up(int v) => (v + unit - 1) ~/ unit * unit;
  final cushion = f.goals.where((g) => g.isCushion).firstOrNull;
  final saved = cushion?.saved ?? 0;
  final perPay = cushion?.perPay ?? 0;
  final suggest = suggestPerPay(plan);
  final pace = perPay > 0 ? perPay : suggest;
  final week = up(cost * 12 ~/ 52);
  final month = up(cost);
  final gapTotal = plan.openGaps.fold(0, (sum, p) => sum + p.openGap);
  final debts = [
    ...f.debts.where((d) => d.owed > 0),
    for (final c in f.cards) ?c.asDebt(f.loadOf(c), plan.today),
  ]..sort((a, b) {
      final byRate = b.rateBps.compareTo(a.rateBps);
      return byRate != 0 ? byRate : a.owed.compareTo(b.owed);
    });
  final worst = debts.firstOrNull;
  Day? free;
  for (final d in debts) {
    final end = d.payoff().end;
    if (end == null) {
      free = null;
      break;
    }
    if (free == null || end > free) free = end;
  }
  return [
    PathStep(StepKind.payday,
        done: plan.current.openGap == 0,
        need: plan.current.openGap,
        day: plan.nextPayday),
    PathStep(StepKind.horizon,
        done: gapTotal == 0,
        need: gapTotal,
        day: plan.periods.last.end.addDays(-1)),
    PathStep(StepKind.cushion,
        done: week > 0 && saved >= week,
        have: saved,
        need: week,
        suggest: suggest,
        day: reachDay(plan, week - saved, pace)),
    if (worst != null)
      PathStep(StepKind.debt,
          done: false,
          need: debts.fold(0, (sum, d) => sum + d.owed),
          day: free,
          debt: worst),
    PathStep(StepKind.monthAhead,
        done: month > 0 && saved >= month,
        have: saved,
        need: month,
        suggest: suggest,
        day: reachDay(plan, month - saved, pace)),
  ];
}

// ------------------------------------------------------- Alabilir miyim?

enum Verdict { yes, tight, no }

class BuyAnswer {
  const BuyAnswer({
    required this.verdict,
    required this.before,
    required this.after,
    required this.days,
    this.gap,
    this.gapAmount = 0,
    this.earliest,
  });

  final Verdict verdict;

  /// Günlük serbest para, önce ve sonra.
  final int before;
  final int after;

  /// Kaç günlük serbest paraya denk.
  final int days;

  /// Bu alışverişin açacağı eksik (yeni plandaki dönem).
  final Period? gap;
  final int gapAmount;

  /// Peşin alınabilecek ilk gün; null: görünen dönemde yok.
  final Day? earliest;
}

/// Taksitler; ilk ödeme bir ay sonra ya da [card] ile alındıysa kartın bu
/// harcamayı içeren ilk ödeme gününde.
Bill instalmentBill(int amount, int parts, Day today, {CreditCard? card}) {
  final first = card?.dueFor(today) ??
      Day.clamped(today.year, today.month + 1, today.day);
  final due = Recurrence(Repeat.monthly, first);
  var last = first;
  for (var i = 1; i < parts; i++) {
    last = due.firstAfter(last)!;
  }
  return Bill(
    id: 'buy',
    name: '',
    amount: (amount + parts - 1) ~/ parts,
    due: due,
    last: last,
  );
}

BuyAnswer checkBuy(Plan plan, int amount, {int parts = 1, CreditCard? card}) {
  final later = parts > 1 || card != null;
  final input = plan.input;
  final next = Plan.build(
    !later
        ? input.copyWith(spentOther: input.spentOther + amount)
        : input.copyWith(bills: [
            ...input.bills,
            instalmentBill(amount, parts, plan.today, card: card),
          ]),
    plan.today,
  );
  Period? gap;
  var gapAmount = 0;
  for (var i = 0; i < next.periods.length && i < plan.periods.length; i++) {
    final more = next.periods[i].openGap - plan.periods[i].openGap;
    if (more > 0) {
      gap = next.periods[i];
      gapAmount = more;
      break;
    }
  }
  // Taksitte bugünkü para değişmez; en çok daralan maaşa bakılır.
  var before = plan.perDay;
  var after = next.perDay;
  if (later) {
    var worst = 2.0;
    for (var i = 1; i < next.periods.length && i < plan.periods.length; i++) {
      final a = plan.periods[i], b = next.periods[i];
      final days = a.start.daysUntil(a.end);
      if (a.free <= 0 || a.free == b.free || days < 1) continue;
      final ratio = b.free / a.free;
      if (ratio < worst) {
        worst = ratio;
        before = a.free ~/ days;
        after = b.free ~/ days;
      }
    }
  }
  final Verdict verdict;
  if (gap != null) {
    verdict = Verdict.no;
  } else if (after * 2 < before) {
    verdict = Verdict.tight;
  } else {
    verdict = Verdict.yes;
  }
  Day? earliest;
  if (verdict == Verdict.no) {
    for (final p in plan.periods.skip(1)) {
      if (p.free >= amount && plan.openGaps.every((g) => g.index < p.index)) {
        earliest = p.start;
        break;
      }
    }
  }
  return BuyAnswer(
    verdict: verdict,
    before: before,
    after: after,
    days: plan.perDay <= 0 ? 0 : (amount + plan.perDay - 1) ~/ plan.perDay,
    gap: gap,
    gapAmount: gapAmount,
    earliest: earliest,
  );
}

// ------------------------------------------------------------- Çizgi

class LinePoint {
  const LinePoint(this.day, this.balance, this.payday);
  final Day day;
  final int balance;
  final bool payday;
}

/// Yalnızca ödemeler ve günlük giderlerle hesabın gün gün gidişi.
List<LinePoint> balanceLine(Plan plan) {
  final result = <LinePoint>[];
  final perWeek = plan.input.essentialsPerWeek;
  final bills = <Day, int>{};
  for (final p in plan.periods) {
    for (final b in p.bills) {
      if (b.date >= plan.today) {
        bills[b.date] = (bills[b.date] ?? 0) + b.bill.amount;
      }
    }
  }
  final pays = {for (final p in plan.periods.skip(1)) p.start: p.income};
  final extras = <Day, int>{};
  for (final x in plan.periods.expand((p) => p.extras)) {
    extras[x.date] = (extras[x.date] ?? 0) + x.bill.amount;
  }
  final start = plan.accountNow - plan.livingSoFar;
  var total = start;
  final days = plan.today.daysUntil(plan.periods.last.end);
  for (var i = 0; i < days; i++) {
    final d = plan.today.addDays(i);
    total += (pays[d] ?? 0) + (extras[d] ?? 0);
    total -= bills[d] ?? 0;
    result.add(LinePoint(
        d, total - perWeek * i ~/ 7, pays.containsKey(d)));
  }
  return result;
}

LinePoint? lowestPoint(List<LinePoint> line) {
  LinePoint? low;
  for (final p in line) {
    if (low == null || p.balance < low.balance) low = p;
  }
  return low;
}
