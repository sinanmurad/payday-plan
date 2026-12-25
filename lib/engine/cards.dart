import 'day.dart';
import 'ledger.dart';
import 'planner.dart';
import 'recurrence.dart';

/// KREDİ KARTI KURALLARI
///  1. Kartla yapılan gider hesaptan o gün değil, kart ödemesi günü çıkar.
///     Aynı para hem gider hem ekstre olarak iki kez sayılmaz.
///  2. Kullanıcının yazdığı ekstre esastır: günlük giderler ve kartla ödenen
///     faturalar onun içindedir, onu büyütmez. Yalnızca gerçekten girilenler
///     ekstreyi aşarsa ya da plan dışı bir alışveriş yapılırsa büyür.
///  3. Kartla ödenen, limitten düşer; kart ödenince limit geri açılır.
///  4. Bir kısmı ödeniyorsa kalan, faiziyle sonraki ekstreye geçer.
class CreditCard {
  const CreditCard({
    required this.id,
    required this.name,
    required this.statement,
    required this.statementDue,
    required this.due,
    required this.asOf,
    this.closeDays = 10,
    this.base = -1,
    this.past = const [],
    this.seen = 0,
    this.part = 0,
    this.rateBps = 0,
    this.limit = 0,
    this.free = 0,
    this.limitAt,
  });

  /// Kullanılabilir limitin yazıldığı gün: o güne kadar olanlar içindedir.
  final Day? limitAt;

  final String id;
  final String name;

  /// [statementDue] günü ödenecek ekstre; kesilmediyse kullanıcının tahmini.
  final int statement;
  final Day statementDue;
  final Recurrence due;

  /// Ekstre tutarının girildiği gün.
  final Day asOf;

  /// Hesap kesiminden son ödeme gününe kadar geçen gün.
  final int closeDays;

  /// Ekstrenin, tek tek girilmiş kart harcamaları dışındaki kısmı (-1: tamamı).
  final int base;

  /// Önceki ekstrelerin aynı kısmı; en çok iki tane, yeniden eskiye.
  final List<int> past;

  /// Ekstre girilirken kayıtlı son harcama.
  final int seen;

  /// Her ay ödenen; 0: ekstrenin tamamı.
  final int part;

  /// Yıllık faiz, on binde.
  final int rateBps;

  /// Kart limiti; 0: yazılmadı.
  final int limit;

  /// Kayıttaki son duruma göre kullanılabilir limit (eksi olabilir).
  final int free;

  /// [day] günü yapılan ödeme, yazılan limitten zaten düşmüş mü? Yazıldığı gün
  /// bilinmiyorsa geçmiştekiler düşmüş sayılır.
  bool counts(Day day, Day today) =>
      limit > 0 && day < today && (limitAt == null || day <= limitAt!);

  /// [by] kadar limit açar (eksi: kullanır); limitin üstüne çıkmaz.
  CreditCard freed(int by) => limit == 0
      ? this
      : copyWith(free: free + by > limit ? limit : free + by);

  static const prefix = 'card:';
  static bool isCardBill(Bill b) => b.id.startsWith(prefix);
  String get billId => '$prefix$id';

  Day closeOf(Day due) => due.addDays(-closeDays);
  bool get exact => asOf > closeOf(statementDue);

  /// Sonraki aylar için olağan ekstre: son ekstrelerin ortalaması.
  int get usual {
    final all = [base < 0 ? statement : base, ...past];
    return (all.fold(0, (a, b) => a + b) + all.length - 1) ~/ all.length;
  }

  int _interest(int owed) =>
      owed <= 0 ? 0 : (owed * rateBps / 120000).ceil();

  /// Bugün geçerli olan sıradaki ödeme günü.
  Day? nextDue(Day today) =>
      due.firstAfter((today > statementDue ? today : statementDue).addDays(-1));

  /// Ekstre kesilmiş ama tutarı henüz girilmemişse o ekstrenin ödeme günü.
  Day? waiting(Day today) {
    final d = nextDue(today);
    if (d == null || today <= closeOf(d)) return null;
    return d == statementDue && exact ? null : d;
  }

