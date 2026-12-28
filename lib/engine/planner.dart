import 'day.dart';
import 'recurrence.dart';

/// UYGULAMANIN KALBİ — bütün rakamlar buradan çıkar.
///
/// Kural seti:
///  1. Zaman, maaştan maaşa dönemlere bölünür. 0. dönem bugünden bir sonraki
///     maaşa kadardır ve hesaptaki parayla başlar; sonrakiler maaşla başlar.
///  2. Her dönemden önce o dönemin faturaları ve market/yakıt parası ayrılır.
///     Kalan artı ise "serbest", eksi ise "açık"tır.
///  3. Gelmemiş maaş hiçbir zaman harcanabilir sayılmaz.
///  4. Kullanıcı bir açığı kapatmayı kabul ederse para, açığa en yakın önceki
///     dönemden geriye doğru ayrılır. Ayrılan para serbestten düşer.
///  5. Kapanmayan açık bir sonraki maaştan düşer (borç kaybolmaz).
///  7. Günlük giderler gün gün, borç taksitleri borç bitene kadar düşülür.
///  6. Kart ödemeleri cards.dart kurallarıyla tahmin edilip fatura gibi gelir.
///  8. Birikim en sondadır: hiçbir zaman açık yaratmaz, açık varsa küçülür.
///  9. Aynı hesapta duran birikim harcanabilir sayılmaz.
/// 11. Diğer gelirler (eş maaşı, ek iş) dönemin içinde gelir: kendi gününden
///     önceki ya da o günkü ödemelere sayılmaz, gelmeden harcanabilir olmaz. Günü geçip
///     onaylanmayan gelir hiç yokmuş gibi hesaplanır.
/// 10. Yuvarlama her zaman temkinli yönde: gider yukarı, serbest aşağı.
///
/// Bütün tutarlar para biriminin en küçük birimiyle (kuruş/cent) tamsayıdır.

class Bill {
  const Bill({
    required this.id,
    required this.name,
    required this.amount,
    required this.due,
    this.last,
    this.pay,
  });

  final String id;
  final String name;
  final int amount;
  final Recurrence due;

  /// Son ödeme günü (borç o gün biter); null ise sürer.
  final Day? last;

  /// Bu ödeme bir kredi kartından çekiliyorsa kartın kimliği.
  final String? pay;

  /// Yılda bir ya da bir kez: olağan ayın kart ödemesine sığmaz.
  bool get isRare => due.repeat == Repeat.yearly || due.repeat == Repeat.once;

  /// Yıllık toplam; tek seferlik ödeme sayılmaz.
  int get perYear => switch (due.repeat) {
        Repeat.weekly => amount * 52,
        Repeat.biweekly => amount * 26,
        Repeat.fourweekly => amount * 13,
        Repeat.semimonthly => amount * 24,
        Repeat.monthly => amount * 12,
        Repeat.yearly => amount,
        Repeat.once => 0,
      };

  Bill copyWith({int? amount, String? Function()? pay}) => Bill(
        id: id,
        name: name,
        amount: amount ?? this.amount,
        due: due,
        last: last,
        pay: pay == null ? this.pay : pay(),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'amount': amount,
        'due': due.toJson(),
        if (last != null) 'last': '$last',
        if (pay != null) 'pay': pay,
      };

  static Bill? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = json['name'];
    final amount = json['amount'];
    final due = Recurrence.tryParse(json['due']);
    if (id is! String || name is! String || amount is! int || amount <= 0) {
      return null;
    }
    return due == null
        ? null
        : Bill(
            id: id,
            name: name,
            amount: amount,
            due: due,
            last: Day.tryParse(json['last']),
            pay: json['pay'] is String ? json['pay'] as String : null,
          );
  }
}

/// Faturanın belirli bir tarihteki ödemesi.
class DueBill {
  const DueBill(this.bill, this.date);

  final Bill bill;
  final Day date;

  String get key => keyOf(bill.id, date);
  static String keyOf(String billId, Day date) => '$billId|$date';
}

/// Her maaştan bir hedefe ayrılan.
class Pace {
  const Pace(this.perPay, this.remaining);
  final int perPay;
  final int remaining;

  /// [n]. maaşta (1'den başlar) ayrılacak tutar; hedef dolunca durur.
  int at(int n) {
    final left = remaining - perPay * (n - 1);
    return left <= 0 ? 0 : (left < perPay ? left : perPay);
  }
}

