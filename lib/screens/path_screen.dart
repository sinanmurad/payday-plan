import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_scope.dart';
import '../engine/advisor.dart';
import '../engine/ledger.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/forms.dart';
import '../widgets/labels.dart';
import '../widgets/tip_card.dart';
import 'analysis_screen.dart';
import 'fix_screen.dart';

/// Yol: şimdi neredesin, sıradaki adım ne, ne zaman biter.
class PathScreen extends StatelessWidget {
  const PathScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final store = AppScope.of(context).store;
    final data = store.data;
    if (data == null) return const SizedBox.shrink();
    final facts = store.facts!;
    final steps = pathFor(facts);
    final now = steps.indexWhere((s) => !s.done);
    // İlk öneri zaten Bugün ekranında; açık ise ilk adımın düğmesi gösterir.
    final tips = tipsFor(facts)
        .where((t) => !const {
              TipKind.gap, TipKind.stale, TipKind.deficit, //
            }.contains(t.kind))
        .toList();
    const gap8 = 8.0;

    final inset = MediaQuery.paddingOf(context).top;
    final back = backIfPushed(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.ground,
        body: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Trail(steps: steps, now: now, inset: inset, back: back),
              Transform.translate(
                offset: const Offset(0, -26),
                child: Container(
                  decoration: const BoxDecoration(
                    color: AppColors.ground,
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(28)),
                  ),
                  padding: EdgeInsets.fromLTRB(
                      16, 20, 16, MediaQuery.paddingOf(context).bottom),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 26,
                    children: [
                      if (now >= 0) _Current(steps[now]),
        if (tips.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap8,
            children: [
              Heading(l.ideasTitle, size: 20),
              for (final t in tips) TipCard(t),
            ],
          ),
        const CardList(),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap8,
          children: [
            _SectionHead(
              title: l.debtsTitle,
              add: l.addDebt,
              onAdd: () => editDebt(context),
            ),
            if (facts.debts.isEmpty)
              Text(l.debtsEmpty, style: _muted)
            else
              Panel(
                children: [
                  for (final (i, d) in facts.debts.indexed)
                    AmountRow(
                      first: i == 0,
                      label: _debtLabel(context, d),
                      amount: m.format(d.owed),
                      onTap: () => editDebt(context, debt: d),
                    ),
                ],
              ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap8,
          children: [
            _SectionHead(
              title: l.goalsTitle,
              add: l.addGoal,
              onAdd: () => editGoal(context),
            ),
            if (data.goals.isEmpty)
              Text(l.goalsEmpty, style: _muted)
            else
              Panel(
                children: [
                  for (final g in data.goals) _GoalRow(g),
                ],
              ),
          ],
        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static const _muted =
      TextStyle(fontSize: 16, height: 1.45, color: AppColors.muted);

  String _debtLabel(BuildContext context, Debt d) {
    final end = d.payoff().end;
    final rate = d.rateBps == 0 ? '' : ' · ${percent(context, d.rateBps)}';
    return '${d.name}$rate'
        '${end == null ? '' : ' · ${context.dates.month(end)}'}';
  }
}

class _SectionHead extends StatelessWidget {
  const _SectionHead({
    required this.title,
    required this.add,
    required this.onAdd,
  });

  final String title;
  final String add;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(child: Heading(title, size: 20)),
          TextButton(onPressed: onAdd, child: Text(add)),
        ],
      );
}

class _GoalRow extends StatelessWidget {
  const _GoalRow(this.goal);
  final Goal goal;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final g = goal;
    final plan = AppScope.of(context).store.plan!;
    final day = g.remaining == 0
        ? null
        : reachDay(plan, g.remaining, g.perPay);
    return InkWell(
      onTap: () => editGoal(context, goal: g),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        child: MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Row(
                spacing: 10,
                children: [
                  Expanded(
                    child: Text(
                      goalName(l, g),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Icon(Icons.edit_outlined,
                      size: 18, color: AppColors.muted),
                ],
              ),
              Meter(g.saved / g.target),
              Text(
                [
                  l.savedOf(m.format(g.saved), m.format(g.target)),
                  if (day != null) l.stepEta(context.dates.month(day)),
                ].join(' · '),
                style: const TextStyle(fontSize: 15, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Adımın adı ve durumu.
(String, List<String>) _stepText(BuildContext context, PathStep s,
    {bool current = false}) {
  final l = context.l10n;
  final m = context.planMoney;
  final d = context.dates;
  final saving = s.kind == StepKind.cushion || s.kind == StepKind.monthAhead;
  final title = switch (s.kind) {
    StepKind.payday => l.stepPayday(d.short(s.day!)),
    StepKind.horizon => l.stepHorizon(d.short(s.day!)),
    StepKind.cushion => l.stepCushion,
    StepKind.debt => l.stepDebt,
    StepKind.monthAhead => l.stepMonth,
  };
  final dated = s.kind == StepKind.payday || s.kind == StepKind.horizon;
  return (
    title.tidy,
    [
      if (s.done)
        l.stepDone
      else ...[
        if (dated) l.missing(m.format(s.need)),
        if (saving) l.savedOf(m.format(s.have), m.format(s.need)),
        if (s.kind == StepKind.debt) ...[
          m.format(s.need),
          if (current) l.debtFirst(s.debt!.name),
        ],
        if (s.day != null && !dated) l.stepEta(d.month(s.day!)),
      ],
    ],
  );
}

/// Dağa çıkan yol: aşağıdaki durak ilk adım, zirve son adım.
class _Trail extends StatelessWidget {
  const _Trail({
    required this.steps,
    required this.now,
    required this.inset,
    this.back,
  });

  final List<PathStep> steps;

  /// Sıradaki adım; hepsi bittiyse -1.
  final int now;
  final double inset;
  final Widget? back;

  static const _shade = [
    Shadow(color: Color(0x8C0B2F3A), blurRadius: 6, offset: Offset(0, 1)),
  ];

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final n = steps.length;
    const gap = 102.0;
    final top = inset + 172;
    final height = top + (n - 1) * gap + 108;
    final done = steps.where((s) => s.done).length;

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        // Zirve ortada, duraklar bir sağda bir solda.
        Offset at(int i) => Offset(
              i == n - 1 ? w * .42 : (i.isEven ? w * .22 : w * .72),
              top + (n - 1 - i) * gap,
            );
        final points = [for (var i = 0; i < n; i++) at(i)];
        return SizedBox(
          height: height,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                    painter: _TrailPaint(points, steps, now, rtl)),
              ),
              for (final (i, s) in steps.indexed)
                () {
                  final p = points[i];
                  final right = p.dx < w * .5;
                  final (title, lines) =
                      _stepText(context, s, current: i == now);
                  final high = i == n - 1;
                  final label = Semantics(
                    container: true,
                    child: Column(
                      crossAxisAlignment: right
                          ? CrossAxisAlignment.start
                          : CrossAxisAlignment.end,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: right
                              ? TextAlign.start
                              : TextAlign.end,
                          style: TextStyle(
                              fontSize: 17,
                              height: 1.2,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              shadows: _shade),
                        ),
                        Text(
                          lines.join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: right
                              ? TextAlign.start
                              : TextAlign.end,
                          style: TextStyle(
                              fontSize: 14.5,
                              height: 1.3,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                              shadows: _shade),
                        ),
                      ],
                    ),
                  );
                  final from = right ? p.dx + 40 : 16.0;
                  final to = right ? 14.0 : w - p.dx + 40;
                  return Positioned(
                    left: rtl ? to : from,
                    right: rtl ? from : to,
                    top: p.dy - (high ? 92 : 48),
                    height: 96,
                    child: label,
                  );
                }(),
              Positioned(
                left: 12,
                right: 20,
                top: inset + 6,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (back != null) const BackRow(color: Colors.white),
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 8),
                      child: Heading(l.tabPath, size: 29, color: Colors.white),
                    ),
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 8),
                      child: Text(
                        '$done / $n',
                        textDirection: TextDirection.ltr,
                        textAlign: rtl ? TextAlign.right : TextAlign.left,
                        style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

class _TrailPaint extends CustomPainter {
  const _TrailPaint(this.points, this.steps, this.now, this.rtl);
  final List<Offset> points;
  final List<PathStep> steps;
  final int now;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    if (rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    final w = size.width, h = size.height;
    final peak = points.last;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF173F5A), Color(0xFF9A6C88), Color(0xFFFFB489)],
          stops: [0, .55, 1],
        ).createShader(Rect.fromLTWH(0, 0, w, peak.dy + 60)),
    );
    final sun = Offset(w * .17, peak.dy - 48);
    canvas.drawCircle(sun, w * .17, Paint()..color = const Color(0x59FFE8A8));
    canvas.drawCircle(sun, w * .088, Paint()..color = const Color(0xFFFFF3C4));

    Paint fill(double top, Color a, Color b) => Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [a, b],
      ).createShader(Rect.fromLTRB(0, top, w, h));
    final y = peak.dy;
    canvas.drawPath(
      Path()
        ..moveTo(-10, y + 118)
        ..lineTo(w * .13, y + 56)
        ..lineTo(w * .22, y + 78)
        ..lineTo(peak.dx, y - 34)
        ..lineTo(w * .6, y + 52)
        ..lineTo(w * .73, y + 30)
        ..lineTo(w + 10, y + 124)
        ..lineTo(w + 10, h)
        ..lineTo(-10, h)
        ..close(),
      fill(y, const Color(0xFF8B6585), const Color(0xFF4B5F7A)),
    );
    void hill(double top, double lift, Color a, Color b) {
      canvas.drawPath(
        Path()
          ..moveTo(-10, top + 30)
          ..cubicTo(w * .18, top - lift, w * .34, top + 26, w * .54, top)
          ..cubicTo(w * .72, top - lift * .8, w * .86, top - 6, w + 10, top + 16)
          ..lineTo(w + 10, h)
          ..lineTo(-10, h)
          ..close(),
        fill(top - lift, a, b),
      );
    }

    final span = h - y;
    hill(y + span * .34, 30, const Color(0xFF3C6F80), const Color(0xFF1F6572));
    hill(y + span * .62, 34, const Color(0xFF1F7480), const Color(0xFF0B2F3A));

    // Patika: aşağıdan ilk durağa, sonra durak durak zirveye.
    Path piece(Offset a, Offset b) {
      final mid = (a.dy + b.dy) / 2;
      return Path()
        ..moveTo(a.dx, a.dy)
        ..cubicTo(a.dx, mid, b.dx, mid, b.dx, b.dy);
    }

    Paint trail(Color c) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..color = c;
    const gold = Color(0xFFFFD65C);
    const pale = Color(0x59FFFFFF);
    final reach = now < 0 ? points.length - 1 : now;
    for (var i = points.length - 1; i > 0; i--) {
      canvas.drawPath(piece(points[i - 1], points[i]),
          trail(i <= reach ? gold : pale));
    }
    canvas.drawPath(
        piece(Offset(w * .1, h + 10), points.first), trail(gold));

    for (final (i, p) in points.indexed) {
      final done = steps[i].done;
      final here = i == now;
      final r = here ? 25.0 : 20.0;
      if (here) {
        canvas.drawCircle(p, 36, Paint()..color = const Color(0x4DFFD65C));
      }
      canvas.drawCircle(p + const Offset(0, 4), r,
          Paint()..color = const Color(0x400B2F3A));
      canvas.drawCircle(
          p, r, Paint()..color = done || here ? gold : const Color(0xFFE9E6EC));
      // Çizim aynalansa da onay işareti düz kalır.
      final side = rtl ? -1.0 : 1.0;
      if (done) {
        canvas.drawPath(
          Path()
            ..moveTo(p.dx - 8 * side, p.dy)
            ..lineTo(p.dx - 2 * side, p.dy + 6)
            ..lineTo(p.dx + 9 * side, p.dy - 6),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.5
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = AppColors.ink,
        );
      } else if (here) {
        canvas.drawCircle(p, 8, Paint()..color = AppColors.ink);
      }
    }
  }

  @override
  bool shouldRepaint(_TrailPaint o) => true;
}

/// Şu anki adım: neden, ne kadar yol alındı, yapılacak tek iş.
class _Current extends StatelessWidget {
  const _Current(this.step);
  final PathStep step;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final s = step;
    final store = AppScope.of(context).store;
    final cushion = store.data!.goals.where((g) => g.isCushion).firstOrNull;
    final saving = s.kind == StepKind.cushion || s.kind == StepKind.monthAhead;
    final (title, lines) = _stepText(context, s, current: true);
    final why = switch (s.kind) {
      StepKind.cushion => l.stepCushionBody,
      StepKind.monthAhead => l.stepMonthBody,
      _ => null,
    };
    final look = switch (s.kind) {
      StepKind.payday || StepKind.horizon =>
        Look.of(Icons.receipt_long_rounded, Look.red),
      StepKind.cushion => Look.of(Icons.shield_rounded, Look.green),
      StepKind.debt => Look.of(Icons.credit_card_rounded, Look.blue),
      StepKind.monthAhead => Look.of(Icons.event_available_rounded, Look.yellow),
    };
    Widget? action;
    final gap = store.plan!.openGaps.firstOrNull;
    if (!saving && s.kind != StepKind.debt && gap != null) {
      action = FilledButton(
        style: FilledButton.styleFrom(backgroundColor: AppColors.warnInk),
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => FixScreen(target: gap.key))),
        child: Text(l.seeFix, textAlign: TextAlign.center),
      );
    } else if (saving && (cushion?.perPay ?? 0) == 0 && s.suggest > 0) {
      action = FilledButton(
        onPressed: () => addToCushion(context, perPay: s.suggest),
        child: Text(
          l.startSaving(m.format(s.suggest)),
          textAlign: TextAlign.center,
        ),
      );
    }
    return Panel(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Row(
                spacing: 13,
                children: [
                  Tile(look),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            style: const TextStyle(
                                fontSize: 17.5,
                                height: 1.25,
                                fontWeight: FontWeight.w800)),
                        Text(lines.join(' · '),
                            style: const TextStyle(
                                fontSize: 14.5,
                                height: 1.35,
                                color: AppColors.muted)),
                      ],
                    ),
                  ),
                ],
              ),
              if (saving) Meter(s.progress),
              if (why != null)
                Text(why, style: const TextStyle(fontSize: 16, height: 1.4)),
              ?action,
            ],
          ),
        ),
      ],
    );
  }
}
