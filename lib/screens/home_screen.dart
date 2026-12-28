import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../app_scope.dart';
import '../engine/advisor.dart';
import '../engine/cards.dart';
import '../engine/day.dart';
import '../engine/planner.dart';
import '../engine/flow.dart';
import '../engine/ledger.dart';
import '../widgets/horizon.dart';
import '../widgets/income_sheet.dart';
import 'plan_screen.dart';
import '../theme.dart';
import '../widgets/card_forms.dart';
import '../widgets/common.dart';
import '../widgets/economist_card.dart';
import '../widgets/forms.dart';
import '../widgets/free_math.dart';
import '../widgets/labels.dart';
import '../widgets/tip_card.dart';
import 'buy_screen.dart';
import 'cards_screen.dart' show cardFaces;
import '../widgets/command_rows.dart' show addLiving;
import 'settings_screen.dart';

/// Açık olan dönemin kısa anlatımı ("Kira: 280 $ eksik, 1 Şubat").
String gapTitle(BuildContext context, Plan plan, Period p) {
  final l = context.l10n;
  final m = context.planMoney;
  final d = context.dates;
  final unpaid = p.unpaidBills;
  final amount = m.format(p.openGap);
  if (unpaid.length == 1) {
    return l.alertBill(
      unpaid.first.bill.name,
      amount,
      d.short(unpaid.first.date),
    );
  }
  return l.alertShort(amount, d.short(p.end));
}