class PlanInput {
  const PlanInput({
    required this.balance,
    required this.asOf,
    required this.paycheck,
    required this.pay,
    required this.nextPay,
    this.delayedTo,
    this.essentialsPerWeek = 0,
    this.spentEssentials = 0,
    this.spentOther = 0,
    this.livingAdj = 0,
    this.livingGone,
    this.bills = const [],
    this.paid = const {},
    this.accepted = const [],
    this.unit = 1,
    this.reserved = 0,
    this.saving = const [],
    this.pays = const {},
    this.raises = const {},
    this.incomes = const [],
    this.got = const {},
  });

  /// Maaş dışındaki gelirler ve geldiği onaylananların anahtarları.
  final List<Bill> incomes;
  final Set<String> got;

  PlanInput _accepting(Day key) =>
      copyWith(accepted: {...accepted, key}.toList());

  PlanInput copyWith({
    int? spentOther,
    List<Bill>? bills,
    List<Day>? accepted,
    List<Pace>? saving,
  }) =>
      PlanInput(
        balance: balance,
        asOf: asOf,
        paycheck: paycheck,
        pay: pay,
        nextPay: nextPay,
        delayedTo: delayedTo,
        essentialsPerWeek: essentialsPerWeek,
        spentEssentials: spentEssentials,
        spentOther: spentOther ?? this.spentOther,
        livingAdj: livingAdj,
        livingGone: livingGone,
        bills: bills ?? this.bills,
        paid: paid,
        accepted: accepted ?? this.accepted,
        unit: unit,
        reserved: reserved,
        saving: saving ?? this.saving,
        pays: pays,
        raises: raises,
        incomes: incomes,
        got: got,
      );

  /// [key] maaş gününde beklenen: o maaşa yazılan tutar, yoksa o güne kadarki
  /// son zamlı maaş, yoksa olağan maaş.
  int payFor(Day key) => pays[key] ?? rateAt(key);

  int rateAt(Day key) {
    Day? last;
    for (final d in raises.keys) {
      if (d <= key && (last == null || d > last)) last = d;
    }
    return last == null ? paycheck : raises[last]!;
  }

  /// Kullanıcının [asOf] günü bildirdiği bakiye (eksi olabilir).
  final int balance;
  final Day asOf;

  /// Olağan maaş (mesaisiz, en düşük).
  final int paycheck;

  /// Yalnızca o maaşa özel tutarlar ve o günden sonra geçerli zamlar.
  final Map<Day, int> pays;
  final Map<Day, int> raises;
  final Recurrence pay;

  /// Henüz onaylanmamış ilk maaşın takvimdeki günü.
  final Day nextPay;

  /// Maaş gecikti denirse beklenen yeni gün.
  final Day? delayedTo;

  final int essentialsPerWeek;

  /// [asOf]'tan beri "Bir şey harcadım" ile girilenler.
  final int spentEssentials;
  final int spentOther;

  /// Bu dönemin günlük gider payına düzeltme: sonradan eklenen giderin geçmiş
  /// günleri (eksi) ve "bugün farklı tuttu" farkları.
  final int livingAdj;

  /// Bugüne kadar günlük giderlere gitmiş olması beklenen, [spentEssentials]
  /// dışında kalan; null: haftalık paydan hesaplanır.
  final int? livingGone;

  final List<Bill> bills;

  /// Bakiyeden zaten çıkmış ödemelerin anahtarları.
  final Set<String> paid;

  /// Kapatılması kabul edilen açıklar: dönemin maaş günü, kabul sırasıyla.
  final List<Day> accepted;

  /// Bir tam para (100 kuruş). Market payı tam paraya yuvarlanır.
  final int unit;

  /// Bakiyenin içinde duran birikim; harcanabilir sayılmaz.
  final int reserved;
  final List<Pace> saving;
}

class Period {
  Period._({
    required this.index,
    required this.key,
    required this.start,
    required this.end,
    required this.income,
    required this.bills,
    required this.essentials,
    int goal = 0,
    this.extras = const [],
    int? early,
  })  : _goal = goal,
        _early = early;

  /// Bu dönemin içinde gelecek diğer gelirler.
  final List<DueBill> extras;

  /// Bir gelirden hemen önce hesabın ineceği en düşük nokta; gelir yoksa null.
  final int? _early;
  int get extrasTotal => extras.fold(0, (sum, x) => sum + x.bill.amount);

  final int index;
  final int _goal;

  /// Takvimdeki maaş günü (gecikse bile değişmez). 0. dönemde anlamsızdır.
  final Day key;
  final Day start;

  /// Sonraki maaş günü (hariç).
  final Day end;

