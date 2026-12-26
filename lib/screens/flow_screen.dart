import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../app_scope.dart';
import '../engine/advisor.dart';
import '../engine/day.dart';
import '../engine/economist.dart';
import '../engine/flow.dart';
import '../engine/ledger.dart';
import '../engine/money.dart';
import '../l10n/app_localizations.dart';
import '../services/plan_store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/labels.dart';
import '../widgets/tip_card.dart';
import 'analysis_screen.dart';

/// Her kalemin rengi her ekranda ve her dönemde aynıdır.
Color flowColor(FlowItem x) => switch (x.kind) {
      FlowKind.bills => const Color(0xFF5B4A86),
      FlowKind.cards => const Color(0xFF1D5F8C),
      FlowKind.debts => AppColors.warnBar,
      FlowKind.spending => switch (x.cat!) {
          Cat.food => const Color(0xFF1F8A80),
          Cat.transport => const Color(0xFF4A90C2),
          Cat.eatingOut => AppColors.coral,
          Cat.smoking => const Color(0xFF8FA3AD),
          Cat.kids => const Color(0xFFF2A7C0),
          Cat.health => const Color(0xFF6CC5A8),
          Cat.home => const Color(0xFFC9A66B),
          Cat.clothes => const Color(0xFFD9688F),
          Cat.fun => const Color(0xFFFFC24D),
          Cat.subs => const Color(0xFF3F4E8C),
          Cat.other => const Color(0xFF9BB8BF),
          Cat.auto => const Color(0xFFCBD5D8),
        },
    };

/// Analizde kuruşsuz: göz tutarı bir bakışta alsın.
String _whole(Money m, int v) =>
    m.format((v + m.unit ~/ 2) ~/ m.unit * m.unit);

String flowName(AppLocalizations l, PlanData d, FlowItem x) =>
    switch (x.kind) {
      FlowKind.bills => l.yourBills,
      FlowKind.cards => l.flowCards,
      FlowKind.debts => l.debtsTitle,
      FlowKind.spending => () {
          final same = d.living.where((y) => y.cat == x.cat).toList();
          return same.length == 1
              ? livingName(l, same.single)
              : catLabel(l, x.cat!);
        }(),
    };

Look flowLook(FlowItem x) => switch (x.kind) {
      FlowKind.bills => Look.of(Icons.receipt_long_rounded, Look.violet),
      FlowKind.cards => Look.of(Icons.credit_card_rounded, Look.blue),
      FlowKind.debts => Look.of(Icons.account_balance_rounded, Look.pink),
      FlowKind.spending => catLook(x.cat!),
    };

/// Paran nereye gidiyor: gün, hafta, ay.
class FlowScreen extends StatefulWidget {
  const FlowScreen({super.key, this.unit = FlowUnit.week});
  final FlowUnit unit;

  @override
  State<FlowScreen> createState() => _FlowScreenState();
}

class _FlowScreenState extends State<FlowScreen> {
  late FlowUnit _unit = widget.unit;

  /// null: bu dönem (ay yeni başladıysa ilk tam ay).
  int? _shift;
  Object? _open;

  static const _ahead = {
    FlowUnit.day: 7,
    FlowUnit.week: 4,
    FlowUnit.month: 3,
  };

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final dates = context.dates;
    final store = AppScope.of(context).store;
    final data = store.data;
    if (data == null) return const SizedBox.shrink();
    final source = store.flowSource!;
    final today = store.today;
    final first = MaterialLocalizations.of(context).firstDayOfWeekIndex;
    (Day, Day) range(int shift) => flowRange(_unit, today, shift, first);

    final partial = _unit == FlowUnit.month &&
        source.start.addDays(-10) > range(0).$1;
    final shift = _shift ?? (partial ? 1 : 0);
    final (from, to) = range(shift);
    final flow = flowOf(source, from, to);
    final before = range(shift - 1);
    final canBack = before.$2 > source.start;
    final total = flow.total;
    final report =
        _unit == FlowUnit.month ? reportFor(source.facts) : null;

    final title = switch (_unit) {
      FlowUnit.day => dates.long(from),
      FlowUnit.week =>
        '${dates.short(from)} – ${dates.short(to.addDays(-1))}',
      FlowUnit.month => dates.fullMonth(from),
    };
    // Kıyas yalnızca iki dönem de baştan sona kayıtlıysa ve bittiyse anlamlı.
    String? compare;
    if (before.$1 >= source.start && from <= today) {
      final diff = flow.spending - flowOf(source, before.$1, before.$2).spending;
      if (diff.abs() >= m.unit) {
        compare = diff > 0
            ? l.flowMore(_whole(m, diff))
            : l.flowLess(_whole(m, -diff));
      }
    }
    void go(int to) => setState(() {
          _shift = to;
          _open = null;
        });