  /// [day] günü yapılan harcamanın ödeneceği gün.
  Day? dueFor(Day day) {
    for (final d in due.between(statementDue, day.addDays(140))) {
      if (day <= closeOf(d)) return d;
    }
    return null;
  }

  /// [to] gününe kadar (hariç) ödenecek ekstreler.
  List<CardDue> dues(Day to, CardLoad load) {
    final result = <CardDue>[];
    var carried = 0;
    Day? last;
    for (final d in due.between(statementDue, to)) {
      final close = closeOf(d);
      final int billed;
      if (last == null) {
        final from = asOf.addDays(-1);
        final seenSpends = load.planned(from, close, after: seen);
        billed = exact
            ? statement
            : _max(_expected(statement, load), seenSpends) +
                load.extra(from, close, after: seen);
      } else {
        billed = carried +
            _interest(carried) +
            _max(part > 0 ? load.cycle : _expected(usual, load),
                load.planned(last, close)) +
            load.extra(last, close);
      }
      final pay = part == 0 || billed < part ? billed : part;
      carried = billed - pay;
      final window = last ?? close.addDays(-31);
      result.add(CardDue(
          d, billed, pay, load.unexplained(pay, load.extra(window, close))));
      last = close;
    }
    return result;
  }

  List<Bill> bills(Day to, CardLoad load) => [
        for (final x in dues(to, load))
          if (x.pay > 0)
            Bill(
              id: billId,
              name: name,
              amount: x.pay,
              due: Recurrence(Repeat.once, x.day),
            ),
      ];

  static int _max(int a, int b) => a > b ? a : b;

  /// Ekstre hiç yazılmadıysa karta yazılı giderler.
  int _expected(int known, CardLoad load) =>
      known > 0 || part > 0 ? known : load.cycle;

  /// Hesaptan bu karta ayda çıkan.
  int monthly(CardLoad load) => part > 0 ? part : _expected(usual, load);

  /// Bir kısmı ödenen kartın borcu ayda ne kadar büyüyor (eksi: küçülüyor).
  int growth(CardLoad load) => part == 0
      ? 0
      : load.monthly +
          _interest(statement > part ? statement - part : 0) -
          part;

  /// Borcun büyümemesi için ayda en az.
  int holdSteady(CardLoad load, int unit) =>
      (load.monthly + _interest(statement) + unit - 1) ~/ unit * unit;

  /// Taşınan borcu, yeni harcamalar düşüldükten sonra kalan ödemeyle.
  Debt? asDebt(CardLoad load, Day today) => part == 0 || statement <= part
      ? null
      : Debt(
          id: billId,
          name: name,
          owed: statement,
          asOf: today,
          payment: part > load.monthly ? part - load.monthly : 1,
          due: Recurrence(Repeat.monthly, nextDue(today) ?? today),
          rateBps: rateBps,
        );

  CreditCard copyWith({
    int? statement,
    Day? statementDue,
    Day? asOf,
    int? base,
    List<int>? past,
    int? seen,
    int? free,
    Day? limitAt,
  }) =>
      CreditCard(
        id: id,
        name: name,
        statement: statement ?? this.statement,
        statementDue: statementDue ?? this.statementDue,
        due: due,
        asOf: asOf ?? this.asOf,
        closeDays: closeDays,
        base: base ?? this.base,
        past: past ?? this.past,
        seen: seen ?? this.seen,
        part: part,
        rateBps: rateBps,
        limit: limit,
        free: free ?? this.free,
        limitAt: limitAt ?? this.limitAt,
      );

  CreditCard scaled(int to, int from) => CreditCard(
        id: id,
        name: name,
        statement: statement * to ~/ from,
        statementDue: statementDue,
        due: due,
        asOf: asOf,
        closeDays: closeDays,
        base: base < 0 ? -1 : base * to ~/ from,
        past: [for (final p in past) p * to ~/ from],
        seen: seen,
        // Sıfıra inerse "tamamı" anlamına gelmesin.
        part: part == 0 ? 0 : (part * to ~/ from < 1 ? 1 : part * to ~/ from),
        rateBps: rateBps,
        limit: limit * to ~/ from,
        free: free * to ~/ from,
        limitAt: limitAt,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'statement': statement,
        'statementDue': '$statementDue',
        'due': due.toJson(),
        'asOf': '$asOf',
        'closeDays': closeDays,
        'base': base,
        'past': past,
        'seen': seen,
        'part': part,
        'rate': rateBps,
        'limit': limit,
        'free': free,
        if (limitAt != null) 'limitAt': '$limitAt',
      };