  /// 0. dönemde kullanılabilir bakiye, sonrakilerde maaş.
  final int income;
  final List<DueBill> bills;
  final int essentials;

  int get billsTotal => bills.fold(0, (sum, b) => sum + b.bill.amount);
  int get surplus =>
      income + extrasTotal - _debt - billsTotal - essentials;

  int _debt = 0;
  int _held = 0;
  int _covered = 0;

  /// Önceki dönemden kapanmadan gelen açık.
  int get debt => _debt;

  /// Bu dönemin parasından sonraki açıklar için ayrılan.
  int get held => _held;

  /// Bu dönemin açığına önceki dönemlerden gelen.
  int get covered => _covered;

  int get gap {
    final early = _early == null ? surplus : _early - _debt;
    final low = early < surplus ? early : surplus;
    return low < 0 ? -low : 0;
  }

  /// Dönem sonunda da kapanmamış, sonraki maaşa taşınan.
  int get _over => surplus + _covered < 0 ? -surplus - _covered : 0;
  int get openGap => gap > _covered ? gap - _covered : 0;

  /// Faturalardan ve sonrakiler için ayrılandan sonra kalan.
  int get spare {
    final end = surplus + _covered;
    return (end > 0 ? end : 0) - _held;
  }

  /// Bunun, henüz gelmemiş gelire dayanmayan kısmı.
  int get room {
    final early = _early == null ? spare : _early - _debt + _covered;
    final least = early < spare ? early : spare;
    return least > 0 ? least : 0;
  }

  /// Bu maaştan birikime giden: istenen kadar, ama ancak para yetiyorsa.
  int get saving => _goal < room ? _goal : room;
  int get free => room - saving;

  /// Bütün gelirler geldiğinde kalan; [free] ile farkı sonradan gelir.
  int get left => spare - saving;

  /// Paranın yetmediği faturalar, vade sırasıyla.
  List<DueBill> get unpaidBills {
    var left = income - _debt - essentials + _covered;
    final result = <DueBill>[];
    var i = 0;
    for (final b in bills) {
      while (i < extras.length && extras[i].date < b.date) {
        left += extras[i++].bill.amount;
      }
      left -= b.bill.amount;
      if (left < 0) result.add(b);
    }
    return result;
  }
}

/// [from], ayırma yapıldıktan sonraki dönemdir: `from.free` kalan para,
/// `from.free + amount` önceki paradır.
class HoldStep {
  const HoldStep(this.from, this.amount);
  final Period from;
  final int amount;
}

class Fix {
  const Fix(this.target, this.steps);

  final Period target;

  /// Tarih sırasıyla hangi maaştan ne kadar ayrılacağı.
  final List<HoldStep> steps;

  int get total => steps.fold(0, (sum, s) => sum + s.amount);
  int get stillShort => target.openGap - total;
}

/// "Güvenle harca"nın bir satırı; eksi, paradan düşen demektir.
enum FreeKind { bill, living, reserved, extra, notYet, held }

class FreePart {
  const FreePart(this.kind, this.amount, {this.due, this.key});
  final FreeKind kind;
  final int amount;
  final DueBill? due;

  /// Ayrılan para hangi maaşın ödemeleri için.
  final Day? key;
}

class Plan {
  Plan._(this.input, this.today, this.periods, this.passedBills);

  final PlanInput input;
  final Day today;
  final List<Period> periods;

  /// Vadesi geçmiş, ödendiği varsayılan faturalar (son bakiyeden beri).
  final List<DueBill> passedBills;

  Period get current => periods.first;
  Day get nextPayday => current.end;

  /// Maaş günü geldi: kullanıcı hesabını doğrulamadan yeni dönem açılmaz.
  bool get paydayDue => today >= nextPayday;

  int get daysLeft {
    final d = today.daysUntil(nextPayday);
    return d < 1 ? 1 : d;
  }

  int get safeToSpend => current.free;

  /// [inAccount] ile başlayıp [safeToSpend]'e varan hesap: toplamı her zaman
  /// tutar (açık varken eksik olan tutara).
  List<FreePart> get freeParts {
    final now = current;
    // Yolda gelir varken eksik, en dip güne göredir; tek toplamla yazılamaz.
    if (now.openGap > 0 && now.extras.isNotEmpty) return const [];
    var held = now.held;
    return [
      if (now.essentials > livingSoFar)
        FreePart(FreeKind.living, livingSoFar - now.essentials),
      for (final b in upcomingBills)
        FreePart(FreeKind.bill, -b.bill.amount, due: b),
      for (final e in acceptedSteps.entries)
        for (final s in e.value)
          if (s.from == now && s.amount > 0)
            FreePart(FreeKind.held, -_take(s.amount, held, (x) => held -= x),
                key: e.key),
      if (held > 0) FreePart(FreeKind.held, -held),
      if (input.reserved > 0) FreePart(FreeKind.reserved, -input.reserved),
      for (final x in now.extras)
        FreePart(FreeKind.extra, x.bill.amount, due: x),
      if (now.left > now.free)
        FreePart(FreeKind.notYet, now.free - now.left),
    ];
  }

