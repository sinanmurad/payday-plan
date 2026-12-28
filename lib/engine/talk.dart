import 'advisor.dart';
import 'brief.dart';
import 'cards.dart';
import 'command.dart';
import 'day.dart';
import 'economist.dart';
import 'habits.dart';
import 'ledger.dart';
import 'money.dart';
import 'planner.dart';
import 'recurrence.dart';

/// EKONOMİSTİN RAKAMLARI. Hepsi burada, ana ekranın kullandığı plandan çıkar;
/// sunucu da yapay zeka da hesap yapmaz. Yapay zeka tutar yerine `{free}` gibi
/// bir ad yazar, tutarı telefon yerleştirir. Adı burada olmayan rakam ekrana
/// çıkamaz.
class Talk {
  Talk._(this._m, this._date);

  final Money _m;
  final String Function(Day) _date;

  /// Ad → (ekrandaki yazı, ne olduğu).
  final Map<String, (String, String)> values = {};

  /// Uygulamanın vardığı sonuçlar, önemliden önemsize.
  final List<String> findings = [];

  /// Bu soru için yapılan hesaplar.
  final List<String> results = [];

  static final token = RegExp(r'\{([a-z][a-z0-9_]*)\}');

  /// Adların yerine rakamlar; bilinmeyen ad varsa null.
  String? fill(String raw) {
    var known = true;
    final text = raw.replaceAllMapped(token, (m) {
      final v = values[m[1]];
      if (v == null) known = false;
      return v?.$1 ?? '';
    });
    return known ? text : null;
  }

  Map<String, Object?> toJson() => {
        'values': {for (final e in values.entries) e.key: [e.value.$1, e.value.$2]},
        'findings': findings,
        'results': results,
      };

  String _put(String key, String text, String means) {
    values[key] = (text, means);
    return '{$key}';
  }

  String _money(String key, int v, String means) => _put(
      key, v < 0 || v % _m.unit == 0 ? _m.format(v) : _m.formatFloor(v), means);
  String _day(String key, Day d, String means) => _put(key, _date(d), means);
  String _count(String key, int n, String means) => _put(key, '$n', means);
}

