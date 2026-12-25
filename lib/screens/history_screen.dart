import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/day.dart';
import '../engine/ledger.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/labels.dart';

/// Para nereye gitti? Maaş dönemi maaş dönemi; geçmiş hiç kilitlenmez.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  /// 0: bu dönem, 1: bir önceki…
  int _back = 0;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final dates = context.dates;
    final store = AppScope.of(context).store;
    final data = store.data;
    if (data == null) return const SizedBox.shrink();
    final cycles = data.cycles;
    if (_back > cycles.length) _back = cycles.length;

    final Day start;
    final Day end;
    final int bills;
    final int saved;
    if (_back == 0) {
      start = data.cycleStart ?? data.asOf;
      end = store.today.addDays(1);
      bills = store.billsSoFar;
      saved = 0;
    } else {
      final c = cycles[cycles.length - _back];
      start = c.start;
      end = c.end;
      bills = c.bills;
      saved = c.saved;
    }
    bool within(Spend s) => s.day >= start && s.day < end;
    final spends = data.spends.where(within).toList();
    final byCat = <(Cat, bool), int>{};
    for (final s in spends) {
      final key = (s.cat, s.auto && s.living);
      byCat[key] = (byCat[key] ?? 0) + s.amount;
    }
    final rows = byCat.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    int sum(bool card) => spends
        .where((s) => (s.card != null) == card)
        .fold(0, (sum, s) => sum + s.amount);
    final onCard = sum(true);
    final most = rows.isEmpty ? 1 : rows.first.value;
    final typed = spends.where((s) => !s.auto).toList().reversed.toList();
    String name((Cat, bool) k) => k.$2 ? l.essentialsRow : catLabel(l, k.$1);

    return PageFrame(
      children: [
        const SizedBox(height: 4),
        Heading(l.historyTitle),
        Row(
          children: [
            IconButton(
              tooltip: l.earlier,
              onPressed: _back < cycles.length
                  ? () => setState(() => _back++)
                  : null,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Text(
                '${dates.short(start)} – '
                '${dates.short(_back == 0 ? store.today : end.addDays(-1))}',
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              tooltip: l.later,
              onPressed: _back > 0 ? () => setState(() => _back--) : null,
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        Panel(
          children: [
            AmountRow(first: true, label: l.yourBills, amount: m.format(bills)),
            AmountRow(label: l.spentRow, amount: m.format(sum(false))),
            if (onCard > 0)
              AmountRow(label: l.cardSpentRow, amount: m.format(onCard)),
            if (saved > 0) AmountRow(label: l.savedRow, amount: m.format(saved)),
          ],
        ),
        if (onCard > 0)
          Text(
            l.cardSpentHint,
            style: const TextStyle(
              fontSize: 15,
              height: 1.45,
              color: AppColors.muted,
            ),
          ),
        if (rows.isEmpty)
          Text(
            l.historyEmpty,
            style: const TextStyle(
              fontSize: 17,
              height: 1.45,
              color: AppColors.muted,
            ),
          )
        else
          Panel(
            children: [
              for (final e in rows)
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                  child: MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 6,
                      children: [
                        Row(
                          spacing: 10,
                          children: [
                            Icon(
                              e.key.$2
                                  ? Icons.today_outlined
                                  : catIcon(e.key.$1),
                              size: 20,
                              color: AppColors.muted,
                            ),
                            Expanded(
                              child: Text(
                                name(e.key),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              m.format(e.value),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        Meter(e.value / most),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        if (byCat.keys.any((k) => k.$1 == Cat.auto))
          Text(
            l.autoHint,
            style: const TextStyle(
              fontSize: 15,
              height: 1.45,
              color: AppColors.muted,
            ),
          ),
        if (typed.isNotEmpty)
          Panel(
            children: [
              for (final (i, s) in typed.take(200).indexed)
                AmountRow(
                  first: i == 0,
                  label: context.pair(catLabel(l, s.cat), dates.short(s.day)),
                  amount: m.format(s.amount),
                  actionIcon: Icons.delete_outline_rounded,
                  onTap: () => _remove(s),
                ),
            ],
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
    showNote(
      context,
      l.removedNote,
      action: l.undo,
      onAction: () => store.restore(before),
    );
  }
}