  static CreditCard? tryParse(Object? j) {
    if (j is! Map || j['id'] is! String || j['name'] is! String) return null;
    final statement = j['statement'];
    final first = Day.tryParse(j['statementDue']);
    final due = Recurrence.tryParse(j['due']);
    final asOf = Day.tryParse(j['asOf']);
    if (statement is! int || statement < 0) return null;
    if (first == null || due == null || asOf == null) return null;
    int count(Object? v) => v is int && v > 0 ? v : 0;
    final close = count(j['closeDays']);
    final past = j['past'];
    return CreditCard(
      id: j['id'] as String,
      name: j['name'] as String,
      statement: statement,
      statementDue: first,
      due: due,
      asOf: asOf,
      closeDays: close < 1 || close > 31 ? 10 : close,
      base: j['base'] is int ? j['base'] as int : -1,
      past: [
        if (past is List)
          for (final p in past)
            if (p is int && p >= 0) p,
      ],
      seen: count(j['seen']),
      part: count(j['part']),
      rateBps: count(j['rate']),
      limit: count(j['limit']),
      free: j['free'] is int ? j['free'] as int : 0,
      limitAt: Day.tryParse(j['limitAt']),
    );
  }
}

/// Bir kart ödemesi: [billed] ekstrenin tamamı, [pay] hesaptan çıkacak olan.
class CardDue {
  const CardDue(this.day, this.billed, this.pay, this.rest);
  final Day day;
  final int billed;
  final int pay;

  /// Ödemenin, yazılı giderlerle açıklanmayan kısmı.
  final int rest;
}

/// Karta yazılı giderler, ödemeler ve sonradan girilen harcamalar.
class CardLoad {
  CardLoad({
    required String card,
    required List<Living> living,
    required List<Bill> bills,
    required List<Spend> spends,
    required int unit,
    this.total = 0,
    this.listed = 0,
  })  : _spends = spends.where((s) => s.card == card).toList(),
        cycle = _cycle(card, living, bills, unit);

  /// En uzun ekstre döneminde (31 gün) karta girebilecek olan.
  final int cycle;

  /// Her ekranda aynı rakam görünsün diye aylık karşılığı da budur.
  int get monthly => cycle;

  /// Bütün kartların aylık ödemesi ve kartlara yazılı bütün giderler.
  final int total;
  final int listed;
  final List<Spend> _spends;

  /// [pay] ödemesinin neye gittiği yazılmamış kısmı. Hangi faturanın hangi
  /// kartla ödendiği değişebildiği için bütün kartlara birlikte bakılır.
  int unexplained(int pay, int extra) {
    final all = total > 0 ? total : pay;
    final known = total > 0 ? listed : cycle;
    final rest = known >= all ? 0 : pay * (all - known) ~/ all;
    return rest > extra ? rest - extra : 0;
  }

  /// [card] null: hepsi.
  static int _cycle(
      String? card, List<Living> living, List<Bill> bills, int unit) {
    var total = 0;
    for (final x in living) {
      if (card != null && x.pay != card) continue;
      total += switch (x.every) {
        Every.day => x.amount * 31,
        Every.week => (x.amount * 31 + 6) ~/ 7,
        Every.month => x.amount,
      };
    }
    for (final b in bills) {
      if (card != null && b.pay != card) continue;
      total += switch (b.due.repeat) {
        Repeat.weekly => b.amount * 5,
        Repeat.biweekly => b.amount * 3,
        Repeat.fourweekly || Repeat.semimonthly => b.amount * 2,
        Repeat.monthly => b.amount,
        Repeat.yearly || Repeat.once => 0,
      };
    }
    return (total + unit - 1) ~/ unit * unit;
  }

  /// ([from], [to]] aralığında girilen plan dışı kart harcamaları.
  int extra(Day from, Day to, {int after = 0}) => _sum(from, to, after, false);