/// [calc]: sorudan anlaşılan hesap istekleri. [date]: tarihin ekrandaki hali.
Talk talkOf(
  Facts f,
  Money money,
  Brief brief, {
  required String Function(Day) date,
  required Map<String, int> cardsLeft,
  Object? calc,
}) {
  final t = Talk._(money, date);
  final plan = f.plan;
  final now = plan.current;
  final today = plan.today;
  final unit = money.unit;
  final code = {for (final e in brief.items.entries) e.value.id: e.key};
  String? of(Bill b) {
    final id = b.id.startsWith(CreditCard.prefix)
        ? b.id.substring(CreditCard.prefix.length)
        : b.id.startsWith('debt:')
            ? b.id.substring(5)
            : b.id;
    return code[id] == null ? null : '[${code[id]}]';
  }

  // ---- Maaşa kadar
  final short = now.openGap > 0;
  t._put('account', money.format(plan.inAccount),
      'money in the account now');
  final payday =
      t._day('salary_date', plan.nextPayday, 'the day the next salary comes');
  final days = t._count('days', plan.daysLeft,
      'number of days until the next salary, today included');
  final salary = t._money('salary', plan.input.payFor(plan.input.nextPay),
      'the next salary');
  final free = t._money('free', plan.safeToSpend,
      'money that is really free until the next salary, after all payments and everyday costs until then');
  if (short) {
    final gap = t._money('gap', _up(now.openGap, unit),
        'money that is missing before the next salary');
    final risk = now.unpaidBills.where((b) => of(b.bill) != null).firstOrNull;
    t.findings.add('URGENT SHORTAGE: $gap is missing before $payday. '
        'Nothing is free to spend.'
        '${risk == null ? '' : ' The payment at risk is ${of(risk.bill)}, ${t._money('risk_amount', risk.bill.amount, 'the payment at risk')}, due ${t._day('risk_date', risk.date, 'due day of the payment at risk')}. Way out: ask to pay it after $payday.'}');
  } else {
    final left = todayLeft(plan, f.spends);
    final share = left >= unit
        ? '${t._money('today', left, 'what can still be spent today; spending this much every day uses up all the free money by payday')} can still be spent today'
        : plan.daysLeft > 1
            ? 'today\'s share is used up; from tomorrow it is ${t._money('tomorrow', plan.safeToSpend ~/ (plan.daysLeft - 1), 'daily amount from tomorrow until the salary')} a day'
            : 'today\'s share is used up';
    t.findings.add('UNTIL THE SALARY on $payday ($days days): $free is free '
        'after every payment and everyday cost; $share. It is not savings: '
        'only what is not spent is saved.');
    if (plan.safeToSpend >= 10 * unit) {
      t.findings.add('COULD PUT ASIDE NOW: '
          '${t._money('half_free', roundDown(plan.safeToSpend ~/ 2, unit), 'half of the free money, a realistic amount to put aside now')}'
          ', half of the free money.');
    }
    // Rakamın dökümü ekranda kartla gösterilir; burada yalnızca büyükleri.
    final parts = [...plan.freeParts.where((p) => p.amount < 0)]
      ..sort((a, b) => a.amount.compareTo(b.amount));
    for (final (i, p) in parts.take(3).indexed) {
      final what = switch (p.kind) {
        FreeKind.living => 'the everyday costs paid from the account until the salary',
        FreeKind.bill => 'the payment ${of(p.due!.bill) ?? ''}',
        FreeKind.held =>
          'money kept for payments after the salary that the salary alone does not cover',
        FreeKind.reserved => 'savings lying in the same account',
        FreeKind.extra => 'other income',
        FreeKind.notYet => 'income that has not arrived yet',
      };
      t.findings.add('${i == 0 ? 'WHY THE FREE AMOUNT IS NOT HIGHER, biggest first' : 'Then'}: '
          '${t._money('why${i + 1}', -p.amount, 'taken from the account money for $what')} is set aside for $what.');
    }
  }

  // ---- Sıradaki ödemeler
  final unready = {
    for (final p in plan.periods)
      for (final b in p.unpaidBills) b.key,
  };
  final next = [
    for (final p in plan.periods)
      for (final b in p.bills)
        if (b.date >= today && of(b.bill) != null) b,
  ]..sort((a, b) => a.date.compareTo(b.date));
  for (final (i, b) in next.take(3).indexed) {
    t.findings.add('PAYMENT ${i == 0 ? 'NEXT' : 'AFTER THAT'}: ${of(b.bill)}, '
        '${t._money('pay${i + 1}', b.bill.amount, 'amount of the payment ${of(b.bill)}')} on '
        '${t._day('pay${i + 1}_date', b.date, 'due day of the payment ${of(b.bill)}')}; '
        '${unready.contains(b.key) ? 'its money is NOT ready' : b.date < plan.nextPayday ? 'its money is already set aside in the account' : 'it is paid from the coming salary'}.');
  }

  // ---- Bir sonraki maaş dönemi: aynı planın ikinci dönemi.
  if (plan.periods.length > 1) {
    final p = plan.periods[1];
    final end = t._day('next_end', p.end, 'the salary day after the next one');
    final gap = p.openGap > 0
        ? '${t._money('next_gap', _up(p.openGap, unit), 'missing in the salary period after the next salary')} is MISSING before $end'
        : '${t._money('next_free', p.free, 'free from the next salary until the one after it')} stays free until $end';
    t.findings.add('AFTER THE SALARY: $salary comes on $payday. '
        '${t._money('next_bills', p.billsTotal, 'payments, cards and debts between the next salary and the one after')} goes to payments'
        '${p.essentials > 0 ? ', ${t._money('next_living', p.essentials, 'everyday costs in that salary period')} to everyday costs' : ''}'
        '${p.held > 0 ? ', ${t._money('next_held', p.held, 'kept from it for later payments')} is kept for later payments' : ''}; $gap.');
  }

  // ---- Olağan ay
  final report = reportFor(f);
  if (report.health == Health.deficit) {
    t.findings.add('EVERY MONTH '
        '${t._money('month_short', _up(-report.month.left, unit), 'missing in an ordinary month: more goes out than comes in')} is missing: more goes out than comes in.');
    for (final (i, c) in report.cuts.take(2).indexed) {
      if (code[c.item.id] == null) continue;
      t.findings.add('CUT: [${code[c.item.id]}] down to '
          '${t._money('cut${i + 1}_to', c.to, 'suggested new amount of [${code[c.item.id]}] a ${c.item.every.name}')} a ${c.item.every.name} saves '
          '${t._money('cut${i + 1}', c.saves, 'saved a month by that cut')} a month.');
    }
  }

  // ---- Günlük hayat
  final day = f.living.fold(0, (a, x) => a + x.perWeek) ~/ 7;
  if (day >= unit) {
    final top = [...f.living]..sort((a, b) => b.perYear.compareTo(a.perYear));
    final card = f.living
            .where((x) => f.onCard(x.pay))
            .fold(0, (a, x) => a + x.perWeek) ~/
        7;
    t.findings.add('DAILY LIFE: the listed everyday costs are '
        '${t._money('living_day', day, 'all listed everyday costs, a day')} a day. Biggest: ${[
      for (final x in top.take(3))
        if (code[x.id] case final String c)
          '[$c] ${t._money('${c.toLowerCase()}_amount', x.amount, '[$c], a ${x.every.name}')} a ${x.every.name}',
    ].join(', ')}.'
        '${card >= unit ? ' ${t._money('living_card', card, 'part of the everyday costs paid by card, a day')} a day of it is paid by card and leaves the account on the card payment day.' : ''}');
  } else {
    t.findings.add('NO EVERYDAY COSTS ARE LISTED (food, transport): they are '
        'in no number here. Ask how much they are a day.');
  }

  // ---- Kartlar ve borçlar
  for (final c in f.cards.take(4)) {
    final k = code[c.id];
    if (k == null) continue;
    final id = k.toLowerCase();
    final load = f.loadOf(c);
    var s = 'CARD [$k]: ${t._money('${id}_pay', c.monthly(load), 'paid to card [$k] in an ordinary month')} is paid to it a month';
    if (cardsLeft[c.id] case final int left) {
      s += left <= 0
          ? '; it is full, nothing more can be spent on it'
          : '; ${t._money('${id}_left', left, 'can still be spent on card [$k]')} can still be spent on it';
      if (c.limit - left > 0) {
        s += ', ${t._money('${id}_used', c.limit - left, 'used on card [$k], still to be paid')} is used';
      }
    }
    final grows = c.growth(load);
    if (grows >= unit) {
      s += '. Its debt GROWS by ${t._money('${id}_grows', grows, 'the debt of card [$k] grows by this a month')} a month';
    }
    t.findings.add('$s.');
  }
  for (final d in f.debts.take(3)) {
    final k = code[d.id];
    if (k == null) continue;
    final id = k.toLowerCase();
    final end = d.payoff().end;
    t.findings.add('DEBT [$k]: '
        '${t._money('${id}_owed', d.owed, 'still owed on [$k]')} is left, '
        '${t._money('${id}_pay', d.payment, 'monthly payment of [$k]')} a month; '
        '${end == null ? 'this payment never ends it' : 'it ends ${t._day('${id}_end', end, 'the last payment of [$k]')}'}.');
  }
  for (final g in f.goals.where((g) => !g.isCushion).take(3)) {
    final k = code[g.id];
    if (k == null) continue;
    final id = k.toLowerCase();
    t.findings.add('GOAL [$k]: ${t._money('${id}_saved', g.saved, 'already saved for [$k]')} of '
        '${t._money('${id}_target', g.target, 'target of [$k]')} is saved.');
  }

  // ---- Tasarruf ve alışkanlık
  final habits = f.living.where((x) => x.cat.isHabit).toList()
    ..sort((a, b) => b.perYear.compareTo(a.perYear));
  for (final (i, x) in habits.take(2).indexed) {
    if (code[x.id] == null) continue;
    t.findings.add('IDEA: halving [${code[x.id]}] saves '
        '${t._money('idea${i + 1}', x.perYear ~/ 24, 'saved a month by halving [${code[x.id]}]')} a month, '
        '${t._money('idea${i + 1}_year', x.perYear ~/ 2, 'saved a year by halving [${code[x.id]}]')} a year.');
  }
  final h = habitsOf(f);
  final own = f.spends.where((s) => !s.auto && s.bill == null && s.day <= today);
  int since(int n) => own
      .where((s) => s.day.daysUntil(today) < n)
      .fold(0, (a, s) => a + s.amount);
  final month = since(30);
  if (month == 0) {
    t.findings.add('NO RECORDS: nothing was written down in the last month; '
        'nothing can be said about habits.');
  } else {
    final sums = <Cat, int>{};
    for (final s in own.where((s) => s.day.daysUntil(today) < 30)) {
      sums[s.cat] = (sums[s.cat] ?? 0) + s.amount;
    }
    final most = sums.entries.reduce((a, b) => b.value > a.value ? b : a);
    t.findings.add('RECORDED SPENDING: '
        '${t._money('spent_month', month, 'spending the person wrote down in the last thirty days')} in the last thirty days, '
        '${t._money('spent_week', since(7), 'spending written down in the last seven days')} in the last seven. '
        'Most went to ${most.key.name}: ${t._money('spent_top', most.value, 'written down for ${most.key.name} in the last thirty days')}.'
        '${h.daysWithRecords < 7 ? ' FEW RECORDS: only a few days were written down, so do not judge habits.' : ''}');
    if (h.weekendPerDay > 0 && h.weekdayPerDay > 0) {
      t.findings.add('WEEKEND: ${t._money('weekend_day', h.weekendPerDay, 'recorded spending on a weekend day, average')} a day at weekends, '
          '${t._money('weekday_day', h.weekdayPerDay, 'recorded spending on a weekday, average')} on weekdays.');
    }
  }

  if (calc is List) _compute(t, f, brief, calc);
  return t;
}

