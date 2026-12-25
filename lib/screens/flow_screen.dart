import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_scope.dart';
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
      FlowKind.bills => AppColors.green,
      FlowKind.cards => const Color(0xFF7A58A8),
      FlowKind.debts => const Color(0xFF8C2F39),
      FlowKind.spending => switch (x.cat!) {
          Cat.food => const Color(0xFFD98A1F),
          Cat.transport => const Color(0xFF2F6DB5),
          Cat.eatingOut => const Color(0xFFB4472A),
          Cat.smoking => const Color(0xFF5B6770),
          Cat.kids => const Color(0xFFD0608A),
          Cat.health => const Color(0xFF2A9D8F),
          Cat.home => const Color(0xFF8A6B3D),
          Cat.clothes => const Color(0xFFA33B8F),
          Cat.fun => const Color(0xFF5E9732),
          Cat.subs => const Color(0xFF4B4E9E),
          Cat.other => const Color(0xFF4F8296),
          Cat.auto => const Color(0xFF8FA99B),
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

IconData flowIcon(FlowItem x) => switch (x.kind) {
      FlowKind.bills => Icons.receipt_long_outlined,
      FlowKind.cards => Icons.credit_card_rounded,
      FlowKind.debts => Icons.account_balance_outlined,
      FlowKind.spending => catIcon(x.cat!),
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
      children: [
        const SizedBox(height: 4),
        Heading(l.historyTitle),
        _Segments(
          labels: [l.segDay, l.segWeek, l.segMonth],
          selected: _unit.index,
          onPick: (i) => setState(() {
            _unit = FlowUnit.values[i];
            _shift = null;
            _open = null;
          }),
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
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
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
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [
                    MergeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l.flowOut, style: _muted),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _whole(m, total),
                              style: const TextStyle(
                                fontSize: 40,
                                height: 1.15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    _Strip(flow.items),
                    if (flow.guess > 0)
                      Text(
                        flow.sure == 0
                            ? l.flowGuessRow
                            : l.sureGuess(_whole(m, flow.sure),
                                _whole(m, flow.guess)),
                        style: _muted,
                      ),
                    if (compare != null)
                      Text(
                        compare,
                        style: const TextStyle(
                          fontSize: 16,
                          height: 1.4,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ),
              if (_unit == FlowUnit.month && flow.income > 0) ...[
                AmountRow(
                  label: l.flowIn,
                  amount: m.formatPlus(flow.income),
                  amountColor: AppColors.green,
                ),
                AmountRow(
                  label: flow.income < total ? l.shortRow : l.leftOver,
                  amount: flow.income < total
                      ? m.formatMinus((total - flow.income) ~/ m.unit * m.unit)
                      : _whole(m, flow.income - total),
                  amountColor: flow.income < total
                      ? AppColors.warnText
                      : AppColors.green,
                ),
              ],
            ],
          ),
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
          if (_unit != FlowUnit.day && flow.spending > 0)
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
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Row(
            children: [
              for (final (i, label) in labels.indexed)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == selected,
                    child: Material(
                      color: i == selected ? AppColors.green : Colors.white,
                      borderRadius: BorderRadius.circular(11),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => onPick(i),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 46),
                          child: Center(
                            child: Text(
                              label,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: i == selected
                                    ? Colors.white
                                    : AppColors.green,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
}

/// Toplamın dilimleri.
class _Strip extends StatelessWidget {
  const _Strip(this.items);
  final List<FlowItem> items;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: 18,
            child: Row(
              spacing: 2,
              children: [
                for (final x in items)
                  Expanded(
                    flex: max(
                        1, x.total * 1000 ~/ items.fold(1, (a, y) => a + y.total)),
                    child: ColoredBox(
                      color: flowColor(x),
                      child: const SizedBox.expand(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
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
    final typed = item.lines.fold(0, (a, x) => a + (x.sure ? 0 : x.amount));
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
                      Icon(flowIcon(item), size: 22, color: color),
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
          if (item.guess - typed >= m.unit)
            AmountRow(
              label: l.flowGuessRow,
              amount: _whole(m, item.guess - typed),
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
                          Container(
                            height: height * d.$2 / most,
                            color: AppColors.green.withValues(alpha: .28),
                          ),
                          Container(
                            height: height * d.$1 / most,
                            color: AppColors.green,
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

/// Bugün ekranında: bu haftanın en büyük üç kalemi.
class WeekGlance extends StatelessWidget {
  const WeekGlance({super.key, required this.onOpen});
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final store = AppScope.of(context).store;
    final first = MaterialLocalizations.of(context).firstDayOfWeekIndex;
    final (from, to) = flowRange(FlowUnit.week, store.today, 0, first);
    final flow = flowOf(store.flowSource!, from, to);
    if (flow.total == 0) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Row(
          children: [
            Expanded(child: Heading(l.flowThisWeek, size: 19)),
            TextButton(onPressed: onOpen, child: Text(l.seeAll)),
          ],
        ),
        Panel(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
              child: _Strip(flow.items),
            ),
            for (final x in flow.items.take(3))
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                child: Row(
                  spacing: 10,
                  children: [
                    Icon(flowIcon(x), size: 20, color: flowColor(x)),
                    Expanded(
                      child: Text(
                        flowName(l, store.data!, x),
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w500),
                      ),
                    ),
                    Text(
                      _whole(m, x.total),
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            AmountRow(
              total: true,
              label: l.flowOut,
              amount: _whole(m, flow.total),
            ),
          ],
        ),
      ],
    );
  }
}
