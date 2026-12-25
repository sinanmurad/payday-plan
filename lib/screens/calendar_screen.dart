import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../app_scope.dart';
import '../engine/advisor.dart';
import '../engine/day.dart';
import '../engine/planner.dart';
import '../theme.dart';
import '../widgets/card_forms.dart';
import '../widgets/common.dart';
import '../widgets/forms.dart';
import '../widgets/horizon.dart';
import '../widgets/labels.dart';

/// Takvim: ay ay ne çıkacak, ne girecek, hangi gün payını aştın.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  int _shift = 0;

  /// null: sıradaki ödeme ya da maaş günü.
  Day? _picked;

  static int _month(Day d) => d.year * 12 + d.month - 1;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final dates = context.dates;
    final store = AppScope.of(context).store;
    final plan = store.plan;
    if (plan == null) return const SizedBox.shrink();
    final today = plan.today;
    final bills = <Day, List<DueBill>>{};
    final extras = <Day, List<DueBill>>{};
    final pays = <Day, Period>{};
    for (final p in plan.periods) {
      if (p.index > 0) pays[p.start] = p;
      for (final b in p.bills) {
        bills.putIfAbsent(b.date, () => []).add(b);
      }
      for (final x in p.extras) {
        extras.putIfAbsent(x.date, () => []).add(x);
      }
    }
    final under = {
      for (final x in balanceLine(plan))
        if (x.balance < 0) x.day,
    };
    // Günlük payın üstüne çıkılan günler; yazılan harcamalardan.
    final spent = <Day, int>{};
    for (final s in store.data!.spends) {
      if (!s.living && !s.auto && s.bill == null && s.day <= today) {
        spent[s.day] = (spent[s.day] ?? 0) + s.amount;
      }
    }
    bool over(Day d) =>
        (spent[d] ?? 0) > plan.perDay && (spent[d] ?? 0) >= m.unit;

    final now = _month(today);
    final lastDay = plan.periods.last.end.addDays(-1);
    final first = _month(store.flowSource!.start) - now;
    final last = _month(lastDay) - now;
    final month = now + _shift;
    final start = Day(month ~/ 12, month % 12 + 1, 1);
    final count = Day.daysInMonth(start.year, start.month);
    final weekStart = MaterialLocalizations.of(context).firstDayOfWeekIndex;
    // 1970-01-01 perşembeydi.
    final lead = ((start.number + 4) % 7 - weekStart) % 7;
    final events = {...bills.keys, ...pays.keys, ...extras.keys}
        .where((d) => d >= today)
        .toList()
      ..sort((a, b) => a.compareTo(b));
    final picked = _picked ?? events.firstOrNull ?? today;
    final ahead = plan.upcomingBills;
    final inset = MediaQuery.paddingOf(context).top;
    final back = backIfPushed(context);

    Widget cell(Day d) {
      final pay = pays.containsKey(d);
      final out = bills[d];
      final past = d < today;
      final isToday = d == today;
      final bad = under.contains(d) && !past;
      final ink = isToday ? Colors.white : AppColors.ink;
      final mark = pay
          ? const Icon(Icons.payments_rounded, size: 21, color: Color(0xFF7A4D00))
          : out != null && !past
              ? Tile(billLook(l, out.first.bill), size: 23, round: true)
              : extras.containsKey(d)
                  ? Tile(Look.of(Icons.add_rounded, Look.green),
                      size: 23, round: true)
                  : null;
      final events = [
        if (pay) l.payLabel,
        for (final b in out ?? const <DueBill>[])
          '${b.bill.name} ${m.formatMinus(b.bill.amount)}',
      ];
      return Semantics(
        key: ValueKey(d),
        button: true,
        selected: d == picked,
        label: [dates.long(d), ...events].join(', '),
        child: ExcludeSemantics(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _picked = d),
            child: Container(
              height: 54,
              padding: const EdgeInsets.only(top: 5),
              decoration: BoxDecoration(
                gradient: pay ? AppColors.gold : null,
                color: pay
                    ? null
                    : isToday
                        ? AppColors.ink
                        : bad
                            ? AppColors.warnCard
                            : over(d)
                                ? const Color(0xFFFFCDBF)
                                : past
                                    ? const Color(0xFFE0ECEC)
                                    : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: d == picked
                    ? Border.all(color: AppColors.coral, width: 3)
                    : null,
              ),
              // Kenarlık içeriği kaydırmasın.
              child: OverflowBox(
                maxHeight: 54,
                alignment: Alignment.topCenter,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${d.day}',
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                          fontSize: 15,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          color: ink),
                    ),
                    if (mark != null)
                      Padding(
                          padding: const EdgeInsets.only(top: 2), child: mark)
                    else if (isToday)
                      Container(
                        margin: const EdgeInsets.only(top: 7),
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                            color: AppColors.sun, shape: BoxShape.circle),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final cells = [
      for (var i = 0; i < lead; i++) null,
      for (var i = 0; i < count; i++) start.addDays(i),
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    void go(int to) => setState(() {
          _shift = to;
          _picked = null;
        });

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.ground,
        body: SingleChildScrollView(
          child: Stack(
            children: [
              Container(
                height: inset + 210,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF173F5A), Color(0xFF1F7480)],
                  ),
                ),
                foregroundDecoration: const BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(.8, -1),
                    radius: .9,
                    colors: [Color(0xA6FFB489), Color(0x00FFB489)],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                    12, inset + 8, 12, 24 + MediaQuery.paddingOf(context).bottom),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (back != null)
                      IconTheme.merge(
                        data: const IconThemeData(color: Colors.white),
                        child: const BackRow(color: Colors.white),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 4, 4, 14),
                      child: Row(
                        spacing: 8,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Heading(dates.fullMonth(start),
                                    size: 27, color: Colors.white),
                                Text(
                                  '${l.daysToPay(plan.daysLeft)} · ${l.yourBills} '
                                  '${m.format(ahead.fold(0, (a, b) => a + b.bill.amount))}',
                                  style: const TextStyle(
                                      fontSize: 15,
                                      height: 1.35,
                                      color: Colors.white),
                                ),
                              ],
                            ),
                          ),
                          _arrow(l.earlier, Icons.chevron_left_rounded,
                              _shift > first ? () => go(_shift - 1) : null),
                          _arrow(l.later, Icons.chevron_right_rounded,
                              _shift < last ? () => go(_shift + 1) : null),
                        ],
                      ),
                    ),
                    ExcludeSemantics(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          children: [
                            for (var i = 0; i < 7; i++)
                              Expanded(
                                child: Text(
                                  // 4 Ocak 1970 pazardı.
                                  DateFormat.E(context.lang).format(
                                      Day(1970, 1, 4)
                                          .addDays((weekStart + i) % 7)
                                          .toLocal(12)),
                                  maxLines: 1,
                                  textAlign: TextAlign.center,
                                  textScaler: TextScaler.noScaling,
                                  style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.onDeepMuted),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.ground,
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: AppColors.lift,
                      ),
                      child: Column(
                        spacing: 5,
                        children: [
                          for (var i = 0; i < cells.length; i += 7)
                            Row(
                              spacing: 5,
                              children: [
                                for (final d in cells.sublist(i, i + 7))
                                  Expanded(
                                    child: d == null
                                        ? const SizedBox(height: 54)
                                        : cell(d),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 12, 8, 22),
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 16,
                        runSpacing: 6,
                        children: [
                          _key(const Color(0xFFFFCDBF), l.overShare),
                          _key(const Color(0xFFFFC24D), l.payLabel),
                          if (under.isNotEmpty)
                            _key(AppColors.warnLine, l.shortRow),
                        ],
                      ),
                    ),
                    _DayPart(
                      day: picked,
                      pay: pays[picked],
                      out: bills[picked] ?? const [],
                      extras: extras[picked] ?? const [],
                      spent: spent[picked] ?? 0,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _arrow(String tip, IconData icon, VoidCallback? onTap) => IconButton(
        tooltip: tip,
        style: IconButton.styleFrom(
          backgroundColor: const Color(0x29FFFFFF),
          disabledBackgroundColor: const Color(0x14FFFFFF),
          foregroundColor: Colors.white,
          disabledForegroundColor: const Color(0x66FFFFFF),
        ),
        onPressed: onTap,
        icon: Icon(icon),
      );

  Widget _key(Color color, String text) => Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
                color: color, borderRadius: BorderRadius.circular(5)),
          ),
          Flexible(
            child: Text(text,
                style: const TextStyle(fontSize: 14, color: AppColors.muted)),
          ),
        ],
      );
}