int _up(int v, int unit) => (v + unit - 1) ~/ unit * unit;

/// Sorulan "ya şöyle olursa" hesapları, gerçek plan motoruyla.
void _compute(Talk t, Facts f, Brief brief, List<Object?> calc) {
  final plan = f.plan;
  final today = plan.today;
  final unit = t._m.unit;
  // En dar maaş dönemi: her maaştan ancak bu kadarı ayrılabilir.
  int least(Plan p) => p.periods.skip(1).fold<int?>(
          null, (a, x) => a == null || x.free < a ? x.free : a) ??
      0;
  final room = least(plan);
  var freed = 0;
  var n = 0;
  for (final c in calc.take(4)) {
    if (c is! Map) continue;
    final r = 'r${++n}';
    final raw = c['amount'];
    final v = raw is num && raw.isFinite && raw >= 0
        ? (raw * unit).round().clamp(0, Money.maxAmount)
        : null;
    final months =
        c['months'] is int ? (c['months'] as int).clamp(0, 120) : 0;
    final item = c['item'] is String ? brief.find(c['item'] as String) : null;
    final day = Day.tryParse(c['date']);
    String k() => item == null
        ? ''
        : '[${brief.items.entries.firstWhere((e) => identical(e.value, item)).key}]';
    switch (c['kind']) {
      case 'buy' when v != null && v > 0:
        final card = item?.kind == ItemKind.card
            ? f.cards.where((x) => x.id == item!.id).firstOrNull
            : null;
        final a = checkBuy(plan, v, card: card);
        final what = t._money('${r}_amount', v, 'the price asked about');
        var s = 'SPENDING $what ${card == null ? 'NOW FROM THE ACCOUNT' : 'BY CARD ${k()}'}: verdict ${switch (a.verdict) {
          Verdict.yes => 'YES, possible',
          Verdict.tight => 'TIGHT, possible but it gets thin',
          Verdict.no => 'NO',
        }}.';
        if (card != null) {
          s += ' The free money of today does not change; it is added to the card payment.';
        } else if (a.verdict != Verdict.no) {
          final rest = plan.safeToSpend - v;
          s += ' ${t._money('${r}_rest', rest, 'free until the salary after this purchase')} stays free until {salary_date}';
          if (plan.daysLeft > 1) {
            s += ', ${t._money('${r}_tomorrow', rest ~/ (plan.daysLeft - 1), 'daily amount from tomorrow after this purchase')} a day from tomorrow';
          }
          s += '.';
        }
        if (a.gap != null) {
          s += ' It would leave ${t._money('${r}_gap', _up(a.gapAmount, unit), 'missing because of this purchase')} missing before ${t._day('${r}_gap_date', a.gap!.end, 'until when it would be missing')}.';
        }
        if (a.earliest != null) {
          s += ' Possible from ${t._day('${r}_from', a.earliest!, 'first day this can be bought')}.';
        }
        t.results.add(s);
      case 'daily' when v != null && v > 0:
        final need = v * plan.daysLeft;
        final fits = need <= plan.safeToSpend;
        t.results.add('SPENDING ${t._money('${r}_day', v, 'the daily amount asked about')} A DAY on top of the listed costs: '
            '${t._money('${r}_total', need, 'that daily amount until the salary, in total')} until {salary_date}. '
            '${fits ? 'It FITS: ${t._money('${r}_rest', plan.safeToSpend - need, 'free money still there on salary day')} of the free money is still there on that day.' : 'It does NOT fit: the free money is used up on ${t._day('${r}_out', today.addDays(plan.safeToSpend ~/ v), 'the day the free money runs out')}.'}');
      case 'save':
        final goal = item?.kind == ItemKind.goal
            ? f.goals.where((g) => g.id == item!.id).firstOrNull
            : null;
        final target = v != null && v > 0 ? v : goal?.remaining ?? 0;
        if (target <= 0) continue;
        final want = t._money('${r}_target', target, 'the amount to save');
        var s = 'SAVING $want: ';
        if (months > 0) {
          final until = Day.clamped(today.year, today.month + months, today.day);
          final pays = plan.input.pay
              .between(plan.nextPayday, until.addDays(1))
              .length;
          if (pays == 0) {
            s += 'no salary comes until then, so only the free money of now counts: {free}.';
          } else {
            final per = (target / pays / unit).ceil() * unit;
            s += 'until ${t._day('${r}_date', until, 'the target day')} there are ${t._count('${r}_pays', pays, 'number of salaries until the target day')} salaries, so ${t._money('${r}_per', per, 'to put aside from each salary to reach the target in time')} from each. '
                '${room <= 0 ? 'NOT POSSIBLE now: the salaries are used up by payments and everyday costs.' : per > room ? 'NOT POSSIBLE in that time: at most ${t._money('${r}_room', room, 'the most that stays free from one salary')} stays free from one salary.' : per * 2 <= room ? 'POSSIBLE: ${t._money('${r}_rest', room - per, 'free from a salary after putting that aside')} stays free from each salary.' : 'HARD: only ${t._money('${r}_rest', room - per, 'free from a salary after putting that aside')} stays free from each salary.'}';
          }
        }
        final pace = roundDown(room ~/ 2, unit);
        final reach = reachDay(plan, target, pace);
        if (pace > 0 && reach != null) {
          s += ' A realistic pace is ${t._money('${r}_pace', pace, 'a realistic amount to put aside from each salary')} from each salary; that reaches it on ${t._day('${r}_reach', reach, 'when the target is reached at the realistic pace')}.';
        }
        t.results.add(s);
      case 'reduce':
        final x = f.living.where((x) => x.id == item?.id).firstOrNull;
        final b = f.bills.where((x) => x.id == item?.id).firstOrNull;
        final old = x?.amount ?? b?.amount;
        final to = v ?? 0;
        if (old == null || to >= old) continue;
        final year = x != null
            ? x.perYear - (to == 0 ? 0 : x.copyWith(amount: to).perYear)
            : b!.perYear - (to == 0 ? 0 : b.copyWith(amount: to).perYear);
        freed += year ~/ 12;
        t.results.add('REDUCING ${k()} from ${t._money('${r}_old', old, 'amount of ${k()} now')} to '
            '${to == 0 ? 'nothing' : t._money('${r}_new', to, 'the new amount of ${k()}')}: saves ${t._money('${r}_month', year ~/ 12, 'saved a month')} a month, '
            '${t._money('${r}_year', year, 'saved a year')} a year.'
            '${months > 0 ? ' In the period asked about: ${t._money('${r}_total', year * months ~/ 12, 'saved in the period asked about')}.' : ''}'
            '${f.onCard(x?.pay ?? b?.pay) ? ' It is paid by card, so it shows up as a lower card payment.' : ''}');
      case 'income' when v != null && v > 0:
        final was = plan.input.rateAt(plan.input.nextPay);
        final diff = v - was;
        final yearly = Bill(id: '', name: '', amount: diff.abs(), due: plan.input.pay).perYear;
        if (diff > 0) freed += yearly ~/ 12;
        t.results.add('SALARY ${t._money('${r}_new', v, 'the new salary')} instead of ${t._money('${r}_old', was, 'the salary now')}: '
            '${t._money('${r}_diff', diff.abs(), 'difference on every salary')} ${diff >= 0 ? 'MORE' : 'LESS'} each time, ${t._money('${r}_year', yearly, 'difference in a year')} a year. '
            '${room + diff < 0 ? 'Then ${t._money('${r}_gap', _up(-room - diff, unit), 'missing from each salary then')} would be missing from a salary.' : 'Then ${t._money('${r}_rest', room + diff, 'free from the tightest salary then')} stays free from the tightest salary (now ${t._money('${r}_room', room, 'free from the tightest salary now')}).'}');
      case 'newCost' when v != null && v > 0:
        final from = Day.clamped(today.year, today.month + 1, today.day);
        final next = Plan.build(
            plan.input.copyWith(bills: [
              ...plan.input.bills,
              Bill(id: 'new', name: '', amount: v, due: Recurrence(Repeat.monthly, from)),
            ]),
            today);
        final gap = next.openGaps
            .where((p) => p.openGap > (plan.periodFor(p.key)?.openGap ?? 0))
            .firstOrNull;
        final rest = least(next);
        t.results.add('NEW COST ${t._money('${r}_amount', v, 'the new monthly cost')} EVERY MONTH: '
            '${gap != null ? 'verdict NO: ${t._money('${r}_gap', _up(gap.openGap, unit), 'missing because of the new cost')} would be missing before ${t._day('${r}_gap_date', gap.end, 'until when it would be missing')}.' : 'verdict ${rest * 2 >= room ? 'YES' : 'TIGHT'}: ${t._money('${r}_rest', rest, 'free from the tightest salary with the new cost')} stays free from the tightest salary (now ${t._money('${r}_room', room, 'free from the tightest salary now')}).'}');
      case 'payExtra':
        final d = f.debts
                .where((x) => x.id == item?.id)
                .firstOrNull ??
            (f.debts.length == 1 ? f.debts.single : null);
        final extra = v != null && v > 0 ? v : roundDown(freed, unit);
        if (d == null || extra <= 0) continue;
        final was = d.payoff();
        final will = Debt(
                id: d.id, name: '', owed: d.owed, asOf: d.asOf, //
                payment: d.payment + extra, due: d.due, rateBps: d.rateBps)
            .payoff();
        if (will.end == null) continue;
        t.results.add('PAYING ${t._money('${r}_extra', extra, 'extra debt payment a month')} MORE A MONTH on [${brief.items.entries.firstWhere((e) => e.value.id == d.id).key}]: it ends ${t._day('${r}_end', will.end!, 'when the debt ends with the extra payment')}'
            '${was.end == null ? '' : ' instead of ${t._day('${r}_was', was.end!, 'when the debt ends now')}'}.'
            '${was.interest - will.interest >= unit ? ' That saves ${t._money('${r}_interest', was.interest - will.interest, 'interest saved')} of interest.' : ''}');
      case 'forecast':
        final m = months > 0 ? months : 6;
        final left = monthOf(f).left;
        t.results.add('NEXT ${t._count('${r}_months', m, 'number of months asked about')} MONTHS, ordinary months: after the listed payments and everyday costs '
            '${left < 0 ? '${t._money('${r}_short', _up(-left * m, unit), 'missing in total by then')} is MISSING in total by then.' : '${t._money('${r}_left', left, 'left in an ordinary month for everything not listed')} a month is left for everything not listed. If half of it is put aside every month, that makes ${t._money('${r}_half', left ~/ 2 * m, 'put aside by then when half is saved every month')}. Nothing is saved by itself.'}');
      case 'onDay' when day != null && day >= today:
        final line = balanceLine(plan);
        final at = line.where((x) => x.day == day).firstOrNull;
        if (at == null) {
          t.results.add('THAT DAY is too far away; the plan sees until ${t._day('${r}_until', line.last.day, 'the last day the plan can see')}.');
          continue;
        }
        final due = [
          for (final p in plan.periods)
            for (final b in p.bills)
              if (b.date == day) b,
        ];
        t.results.add('ON ${t._day('${r}_date', day, 'the day asked about')}: '
            '${at.payday ? 'a salary comes. ' : ''}'
            '${due.isEmpty ? 'no payment is due. ' : 'due that day: ${[
                for (final (i, b) in due.take(3).indexed)
                  '${brief.items.entries.where((e) => b.bill.id.endsWith(e.value.id)).map((e) => '[${e.key}]').firstOrNull ?? 'a payment'} ${t._money('${r}_due${i + 1}', b.bill.amount, 'due on the day asked about')}',
              ].join(', ')}. '}'
            '${at.balance < 0 ? 'The account would be ${t._money('${r}_minus', _up(-at.balance, unit), 'below zero in the account that evening')} BELOW ZERO that evening.' : 'About ${t._money('${r}_balance', at.balance, 'in the account that evening if only the listed costs and payments happen')} is in the account that evening if only listed costs and payments happen.'}');
      default:
        n--;
    }
  }
}