  static int _take(int want, int have, void Function(int) taken) {
    final x = want < have ? want : have;
    taken(x);
    return x;
  }
  int get perDay => safeToSpend ~/ daysLeft;

  List<DueBill> get upcomingBills =>
      current.bills.where((b) => b.date >= today).toList();

  /// Hesapta şu an olması beklenen para (içindeki birikim dahil). Bütün
  /// ekranlar, manzara ve yapay zeka bu rakamı kullanır.
  int get inAccount => accountNow - livingSoFar;

  /// Son bildirilen bakiyeden yazılı harcamalar ve ödemeler düşülmüş; geçen
  /// günlerin günlük giderleri düşülmemiş. Ekranda [inAccount] gösterilir.
  int get accountNow =>
      current.income +
      input.reserved -
      passedBills.fold(0, (sum, b) => sum + b.bill.amount);

  /// [p] sonuna kadar serbest para hiç harcanmazsa elde toplanan.
  int unspentBy(Period p) => periods
      .where((x) => x.index <= p.index)
      .fold(0, (sum, x) => sum + x.left);

  /// Son bakiyeden bugüne günlük giderlere gitmiş olması beklenen (henüz
  /// yazılmamış kısım).
  int get livingSoFar {
    final spent = input.livingGone ??
        _essentials(
              input.essentialsPerWeek,
              input.asOf.daysUntil(today),
              input.unit,
            ) -
            input.spentEssentials;
    if (spent <= 0) return 0;
    return spent < current.essentials ? spent : current.essentials;
  }

  /// Tahmini bakiyeden düşülmüş günlük giderler.
  int get estimatedLiving {
    var total = current.essentials;
    for (final p in periods.skip(1)) {
      if (p.end <= today) total += p.essentials;
    }
    return total;
  }

  /// Maaş günü ekranındaki öneri: gelen maaşlar eklenmiş, vadesi geçen
  /// faturalar ve geçen günlerin market parası düşülmüş tahmini bakiye.
  int get estimatedBalance {
    var total = accountNow - current.essentials;
    for (final p in periods.skip(1)) {
      if (p.start > today) break;
      total += p.income;
      if (p.end <= today) total -= p.essentials;
      for (final b in p.bills) {
        if (b.date < today) total -= b.bill.amount;
      }
    }
    return total;
  }

  List<Period> get openGaps => periods.where((p) => p.openGap > 0).toList();

  Period? periodFor(Day key) {
    for (final p in periods.skip(1)) {
      if (p.key == key) return p;
    }
    return null;
  }

  /// [target] açığı kabul edilirse tam olarak ne ayrılır. Kabul edilmiş gibi
  /// yeniden hesaplar; bu planı değiştirmez.
  Fix fixFor(Period target) {
    if (target.index == 0 || target.openGap <= 0) return Fix(target, const []);
    final next = build(input._accepting(target.key), today);
    return Fix(target, next.acceptedSteps[target.key] ?? const []);
  }

  /// Kapanmayan açığı sonraki döneme taşır.
  void _carryDebts() {
    var debt = 0;
    for (final p in periods) {
      p._debt = debt;
      debt = p._over;
    }
  }

  /// Kabul edilmiş açık için ayrılanlar.
  final Map<Day, List<HoldStep>> acceptedSteps = {};

  List<HoldStep> _allocate(Period target) {
    var need = target.openGap;
    final steps = <HoldStep>[];
    for (var i = target.index - 1; i >= 0 && need > 0; i--) {
      final free = periods[i].spare;
      if (free <= 0) continue;
      final take = free < need ? free : need;
      steps.insert(0, HoldStep(periods[i], take));
      need -= take;
    }
    return steps;
  }

  static const int horizonDays = 60;
  static const int _maxPeriods = 12;

