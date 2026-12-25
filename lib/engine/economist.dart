import 'advisor.dart';
import 'ledger.dart';
import 'planner.dart';

/// EKONOMİST — bir ayın tamamına bakar ve sorunun türünü söyler.
///  · Açık: çıkan, gelenden fazla. Ödeme günü kaydırmak çözmez.
///  · Zamanlama: para yetiyor, tarihler uymuyor.
///  · Kart: ay kapanıyor ama kart borcu büyüyor.
///  · İnce: artan, gelirin onda birinden az.
///  · İyi.
/// Her öneri kullanıcının kendi rakamından hesaplanır; tahmini genelleme yok.

enum Health { deficit, timing, card, thin, good }

class Month {
  const Month({
    required this.income,
    required this.bills,
    required this.living,
    required this.cards,
    required this.debts,
  });

  final int income;
  final int bills;

  /// Yalnızca hesaptan ödenen günlük giderler.
  final int living;
  final int cards;
  final int debts;

  int get out => bills + living + cards + debts;
  int get left => income - out;
}

/// Bir gideri [to] tutarına indirmek ayda [saves] kazandırır.
class Cut {
  const Cut(this.item, this.to, this.saves);
  final Living item;
  final int to;
  final int saves;
}

class Report {
  const Report({
    required this.health,
    required this.month,
    this.cuts = const [],
    this.still = 0,
    this.biggest,
    this.unknownCard = 0,
  });

  final Health health;
  final Month month;
  final List<Cut> cuts;

  /// Kısmalardan sonra ayda hâlâ eksik olan.
  final int still;

  /// En büyük sabit ödeme.
  final Bill? biggest;

  /// Kart ödemelerinin hangi harcama olduğu yazılmamış kısmı.
  final int unknownCard;

  /// Hiçbir şey değişmezse 6 ayda birikecek açık (faiz hariç).
  int get sixMonths => month.left < 0 ? -month.left * 6 : 0;
}

int _monthlyOf(Living x, int amount) =>
    Living(id: '', name: '', cat: x.cat, amount: amount, every: x.every)
        .perYear ~/
    12;

/// Zorunlu olmayanlarda yarıya, esnek olanlarda yüzde 15'e kadar.
/// Çocuk ve sağlık için kısma önerilmez.
int _floorPercent(Cat c) => c.isHabit
    ? 50
    : switch (c) {
        Cat.kids || Cat.health || Cat.auto => 100,
        _ => 85,
      };

Month monthOf(Facts f) {
  final unit = f.plan.input.unit;
  int up(int year) => (year + 12 * unit - 1) ~/ (12 * unit) * unit;
  final pay = f.plan.input.pay;
  final income = Bill(
          id: '', name: '', amount: f.plan.input.rateAt(f.plan.input.nextPay), due: pay)
      .perYear;
  final today = f.plan.today;
  // Yılda bir gelen ikramiye olağan aya sayılmaz.
  final others = f.plan.input.incomes
      .where((x) => !x.isRare && (x.last == null || x.last! >= today))
      .fold(0, (sum, x) => sum + x.perYear);
  return Month(
    income: (income + others) ~/ (12 * unit) * unit,
    bills: up(f.bills
        .where((b) => !f.cardPaid(b) && (b.last == null || b.last! >= today))
        .fold(0, (sum, b) => sum + b.perYear)),
    living: up(f.living
        .where((x) => !f.onCard(x.pay))
        .fold(0, (sum, x) => sum + x.perYear)),
    cards: f.cards.fold(0, (sum, c) => sum + c.monthly(f.loadOf(c))),
    debts: up(f.debts.fold(0, (sum, d) => sum + d.bill.perYear)),
  );
}

Report reportFor(Facts f) {
  final unit = f.plan.input.unit;
  final month = monthOf(f);
  final grows = f.cards.any((c) => c.growth(f.loadOf(c)) >= unit);
  final Health health;
  if (month.left < 0) {
    health = Health.deficit;
  } else if (f.plan.openGaps.isNotEmpty) {
    health = Health.timing;
  } else if (grows) {
    health = Health.card;
  } else if (month.left * 10 < month.income) {
    health = Health.thin;
  } else {
    health = Health.good;
  }
  if (health != Health.deficit) return Report(health: health, month: month);

  var need = -month.left;
  final cuts = <Cut>[];
  final items = [...f.living]..sort((a, b) {
      if (a.cat.isHabit != b.cat.isHabit) return a.cat.isHabit ? -1 : 1;
      return b.perYear.compareTo(a.perYear);
    });
  for (final x in items) {
    if (need <= 0) break;
    final percent = _floorPercent(x.cat);
    if (percent >= 100) continue;
    final now = _monthlyOf(x, x.amount);
    if (now < unit) continue;
    var to = (x.amount * percent + 100 * unit - 1) ~/ (100 * unit) * unit;
    if (now - _monthlyOf(x, to) > need) {
      // Gerektiği kadar kıs, fazlasını isteme.
      to = x.amount * (now - need) ~/ now ~/ unit * unit;
    }
    final saves = (now - _monthlyOf(x, to)) ~/ unit * unit;
    if (to >= x.amount || saves < unit) continue;
    cuts.add(Cut(x, to, saves));
    need -= saves;
  }

  final fixed = [
    ...f.bills.where((b) => b.perYear > 0),
    ...f.debts.map((d) => d.bill),
  ]..sort((a, b) => b.perYear.compareTo(a.perYear));
  final (total, listed) = f.cardSums;
  final unknown = total > listed ? total - listed : 0;
  return Report(
    health: health,
    month: month,
    cuts: cuts,
    still: need > 0 ? need : 0,
    biggest: fixed.firstOrNull,
    unknownCard: unknown * 5 >= month.income ? unknown : 0,
  );
}