    return PageFrame(
      top: backIfPushed(context),
      gap: 16,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Heading(l.tabHistory, size: 29),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: _Segments(
                labels: [l.segDay, l.segWeek, l.segMonth],
                selected: _unit.index,
                onPick: (i) => setState(() {
                  _unit = FlowUnit.values[i];
                  _shift = null;
                  _open = null;
                }),
              ),
            ),
          ],
        ),
        Row(
          children: [
            IconButton(
              tooltip: l.earlier,
              onPressed: canBack ? () => go(shift - 1) : null,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Text(
                title,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              tooltip: l.later,
              onPressed:
                  shift < _ahead[_unit]! ? () => go(shift + 1) : null,
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        if (total == 0)
          Text(l.historyEmpty, style: _muted)
        else ...[
          Panel(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: 12,
                  children: [
                    Expanded(
                      child: MergeSemantics(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(l.flowOut, style: _muted),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(_whole(m, total), style: display(38)),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_unit == FlowUnit.month && flow.income > 0)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * .4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('${l.flowIn} ${_whole(m, flow.income)}',
                                textAlign: TextAlign.end, style: _muted),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '${flow.income < total ? l.shortRow : l.leftOver} '
                                '${_whole(m, (flow.income - total).abs())}',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: flow.income < total
                                      ? AppColors.warnText
                                      : AppColors.green,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              if (_unit == FlowUnit.month) ...[
                const SizedBox(height: 8),
                _Rising(flow: flow, today: today),
              ] else if (_unit == FlowUnit.week && flow.spending > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                  child: _Bars(flow, today),
                ),
              if (flow.guess > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
                  child: Text(
                    flow.sure == 0
                        ? l.flowGuessRow
                        : l.sureGuess(
                            _whole(m, flow.sure), _whole(m, flow.guess)),
                    style: _muted,
                  ),
                ),
            ],
          ),
          if (compare != null)
            Container(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: const LinearGradient(
                    colors: [Color(0xFFFF9C86), Color(0xFFFFC27A)]),
              ),
              child: Text(
                compare,
                style: const TextStyle(
                    fontSize: 16.5, height: 1.35, fontWeight: FontWeight.w700),
              ),
            ),
          Heading(l.historyTitle, size: 21),
          Panel(
            children: [
              for (final x in flow.items)
                _Row(
                  item: x,
                  name: flowName(l, data, x),
                  color: flowColor(x),
                  share: x.total / total,
                  most: x.total / flow.items.first.total,
                  open: _open == (x.cat ?? x.kind),
                  onTap: () => setState(() {
                    final key = x.cat ?? x.kind;
                    _open = _open == key ? null : key;
                  }),
                  onRemove: _remove,
                ),
            ],
          ),
          if (_unit == FlowUnit.month && flow.spending > 0)
            Panel(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 10,
                    children: [
                      Text(
                        l.flowDaily,
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w700),
                      ),
                      _Bars(flow, today),
                    ],
                  ),
                ),
              ],
            ),
          if (flow.guess > 0) Text(l.flowGuessHint, style: _muted),
          if (source.facts.living.any((x) => source.facts.onCard(x.pay)))
            Text(l.flowCardNote, style: _muted),
        ],
        // İlk öneri Bugün ekranında; kalanlar burada.
        if (tipsFor(source.facts).skip(1).toList() case final tips
            when tips.isNotEmpty) ...[
          Heading(l.ideasTitle, size: 21),
          for (final t in tips) TipCard(t),
        ],
        if (report != null)
          NoteCard(
            title: healthText(context, report).$1,
            body: healthText(context, report).$2,
            action: l.seeAnalysis,
            onAction: () => openAnalysis(context),
          ),
      ],
    );
  }

  Future<void> _remove(Spend s) async {
    final l = context.l10n;
    final store = AppScope.read(context).store;
    final before = store.data!;
    await store.removeSpend(s);
    if (!mounted) return;
    showNote(context, l.removedNote,
        action: l.undo, onAction: () => store.restore(before));
  }

  static const _muted =
      TextStyle(fontSize: 15, height: 1.45, color: AppColors.muted);
}