  static Plan build(PlanInput input, Day today) {
    // Maaş günleri: ilki gecikmiş olabilir, sonrakiler takvimden.
    final keys = <Day>[input.nextPay];
    final dates = <Day>[
      input.delayedTo != null && input.delayedTo! > input.nextPay
          ? input.delayedTo!
          : input.nextPay,
    ];
    final horizon = today.addDays(horizonDays);
    while (keys.length < _maxPeriods &&
        (keys.length < 3 || dates.last < horizon)) {
      final next = input.pay.firstAfter(keys.last);
      if (next == null) break;
      keys.add(next);
      dates.add(next > dates.last ? next : dates.last.addDays(1));
    }

    List<DueBill> dueIn(Day from, Day to) {
      final list = <DueBill>[
        for (final bill in input.bills)
          for (final date in bill.due.between(from, to))
            if ((bill.last == null || date <= bill.last!) &&
                !input.paid.contains(DueBill.keyOf(bill.id, date)))
              DueBill(bill, date),
      ];
      list.sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        return byDate != 0 ? byDate : a.bill.id.compareTo(b.bill.id);
      });
      return list;
    }

    // Yalnızca bugünden sonrakiler: günü geçen, onaylanınca bakiyeye girer.
    List<DueBill> extrasIn(Day from, Day to) => [
          for (final x in input.incomes)
            for (final d in x.due.between(from > today ? from : today, to))
              if ((x.last == null || d <= x.last!) &&
                  !input.got.contains(DueBill.keyOf(x.id, d)))
                DueBill(x, d),
        ]..sort((a, b) {
            final byDate = a.date.compareTo(b.date);
            return byDate != 0 ? byDate : a.bill.id.compareTo(b.bill.id);
          });

    int? earlyOf(Day start, int income, List<DueBill> bills,
        List<DueBill> extras, int spent) {
      int? low;
      var got = 0;
      for (final x in extras) {
        final cost = _essentials(input.essentialsPerWeek,
                start.daysUntil(x.date), input.unit) -
            spent;
        var at = income + got - (cost > 0 ? cost : 0);
        for (final b in bills) {
          if (b.date <= x.date) at -= b.bill.amount;
        }
        if (low == null || at < low) low = at;
        got += x.bill.amount;
      }
      return low;
    }

    final firstBudget = _essentials(
      input.essentialsPerWeek,
      input.asOf.daysUntil(dates.first),
      input.unit,
    ) + input.livingAdj;
    final essentialsLeft = firstBudget - input.spentEssentials;
    final firstBills = dueIn(input.asOf, dates.first);

    final firstIncome = input.balance -
        input.spentEssentials -
        input.spentOther -
        input.reserved;
    final firstExtras = extrasIn(input.asOf, dates.first);

    Period later(int i) {
      final bills = dueIn(dates[i], dates[i + 1]);
      final extras = extrasIn(dates[i], dates[i + 1]);
      final income = input.payFor(keys[i]);
      return Period._(
        index: i + 1,
        key: keys[i],
        start: dates[i],
        end: dates[i + 1],
        income: income,
        bills: bills,
        extras: extras,
        early: earlyOf(dates[i], income, bills, extras, 0),
        essentials: _essentials(
          input.essentialsPerWeek,
          dates[i].daysUntil(dates[i + 1]),
          input.unit,
        ),
        goal: input.saving.fold(0, (sum, s) => sum + s.at(i + 1)),
      );
    }

    final periods = <Period>[
      Period._(
        index: 0,
        key: input.asOf,
        start: input.asOf,
        end: dates.first,
        income: firstIncome,
        extras: firstExtras,
        early: earlyOf(input.asOf, firstIncome, firstBills, firstExtras,
            input.spentEssentials - input.livingAdj),
        bills: firstBills,
        essentials: essentialsLeft > 0 ? essentialsLeft : 0,
      ),
      for (var i = 0; i + 1 < dates.length; i++) later(i),
    ];

    final plan = Plan._(
      input,
      today,
      periods,
      firstBills.where((b) => b.date < today).toList(),
    );
    plan._carryDebts();
    // Önce yakın açık: borcu kapanınca sonrakiler de küçülür.
    for (final key in [...input.accepted]..sort()) {
      final target = plan.periodFor(key);
      if (target == null || target.openGap <= 0) continue;
      final steps = plan._allocate(target);
      for (final step in steps) {
        step.from._held += step.amount;
        target._covered += step.amount;
      }
      plan.acceptedSteps[key] = steps;
      plan._carryDebts();
    }
    return plan;
  }

  static int _essentials(int perWeek, int days, int unit) {
    if (days <= 0) return 0;
    final step = 7 * unit;
    return (perWeek * days + step - 1) ~/ step * unit;
  }
}