/// Bugün: harcayabileceğin rakam, tek sıradaki adım ve rakamın hesabı.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final store = AppScope.of(context).store;
    final plan = store.plan!;
    final facts = store.facts!;
    final m = context.planMoney;
    final dates = context.dates;
    final now = plan.current;
    final short = now.openGap > 0;
    final left = todayLeft(plan, facts.spends);
    final some = plan.safeToSpend >= m.unit;
    final tip = tipsFor(facts).where((t) => t.kind != TipKind.habit).firstOrNull;
    // Acil bir şey yoksa yoldaki ilk iş: güvenlik payını başlatmak.
    final cushion = pathFor(facts).firstWhere((s) => s.kind == StepKind.cushion);
    final start = !cushion.done &&
        cushion.suggest > 0 &&
        !facts.goals.any((g) => g.isCushion && g.perPay > 0);
    // Kartla ödenen günlük giderler hangi gün çıkıyor?
    final onCard = store.data!.living.any((x) => facts.onCard(x.pay));
    final cardDay = !onCard
        ? null
        : plan.periods
            .expand((p) => p.bills)
            .where((b) =>
                CreditCard.isCardBill(b.bill) && b.date >= plan.today)
            .map((b) => b.date)
            .fold<Day?>(null, (a, b) => a == null || b < a ? b : a);
    final ahead = store.billsAhead;
    void push(Widget s) =>
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => s));

    final big = short
        ? m.format((now.openGap + m.unit - 1) ~/ m.unit * m.unit)
        : m.formatFloor(left);
    final String? note = short
        ? gapTitle(context, plan, now)
        : !some
            ? l.nothingSafe
            : left < m.unit && plan.daysLeft > 1
                ? l.fromTomorrow(
                    m.formatFloor(plan.safeToSpend ~/ (plan.daysLeft - 1)))
                : null;

    // Faturalar ve kart ödemeleri tek sırada.
    final keys = {for (final b in ahead) b.key};
    final next = [
      ...ahead,
      for (final b in plan.upcomingBills)
        if (!keys.contains(b.key)) b,
    ]..sort((a, b) => a.date.compareTo(b.date));

    final step = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Heading(l.nextStep, size: 21),
        if (tip != null)
          TipCard(tip)
        else if (store.data!.living.isEmpty &&
            store.data!.bills.isEmpty &&
            store.data!.cards.isEmpty)
          // Gider yokken "yolundasın" demek yanıltır.
          NoteCard(
            title: l.addCost,
            body: l.livingHint,
            action: l.addCost,
            onAction: () => addLiving(context),
          )
        else if (start)
          NoteCard(
            title: l.stepCushion,
            body: l.stepCushionBody,
            action: l.startSaving(m.format(cushion.suggest)),
            onAction: () => addToCushion(context, perPay: cushion.suggest),
          )
        else
          NoteCard(title: l.allGoodTitle, body: l.allGoodBody),
      ],
    );

    final below = <Widget>[
      // Limit eksiye düştüyse bankadaki rakam sorulur.
      for (final c in store.data!.cards)
        if ((store.leftOn(c) ?? 0) < 0)
          NoteCard(
            warn: true,
            title: l.limitOff(c.name),
            body: l.limitOffBody,
            action: l.limitFix,
            onAction: () => fixLimit(context, c),
          ),
      if (tip != null && tip.warns) step,
      if (store.economistOn != false) const EconomistCard(),
      Panel(
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _Fact(
                    label: l.inAccount,
                    value: m.format(plan.inAccount),
                    onTap: () => checkBalance(context),
                  ),
                ),
                const VerticalDivider(width: 1, color: AppColors.line),
                Expanded(
                  child: _Fact(
                    label: l.daysToPay(plan.daysLeft),
                    value: m.formatFloor(plan.safeToSpend),
                    color: AppColors.green,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      const _Spent(),
      if (next.isNotEmpty) _Next(next),
      const _Costs(),
      if (tip == null || !tip.warns) step,
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            for (final (icon, tone, label, go) in [
              (Icons.shopping_bag_rounded, Look.pink, l.canIBuy,
                  () => push(const BuyScreen())),
              (Icons.sync_rounded, Look.green, l.checkBalance,
                  () => checkBalance(context)),
              (Icons.payments_rounded, Look.yellow, l.tabPlan,
                  () => push(const PlanScreen())),
            ])
              Expanded(child: _Quick(Look.of(icon, tone), label, go)),
          ],
        ),
      ),
      if (store.data!.cards.isNotEmpty) const _Cards(),
      const _LastWeek(),
      _Fold(
        title: l.howWorked,
        open: false,
        children: [            Panel(
              children: [
                AmountRow(
                  first: true,
                  label: l.inAccount,
                  amount: m.format(plan.inAccount),
                  onTap: () => checkBalance(context),
                ),
                for (final b in plan.upcomingBills)
                  AmountRow(
                    label: context.pair(
                      b.bill.name,
                      dates.near(b.date, plan.today),
                    ),
                    amount: m.formatMinus(b.bill.amount),
                    actionIcon: Icons.check_rounded,
                    onTap: () => payBill(context, b),
                  ),
                if (now.essentials > plan.livingSoFar)
                  AmountRow(
                    label: l.essentialsRow,
                    amount: m.formatMinus(now.essentials - plan.livingSoFar),
                  ),
                if (plan.input.reserved > 0)
                  AmountRow(
                    label: l.reservedRow,
                    amount: m.formatMinus(plan.input.reserved),
                  ),
                for (final x in now.extras)
                  AmountRow(
                    label: context.pair(
                      x.bill.name,
                      dates.near(x.date, plan.today),
                    ),
                    amount: m.formatPlus(x.bill.amount),
                    actionIcon: Icons.check_rounded,
                    onTap: () => receiveIncome(context, x),
                  ),
                if (!short && now.left > now.free)
                  AmountRow(
                    label: l.laterRow,
                    amount: m.formatMinus(now.left - now.free),
                  ),
                if (now.held > 0)
                  AmountRow(label: l.heldRow, amount: m.formatMinus(now.held)),
                AmountRow(
                  total: true,
                  label: short ? l.shortRow : l.safeRow,
                  amount: short
                      ? m.formatMinus(now.openGap)
                      : m.format(plan.safeToSpend),
                  amountColor: short ? AppColors.warnText : AppColors.green,
                ),
              ],
            ),
            if (cardDay != null)
              Text(
                l.cardNote(dates.short(cardDay)),
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.4,
                  color: AppColors.muted,
                ),
              ),
          ],
        ),
      if (store.remindersOn == null) const _RemindersCard(),
    ];

    final inset = MediaQuery.paddingOf(context).top;
    final height = inset + 452.0;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.ground,
        body: _StatusShade(child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: Stack(
            children: [
              Horizon(
                plan: plan,
                height: height,
                inset: inset,
                label: short ? l.shortRow : l.todayLabel,
                number: big,
                note: note?.tidy,
                onNumber: short ? null : () => showFreeMath(context),
                top: Row(
                  children: [
                    Expanded(
                      child: Text(
                        dates.long(plan.today),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: AppColors.gold,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.ink,
                          minimumSize: const Size(48, 44),
                          padding: const EdgeInsets.fromLTRB(12, 0, 16, 0),
                        ),
                        onPressed: () => showFormSheet<void>(
                            context, IncomeSheet(host: context)),
                        icon: const Icon(Icons.add_rounded, size: 22),
                        label: Text(l.incomeRow),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: l.settingsTitle,
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0x29FFFFFF),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => push(const SettingsScreen()),
                      icon: const Icon(Icons.tune_rounded),
                    ),
                  ],
                ),
              ),
              Container(
                margin: EdgeInsets.only(top: height - 22),
                decoration: const BoxDecoration(
                  color: AppColors.ground,
                  borderRadius:
                      BorderRadius.vertical(top: Radius.circular(28)),
                ),
                padding: EdgeInsets.fromLTRB(
                    16, 18, 16, 24 + MediaQuery.paddingOf(context).bottom),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 24,
                  children: below,
                ),
              ),
            ],
          ),
        )),
      ),
    );
  }
}