class _Segments extends StatelessWidget {
  const _Segments({
    required this.labels,
    required this.selected,
    required this.onPick,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: const Color(0xFFDBE7E8),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, label) in labels.indexed)
              Semantics(
                button: true,
                selected: i == selected,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onPick(i),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 40),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i == selected ? Colors.white : null,
                      borderRadius: BorderRadius.circular(21),
                      boxShadow: i == selected ? AppColors.lift : null,
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color:
                            i == selected ? AppColors.ink : AppColors.muted,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}

/// Ay boyunca biriken para: her kalem bir katman. Bugünden sonrası soluk.
class _Rising extends StatelessWidget {
  const _Rising({required this.flow, required this.today});
  final MoneyFlow flow;
  final Day today;

  @override
  Widget build(BuildContext context) {
    final m = context.planMoney;
    return ExcludeSemantics(
      child: SizedBox(
        height: 214,
        child: CustomPaint(
          painter: _RisingPaint(
            flow,
            flow.from.daysUntil(today),
            NumberFormat.compact(locale: context.lang),
            (v) => v ~/ m.unit,
            Directionality.of(context) == TextDirection.rtl,
            DefaultTextStyle.of(context).style.copyWith(
                fontSize: 13, height: 1, color: AppColors.muted),
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _RisingPaint extends CustomPainter {
  const _RisingPaint(
      this.flow, this.now, this.short, this.whole, this.rtl, this.style);
  final MoneyFlow flow;

  /// Bugün dönemin kaçıncı günü; dışındaysa eksi ya da büyük.
  final int now;
  final NumberFormat short;
  final int Function(int) whole;
  final bool rtl;
  final TextStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    final n = flow.from.daysUntil(flow.to);
    final w = size.width, h = size.height - 26;
    double x(int i) => (rtl ? n - 1 - i : i) * w / (n - 1);
    final all = flow.total;
    double y(num v) => h - v / (all * 1.06) * h;

    void text(String t, Offset at, {bool end = false, bool mid = false,
        bool bold = false}) {
      final p = TextPainter(
        text: TextSpan(
            text: t,
            style: bold
                ? style.copyWith(
                    fontWeight: FontWeight.w800, color: AppColors.ink)
                : style),
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      )..layout();
      final dx = mid
          ? (at.dx - p.width / 2).clamp(6.0, w - p.width - 6)
          : end
              ? at.dx - p.width
              : at.dx;
      p.paint(canvas, Offset(dx, at.dy));
    }

    // Yuvarlak iki ara çizgi.
    final units = max(1, whole(all));
    var gap = 1;
    while (gap * 4 <= units) {
      gap = '$gap'.startsWith('1')
          ? gap * 2
          : '$gap'.startsWith('2')
              ? gap ~/ 2 * 5
              : gap * 2;
    }
    final unit = all / units;

    void bands() {
      var base = List.filled(n, 0);
      for (final item in flow.items) {
        var sum = 0;
        final next = [
          for (var i = 0; i < n; i++) base[i] + (sum += item.byDay[i] ?? 0),
        ];
        final path = Path()..moveTo(x(0), y(next[0]));
        for (var i = 1; i < n; i++) {
          path.lineTo(x(i), y(next[i]));
        }
        for (var i = n - 1; i >= 0; i--) {
          path.lineTo(x(i), y(base[i]));
        }
        path.close();
        canvas.drawPath(path, Paint()..color = flowColor(item));
        canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2
              ..color = Colors.white);
        base = next;
      }
    }

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, w, h));
    bands();
    if (now >= 0 && now < n - 1) {
      final cut = x(now);
      canvas.drawRect(
        rtl ? Rect.fromLTRB(0, 0, cut, h) : Rect.fromLTRB(cut, 0, w, h),
        Paint()..color = const Color(0x9EFFFFFF),
      );
    }
    canvas.restore();
    final line = Paint()
      ..color = const Color(0x240D3640)
      ..strokeWidth = 1;
    for (var v = gap; v < units; v += gap) {
      final at = y(v * unit);
      canvas.drawLine(Offset(0, at), Offset(w, at), line);
      text(short.format(v), Offset(rtl ? w - 10 : 10, at - 16), end: rtl);
    }
    if (now >= 0 && now < n) {
      var sum = 0;
      for (final item in flow.items) {
        for (final e in item.byDay.entries) {
          if (e.key <= now) sum += e.value;
        }
      }
      final p = Offset(x(now).clamp(6.0, w - 6), y(sum));
      canvas.drawLine(
          p,
          Offset(p.dx, h),
          Paint()
            ..color = AppColors.ink
            ..strokeWidth = 2);
      canvas.drawCircle(p, 7.5, Paint()..color = AppColors.ink);
      canvas.drawCircle(p, 4.5, Paint()..color = Colors.white);
    }
    for (final i in {0, n ~/ 2, n - 1}) {
      if (i != now && (i - now).abs() < 3) continue;
      text('${i + 1}', Offset(x(i), h + 8), mid: true);
    }
    if (now >= 0 && now < n) {
      text('${now + 1}', Offset(x(now), h + 8), mid: true, bold: true);
    }
  }

  @override
  bool shouldRepaint(_RisingPaint o) => true;
}

class _Row extends StatelessWidget {
  const _Row({
    required this.item,
    required this.name,
    required this.color,
    required this.share,
    required this.most,
    required this.open,
    required this.onTap,
    required this.onRemove,
  });

  final FlowItem item;
  final String name;
  final Color color;
  final double share;
  final double most;
  final bool open;
  final VoidCallback onTap;
  final ValueChanged<Spend> onRemove;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final dates = context.dates;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: open,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 7,
                children: [
                  Row(
                    spacing: 10,
                    children: [
                      Tile(flowLook(item)),
                      Expanded(
                        child: Text(
                          name,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            _whole(m, item.total),
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            NumberFormat.percentPattern(context.lang)
                                .format(share),
                            style: const TextStyle(
                                fontSize: 13, color: AppColors.muted),
                          ),
                        ],
                      ),
                      Icon(
                        open
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 20,
                        color: AppColors.muted,
                      ),
                    ],
                  ),
                  ExcludeSemantics(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: Container(
                        height: 7,
                        color: AppColors.line,
                        alignment: AlignmentDirectional.centerStart,
                        child: FractionallySizedBox(
                          widthFactor: most.clamp(0.01, 1.0),
                          child: ColoredBox(
                            color: color,
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (open) ...[
          for (final x in item.lines.take(200))
            AmountRow(
              label: x.name == null
                  ? dates.short(x.day)
                  : context.pair(x.name!, dates.short(x.day)),
              amount: m.format(x.amount),
              actionIcon: Icons.delete_outline_rounded,
              onTap: x.spend == null ? null : () => onRemove(x.spend!),
            ),
          if (item.found >= m.unit)
            AmountRow(label: l.catAuto, amount: _whole(m, item.found)),
          for (final (x, amount) in item.plans)
            AmountRow(
              label: livingName(l, x),
              below: '${switch (x.every) {
                Every.day => l.repeatDaily,
                Every.week => l.repeatWeekly,
                Every.month => l.repeatMonthly,
              }} ${m.format(x.amount)} · ${l.flowGuessRow}',
              amount: _whole(m, amount),
            ),
          if (item.cat == Cat.auto || item.kind == FlowKind.cards)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
              child: Text(
                item.cat == Cat.auto ? l.autoHint : l.unknownCardBody,
                style: const TextStyle(
                    fontSize: 14, height: 1.4, color: AppColors.muted),
              ),
            ),
        ],
      ],
    );
  }
}

