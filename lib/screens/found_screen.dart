import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/planner.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'settings_screen.dart';
import 'setup_screen.dart';
import 'subscribe_screen.dart';

/// Kurulumdan hemen sonra: ilk açık ya da "hepsi karşılanıyor".
class FoundScreen extends StatelessWidget {
  const FoundScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final plan = AppScope.of(context).store.plan!;
    final gaps = plan.openGaps;
    void push(Widget screen) => Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => screen));

    final l = context.l10n;
    // Abone olmayan da verisini silebilmeli, aboneliğini yönetebilmeli.
    final settings = Align(
      alignment: AlignmentDirectional.centerEnd,
      child: IconButton(
        tooltip: l.settingsTitle,
        iconSize: 26,
        onPressed: () => push(const SettingsScreen()),
        icon: const Icon(Icons.settings_outlined),
      ),
    );
    final change = TextButton(
      onPressed: () => push(const SetupScreen(editing: true)),
      child: Text(l.changeNumbers),
    );
    if (gaps.isEmpty) {
      return PageFrame(
        top: settings,
        gap: 24,
        bottom: [
          FilledButton(
            onPressed: () => push(const SubscribeScreen()),
            child: Text(l.seePlan, textAlign: TextAlign.center),
          ),
          change,
        ],
        children: [
          const SizedBox(height: 24),
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: Icon(
              Icons.check_circle_rounded,
              size: 56,
              color: AppColors.green,
            ),
          ),
          Heading(
            l
                .foundOkTitle(
                  context.dates.short(plan.periods.last.end.addDays(-1)),
                )
                .tidy,
            size: 40,
          ),
          Text(
            l.foundOkBody,
            style: const TextStyle(fontSize: 19, height: 1.45),
          ),
        ],
      );
    }
    return PageFrame(
      top: settings,
      background: AppColors.warnGround,
      gap: 26,
      bottom: [
        FilledButton(
          onPressed: () => push(const SubscribeScreen()),
          child: Text(l.seeFix, textAlign: TextAlign.center),
        ),
        change,
      ],
      children: _gap(context, plan, gaps.first),
    );
  }

  List<Widget> _gap(BuildContext context, Plan plan, Period p) {
    final l = context.l10n;
    final m = context.planMoney;
    final dates = context.dates;
    final unpaid = p.unpaidBills;
    final due = unpaid.isEmpty ? p.start : unpaid.first.date;
    final need = p.billsTotal + p.essentials;
    final have = p.extras.isEmpty
        ? p.income + p.covered
        : need - p.openGap;
    final ratio = need <= 0 ? 0.0 : (have / need).clamp(0.0, 1.0);
    final days = plan.today.daysUntil(due);
    return [
      const SizedBox(height: 8),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text(
            l.foundOn(dates.short(due)),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Color(0xFF7A3410),
            ),
          ),
          Heading(
            unpaid.length == 1
                ? l.foundBillShort(unpaid.first.bill.name, m.format(p.openGap))
                : l.foundShort(m.format(p.openGap)),
            size: 40,
          ),
        ],
      ),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 22,
          children: [
            _Bar(
              label: p.index == 0
                  ? l.inAccount
                  : l.paycheckOn(dates.short(p.start)),
              amount: m.format(have),
              ratio: ratio,
              filled: AppColors.green,
            ),
            _Bar(
              label: p.essentials > 0 ? l.needLabel : l.yourBills,
              amount: m.format(need),
              ratio: ratio,
              filled: AppColors.barMuted,
              rest: AppColors.warnBar,
            ),
            Text(
              l.missing(m.format(p.openGap)),
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.warnText,
              ),
            ),
          ],
        ),
      ),
      Text(
        '${l.daysToFix(days < 0 ? 0 : days)} '
        '${p.index == 0 ? l.foundExplainNow : l.foundExplain}',
        style: const TextStyle(fontSize: 19, height: 1.45),
      ),
    ];
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.label,
    required this.amount,
    required this.ratio,
    required this.filled,
    this.rest,
  });

  final String label;
  final String amount;
  final double ratio;
  final Color filled;
  final Color? rest;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                amount,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: SizedBox(
              height: 18,
              child: ColoredBox(
                color: rest ?? Colors.transparent,
                child: FractionallySizedBox(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: ratio,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: filled,
                      borderRadius:
                          rest == null ? BorderRadius.circular(9) : null,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
}