/// Sayfa kayınca saatin arkası koyulaşır; yazılar üst üste binmez.
class _StatusShade extends StatefulWidget {
  const _StatusShade({required this.child});
  final Widget child;

  @override
  State<_StatusShade> createState() => _StatusShadeState();
}

class _StatusShadeState extends State<_StatusShade> {
  bool _on = false;

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.axis == Axis.vertical && n.depth == 0) {
            final on = n.metrics.pixels > 8;
            if (on != _on) setState(() => _on = on);
          }
          return false;
        },
        child: Stack(
          children: [
            widget.child,
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: MediaQuery.paddingOf(context).top,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: _on ? 1 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: const ColoredBox(color: AppColors.deep),
                ),
              ),
            ),
          ],
        ),
      );
}

/// Küçük başlık, büyük rakam.
class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value, this.color, this.onTap});
  final String label;
  final String value;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(label,
                    style: const TextStyle(
                        fontSize: 14.5, height: 1.3, color: AppColors.muted)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(value, style: display(24, color: color)),
                ),
              ],
            ),
          ),
        ),
      );
}

class _Quick extends StatelessWidget {
  const _Quick(this.look, this.label, this.onTap);
  final Look look;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            boxShadow: AppColors.lift,
          ),
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 14, 8, 12),
                child: Column(
                  spacing: 8,
                  children: [
                    Tile(look, size: 40),
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 14.5,
                          height: 1.25,
                          fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

/// Sıradaki ödemeler: ilk üçü, istenirse hepsi.
class _Next extends StatefulWidget {
  const _Next(this.bills);
  final List<DueBill> bills;

  @override
  State<_Next> createState() => _NextState();
}

class _NextState extends State<_Next> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final store = AppScope.of(context).store;
    final facts = store.facts!;
    final list = _all ? widget.bills : widget.bills.take(3).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Row(
          children: [
            Expanded(child: Heading(l.yourBills, size: 21)),
            if (!_all && widget.bills.length > 3)
              TextButton(
                onPressed: () => setState(() => _all = true),
                child: Text(l.seeAll),
              ),
          ],
        ),
        Panel(
          children: [
            for (final (i, b) in list.indexed)
              LookRow(
                first: i == 0,
                look: billLook(l, b.bill),
                title: b.bill.name,
                below: '${context.dates.near(b.date, store.today)}'
                    '${facts.cardPaid(b.bill) ? ' · ${l.viaCard}' : ''}',
                amount: m.format(b.bill.amount),
                onTap: () => payBill(context, b),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            l.tapWhenPaid,
            style: const TextStyle(
                fontSize: 14.5, height: 1.4, color: AppColors.muted),
          ),
        ),
      ],
    );
  }
}

/// Başlık, dokununca açılan satırlar ve ne yapılacağı; ilk üçü görünür.
class _Tappable extends StatefulWidget {
  const _Tappable(this.title, this.rows, {this.action});
  final String title;
  final List<Widget Function(bool first)> rows;
  final Widget? action;

  @override
  State<_Tappable> createState() => _TappableState();
}