/// Seçilen günün giren ve çıkanları.
class _DayPart extends StatelessWidget {
  const _DayPart({
    required this.day,
    required this.pay,
    required this.out,
    required this.extras,
    required this.spent,
  });

  final Day day;
  final Period? pay;
  final List<DueBill> out;
  final List<DueBill> extras;
  final int spent;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final store = AppScope.of(context).store;
    final plan = store.plan!;
    // Yalnızca bu dönemin ve yaklaşanların ödendiği söylenebilir.
    final open = {
      for (final b in store.billsAhead) b.key,
      for (final b in plan.upcomingBills) b.key,
    };
    final evenings = eveningValues(plan);
    final i = plan.today.daysUntil(day) + 1;
    final left = i >= 1 && i < evenings.length ? evenings[i] : null;
    var first = true;
    bool top() {
      final f = first;
      first = false;
      return f;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Heading(context.dates.long(day), size: 21),
        ),
        Panel(
          children: [
            if (pay != null)
              LookRow(
                first: top(),
                look: Look.of(Icons.payments_rounded, Look.yellow),
                title: l.payLabel,
                below: l.changeNumbers,
                amount: m.formatPlus(pay!.income),
                color: AppColors.green,
                onTap: () => editPay(context, pay!.key, pay!.start),
              ),
            for (final x in extras)
              LookRow(
                first: top(),
                look: Look.of(Icons.add_rounded, Look.green),
                title: x.bill.name,
                below: l.incomeRow,
                amount: m.formatPlus(x.bill.amount),
                color: AppColors.green,
              ),
            for (final b in out)
              LookRow(
                first: top(),
                look: billLook(l, b.bill),
                title: b.bill.name,
                below: open.contains(b.key)
                    ? l.payWithTitle
                    : context.dates.short(b.date),
                amount: m.formatMinus(b.bill.amount),
                onTap:
                    open.contains(b.key) ? () => payBill(context, b) : null,
              ),
            if (spent > 0)
              AmountRow(
                first: top(),
                label: l.flowOut,
                amount: m.format(spent),
              ),
            if (left != null)
              AmountRow(
                first: top(),
                label: l.eveningLeft,
                amount: m.format(left ~/ m.unit * m.unit),
                amountColor: left < 0 ? AppColors.warnText : AppColors.green,
              ),
            if (first)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                child: Text(l.allGoodTitle,
                    style: const TextStyle(
                        fontSize: 16, color: AppColors.muted)),
              ),
          ],
        ),
      ],
    );
  }
}