/// Gün gün harcama: koyu kesin, açık tahmini.
class _Bars extends StatelessWidget {
  const _Bars(this.flow, this.today);
  final MoneyFlow flow;
  final Day today;

  @override
  Widget build(BuildContext context) {
    final lang = context.lang;
    final days = flow.daily;
    final most = days.fold(1, (a, d) => max(a, d.$1 + d.$2));
    final week = days.length <= 7;
    const height = 96.0;
    return ExcludeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, d) in days.indexed)
            Expanded(
              child: Column(
                children: [
                  SizedBox(
                    height: height,
                    child: Padding(
                      padding:
                          EdgeInsets.symmetric(horizontal: week ? 6 : 1.2),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(week ? 7 : 3),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Container(
                                  height: height * d.$2 / most,
                                  color: const Color(0xFFBFDFE0),
                                ),
                                Container(
                                  height: height * d.$1 / most,
                                  color: const Color(0xFF2B8A92),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 18,
                    child: week || i % 7 == 0
                        ? OverflowBox(
                            maxWidth: 60,
                            child: Text(
                              week
                                  ? DateFormat.E(lang).format(
                                      flow.from.addDays(i).toLocal(12))
                                  : '${flow.from.addDays(i).day}',
                              maxLines: 1,
                              textScaler: TextScaler.noScaling,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: flow.from.addDays(i) == today
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                                color: AppColors.muted,
                              ),
                            ),
                          )
                        : null,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