class _TappableState extends State<_Tappable> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final rows = _all ? widget.rows : widget.rows.take(3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Row(
          children: [
            Expanded(child: Heading(widget.title, size: 21)),
            ?widget.action,
          ],
        ),
        Panel(
          children: [
            for (final (i, row) in rows.indexed) row(i == 0),
            if (!_all && widget.rows.length > 3)
              TextButton(
                onPressed: () => setState(() => _all = true),
                child: Text(l.seeAll),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            l.tapToEdit,
            style: const TextStyle(
                fontSize: 14.5, height: 1.4, color: AppColors.muted),
          ),
        ),
      ],
    );
  }
}

/// Son yedi günde yazılan harcamalar, en yenisi üstte.
class _Spent extends StatelessWidget {
  const _Spent();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final store = AppScope.of(context).store;
    final today = store.today;
    final cards = store.data!.cards;
    final list = store.data!.spends.reversed
        .where((s) =>
            !s.auto &&
            s.bill == null &&
            s.day <= today &&
            s.day > today.addDays(-7))
        .toList();
    if (list.isEmpty) return const SizedBox.shrink();
    return _Tappable(l.recentSpends, [
      for (final s in list)
        (first) => LookRow(
              first: first,
              look: catLook(s.cat),
              title: s.note ?? catLabel(l, s.cat),
              below: '${context.dates.near(s.day, today)} · '
                  '${payLabel(l, cards, s.card ?? Living.cash)}',
              amount: m.format(s.amount),
              onTap: () => editSpend(context, s),
            ),
    ]);
  }
}

/// Her gün, hafta ya da ay tekrarlanan giderler.
class _Costs extends StatelessWidget {
  const _Costs();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final data = AppScope.of(context).store.data!;
    if (data.living.isEmpty) return const SizedBox.shrink();
    return _Tappable(
      l.regularCosts,
      action: TextButton(
        onPressed: () => addLiving(context),
        child: Text(l.addCost),
      ),
      [
        for (final x in data.living)
          (first) => LookRow(
                first: first,
                look: catLook(x.cat),
                title: livingName(l, x),
                // Neyle ödendiği henüz sorulmadıysa tahmin yazılmaz.
                below: [
                  everyLabel(l, x.every),
                  if (x.pay case final String p)
                    payLabel(l, data.cards, data.onCard(p) ? p : Living.cash),
                ].join(' · '),
                amount: m.format(x.amount),
                onTap: () => editLiving(context, x),
              ),
      ],
    );
  }
}

/// Kartlar, gerçek kart gibi.
class _Cards extends StatelessWidget {
  const _Cards();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final store = AppScope.of(context).store;
    final cards = store.data!.cards;
    final left = store.cardsLeft;
    final dues = store.plan!.periods.expand((p) => p.bills).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Row(
          children: [
            Expanded(child: Heading(l.cardsTitle, size: 21)),
            TextButton(
              onPressed: () => editCard(context),
              child: Text(l.addCard),
            ),
          ],
        ),
        MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.15,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              spacing: 12,
              children: [
                for (final (i, c) in cards.indexed)
                  _face(
                    context,
                    c,
                    cardFaces[i % cardFaces.length],
                    used: left[c.id] == null ? null : c.limit - left[c.id]!,
                    due: dues.where((b) => b.bill.id == c.billId).firstOrNull,
                    money: m.format,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _face(BuildContext context, CreditCard c, List<Color> colors,
      {required int? used, required DueBill? due,
      required String Function(int) money}) {
    final l = context.l10n;
    final next = due == null
        ? null
        : '${context.dates.short(due.date)} · ${money(due.bill.amount)}';
    return Semantics(
      button: true,
      child: Material(
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        elevation: 8,
        shadowColor: const Color(0x800D3640),
        child: Ink(
          width: 256,
          height: 160,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors,
            ),
          ),
          child: InkWell(
            onTap: () => editCard(context, card: c),
            child: CustomPaint(
              painter: const _CardArt(),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 15, 18, 15),
                child: DefaultTextStyle.merge(
                  style: const TextStyle(
                      fontSize: 14, height: 1.3, color: Colors.white),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(c.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w700)),
                          ),
                          const Icon(Icons.contactless_rounded,
                              size: 22, color: Colors.white),
                        ],
                      ),
                      const Spacer(),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                            money(used ?? due?.bill.amount ?? c.statement),
                            style: display(28, color: Colors.white)),
                      ),
                      if (used == null)
                        Text(due == null
                            ? l.cardStatement
                            : context.dates.long(due.date),
                            maxLines: 1, overflow: TextOverflow.ellipsis)
                      else ...[
                        Text(l.limitLeft(money(c.limit - used)),
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 7),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: (used / c.limit).clamp(0.0, 1.0),
                            minHeight: 6,
                            backgroundColor: const Color(0x47FFFFFF),
                            color: AppColors.sun,
                          ),
                        ),
                        if (next != null) ...[
                          const SizedBox(height: 5),
                          Text(next,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CardArt extends CustomPainter {
  const _CardArt();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawPath(
      Path()
        ..moveTo(w * .43, h)
        ..cubicTo(w * .6, h * .6, w * .76, h * .46, w, h * .4)
        ..lineTo(w, h)
        ..close(),
      Paint()..color = const Color(0x17FFFFFF),
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * .67, h)
        ..cubicTo(w * .76, h * .74, w * .86, h * .63, w, h * .6)
        ..lineTo(w, h)
        ..close(),
      Paint()..color = const Color(0x1AFFFFFF),
    );
  }

  @override
  bool shouldRepaint(_CardArt oldDelegate) => false;
}