  /// Aynı aralıkta girilen günlük giderler ve kartla ödenen faturalar.
  int planned(Day from, Day to, {int after = 0}) =>
      _sum(from, to, after, true);

  int _sum(Day from, Day to, int after, bool living) {
    var total = 0;
    for (final s in _spends) {
      if (s.living == living && s.day > from && s.day <= to && s.id > after) {
        total += s.amount;
      }
    }
    return total;
  }

  static int cycleOf(
          List<Living> living, List<Bill> bills, int unit) =>
      _cycle(null, living, bills, unit);
}

/// Kartların aylık toplamı ile kartlara yazılı giderlerin toplamı.
/// [living] ve [bills]: yalnızca kartla ödenenler.
(int, int) cardTotals(List<CreditCard> cards, List<Living> living,
    List<Bill> bills, int unit) {
  final total = cards.fold<int>(
      0, (sum, c) => sum + (c.part > 0 ? c.part : c.usual));
  return (total, CardLoad.cycleOf(living, bills, unit));
}

/// Kesim ile son ödeme arasındaki olağan süre (kullanıcı değiştirebilir).
int defaultCloseDays(String currency) => switch (currency) {
      'TRY' || 'BRL' => 10,
      'KRW' => 14,
      'JPY' => 27,
      _ => 21,
    };

/// [due] gününden önceki, ayın [day]. günü olan son tarih kaç gün önce?
int closeDaysFor(Day due, int day) {
  var y = due.year;
  var m = due.month;
  for (var i = 0; i < 2; i++) {
    final d = Day.clamped(y, m, day);
    if (d < due) return d.daysUntil(due);
    if (--m < 1) {
      m = 12;
      y--;
    }
  }
  return 31;
}

const _cardWords = [
  'kredi kart', 'credit card', 'creditcard', 'kreditkart', 'kreditna kart', //
  'tarjeta', 'cartão', 'cartao', 'carta di credito', 'carte de cr',
  'carte bancaire', 'kreditkort', 'kreditn', 'кредитна карт', 'πιστωτικ',
  'カード', '카드', 'بطاقة', 'visa', 'mastercard', 'master card', 'amex',
  'bonus kart', 'maximum kart', 'kartı', 'kartım',
];

/// Ad kredi kartına benziyor mu? Yalnızca soru sormak için; karar kullanıcıda.
bool looksLikeCard(String name) {
  final n = name.toLowerCase().replaceAll('i̇', 'i');
  return _cardWords.any(n.contains);
}

/// Aylık ödeme olarak yazılmış kartı karta çevirir; kimliği aynı kalır.
CreditCard cardFromBill(Bill b, Day today, int closeDays) {
  final next = b.due.firstAfter(today.addDays(-1)) ?? b.due.anchor;
  return CreditCard(
    id: b.id,
    name: b.name,
    statement: b.amount,
    statementDue: next,
    due: b.due,
    asOf: today,
    closeDays: closeDays,
  );
}

List<Bill> likelyCards(List<Bill> bills) => bills
    .where((b) => b.due.repeat == Repeat.monthly && looksLikeCard(b.name))
    .toList();

/// Aynı kart hem kart hem fatura olarak mı yazılmış? "Ayşe" ile
/// "Ayşe kredi kartı" aynıdır; "Ziraat kredi" ile "Ziraat kredi kartı" değil.
bool sameCard(String bill, String card) {
  String plain(String s) =>
      s.trim().toLowerCase().replaceAll('i̇', 'i').replaceAll('ı', 'i');
  String bare(String s) => looksLikeCard(s)
      ? plain(s).replaceAll(_cardPart, '').replaceAll(RegExp(r'\s+'), ' ').trim()
      : plain(s);
  if (plain(bill) == plain(card)) return true;
  final a = bare(bill);
  return a.isNotEmpty && a == bare(card);
}

final _cardPart = RegExp(r'(kredi|bonus|maximum)? ?karti?m?(?=\s|$)|credit ?card'
    r'|tarjeta( de cr[eé]dito)?|cart[aã]o( de cr[eé]dito)?|carta di credito'
    r'|carte (de cr[eé]dit|bancaire)|kreditkarte|kreditkort'
    r'|visa|master ?card|amex');
