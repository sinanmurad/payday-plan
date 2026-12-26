import 'advisor.dart';
import 'day.dart';
import 'ledger.dart';

/// ALIŞKANLIKLAR — yalnızca kullanıcının yazdığı kayıtlardan; tahmin yok.
/// Uygulamanın bulduğu fark ve kartla ödenen faturalar harcama sayılmaz.
class Habits {
  const Habits({
    required this.daysWithRecords,
    this.weekendPerDay = 0,
    this.weekdayPerDay = 0,
    this.previous7Days = 0,
    this.cardShare = 0,
    this.real = const [],
    this.savedPerPeriod = 0,
  });

  /// Son 30 günde kayıt olan gün sayısı.
  final int daysWithRecords;

  /// Günlük ortalamalar; en az iki hafta kayıt yoksa 0.
  final int weekendPerDay;
  final int weekdayPerDay;

  /// Bir önceki 7 günün toplamı; kayıt o kadar geriye gitmiyorsa 0.
  final int previous7Days;

  /// Yazılan harcamanın yüzde kaçı kartla.
  final int cardShare;

  /// Plana yazdığı ile gerçekte kaydettiği: (tür, ayda yazılan, 30 günde olan).
  final List<(Cat, int, int)> real;

  /// Son üç maaş döneminde ortalama kenara koyduğu.
  final int savedPerPeriod;
}

Habits habitsOf(Facts f) {
  final today = f.plan.today;
  final own = f.spends
      .where((s) => !s.auto && s.bill == null && s.day <= today)
      .toList();
  // 0: bugün; 30 günlük pencere [0, 30).
  int age(Spend s) => s.day.daysUntil(today);
  int sum(Iterable<Spend> list) => list.fold(0, (a, s) => a + s.amount);

  final month = own.where((s) => age(s) < 30).toList();
  final total = sum(month);
  final oldest = own.fold(0, (a, s) => age(s) > a ? age(s) : a);

  var weekend = 0, weekday = 0;
  if (oldest >= 13) {
    final span = oldest + 1 < 30 ? oldest + 1 : 30;
    var free = 0, work = 0;
    for (var i = 0; i < span; i++) {
      _isWeekend(today.addDays(-i)) ? free++ : work++;
    }
    final out = sum(month.where((s) => _isWeekend(s.day)));
    weekend = free == 0 ? 0 : out ~/ free;
    weekday = work == 0 ? 0 : (total - out) ~/ work;
  }

  // Plandaki ile gerçek ancak bir ay kayıt varsa kıyaslanır.
  final real = <(Cat, int, int)>[];
  if (oldest >= 27) {
    for (final cat in {for (final x in f.living) x.cat}) {
      final listed = f.living
          .where((x) => x.cat == cat)
          .fold(0, (a, x) => a + x.perYear ~/ 12);
      final spent = sum(month.where((s) => s.cat == cat));
      if (listed > 0 && spent > 0 && (spent - listed).abs() * 5 >= listed) {
        real.add((cat, listed, spent));
      }
    }
    real.sort((a, b) =>
        (b.$3 - b.$2).abs().compareTo((a.$3 - a.$2).abs()));
  }

  final last = f.cycles.length <= 3
      ? f.cycles
      : f.cycles.sublist(f.cycles.length - 3);
  return Habits(
    daysWithRecords: {for (final s in month) s.day}.length,
    weekendPerDay: weekend,
    weekdayPerDay: weekday,
    previous7Days: oldest >= 13
        ? sum(own.where((s) => age(s) >= 7 && age(s) < 14))
        : 0,
    cardShare: total == 0
        ? 0
        : sum(month.where((s) => s.card != null)) * 100 ~/ total,
    real: real,
    savedPerPeriod: last.isEmpty
        ? 0
        : last.fold(0, (a, c) => a + c.saved) ~/ last.length,
  );
}

/// 0 pazar, 6 cumartesi.
bool _isWeekend(Day d) => d.weekday == 0 || d.weekday == 6;