/// Son yedi günün harcaması; en yüksek gün mercan rengi.
class _LastWeek extends StatelessWidget {
  const _LastWeek();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final store = AppScope.of(context).store;
    final from = store.today.addDays(-6);
    final days = flowOf(store.flowSource!, from, store.today.addDays(1))
        .daily
        .map((d) => d.$1 + d.$2)
        .toList();
    final most = days.fold(0, (a, b) => a > b ? a : b);
    // İki günden az kayıtla grafik bir şey anlatmaz.
    if (days.where((d) => d > 0).length < 2) return const SizedBox.shrink();
    final sum = days.fold(0, (a, b) => a + b) ~/ m.unit * m.unit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Row(
          spacing: 10,
          children: [
            Expanded(child: Heading(l.last7, size: 21)),
            Text(m.format(sum),
                style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.green)),
          ],
        ),
        Panel(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final (i, v) in days.indexed)
                    Expanded(
                      child: Semantics(
                        label: context.dates.long(from.addDays(i)),
                        value: m.format(v),
                        child: ExcludeSemantics(
                          child: Column(
                            spacing: 6,
                            children: [
                              Container(
                                width: 24,
                                height: 5 + 65.0 * v / most,
                                decoration: BoxDecoration(
                                  color: v == most
                                      ? AppColors.coral
                                      : const Color(0xFF2B8A92),
                                  borderRadius: BorderRadius.circular(7),
                                ),
                              ),
                              Text(
                                DateFormat.E(context.lang)
                                    .format(from.addDays(i).toLocal(12)),
                                maxLines: 1,
                                textScaler: TextScaler.noScaling,
                                style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Dokununca açılan bölüm.
class _Fold extends StatefulWidget {
  const _Fold({
    required this.title,
    required this.open,
    required this.children,
  });

  final String title;
  final bool open;
  final List<Widget> children;

  @override
  State<_Fold> createState() => _FoldState();
}

class _FoldState extends State<_Fold> {
  bool? _picked;

  @override
  Widget build(BuildContext context) {
    final open = _picked ?? widget.open;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Semantics(
          button: true,
          expanded: open,
          child: InkWell(
            onTap: () => setState(() => _picked = !open),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                children: [
                  Expanded(child: Heading(widget.title, size: 19)),
                  Icon(
                    open
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: AppColors.muted,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (open) ...widget.children,
      ],
    );
  }
}

class _RemindersCard extends StatelessWidget {
  const _RemindersCard();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scope = AppScope.read(context);
    return Panel(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 2),
          child: Text(
            l.remindersTitle,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Wrap(
            children: [
              TextButton(
                onPressed: () async {
                  final ok = await scope.reminders.askPermission();
                  await scope.store.setReminders(ok);
                },
                child: Text(l.remindersTurnOn),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: AppColors.muted),
                onPressed: () => scope.store.setReminders(false),
                child: Text(l.notNow),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
