import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../app_scope.dart';
import '../engine/advisor.dart';
import '../engine/planner.dart';
import '../theme.dart';
import 'common.dart';

/// Ufuk: tepe hesaptaki para, güneş maaş günü. Parmak kaydırınca o akşam
/// kalacak para okunur. Serbest para günlere eşit bölünmüş sayılır.
class Horizon extends StatefulWidget {
  const Horizon({super.key, required this.plan, required this.height});
  final Plan plan;
  final double height;

  @override
  State<Horizon> createState() => _HorizonState();
}

class _HorizonState extends State<Horizon> {
  int? _picked;

  /// [0]: şu an; [i]: i. günün akşamı.
  List<int> get _values {
    final plan = widget.plan;
    final line = balanceLine(plan);
    final n = plan.daysLeft < 1 ? 1 : plan.daysLeft;
    final free = plan.safeToSpend;
    return [
      plan.accountNow - plan.livingSoFar,
      for (var i = 0; i < n && i < line.length; i++)
        line[i].balance - free * (i + 1) ~/ n,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final m = context.planMoney;
    final dates = context.dates;
    final values = _values;
    final last = values.length - 1;
    // Açılışta paranın en çok düştüğü gün: gösterilecek en önemli an.
    final quiet = plan.upcomingBills.isEmpty && plan.current.extras.isEmpty;
    var drop = quiet ? (last + 1) ~/ 2 : 1;
    for (var i = 2; !quiet && i <= last; i++) {
      if (values[i - 1] - values[i] > values[drop - 1] - values[drop]) {
        drop = i;
      }
    }
    final at = (_picked ?? drop).clamp(1, last);
    final day = plan.today.addDays(at - 1);
    final due = plan.current.bills.where((b) => b.date == day).toList();
    final extra = plan.current.extras.where((b) => b.date == day).toList();
    final short = plan.current.openGap > 0;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final amount = m.format(values[at] ~/ m.unit * m.unit);
    final notes = [
      for (final x in extra) '${x.bill.name} ${m.formatPlus(x.bill.amount)}',
      for (final b in due) '${b.bill.name} ${m.formatMinus(b.bill.amount)}',
    ];
    void pick(int to) => setState(() => _picked = to.clamp(1, last));

    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      void touch(Offset p) {
        final x = rtl ? w - p.dx : p.dx;
        pick((x / w * (last + _tail)).round());
      }

      return Semantics(
        slider: true,
        label: dates.long(day),
        value: [amount, ...notes].join(', '),
        increasedValue: dates.long(day.addDays(1)),
        decreasedValue: dates.long(day.addDays(-1)),
        onIncrease: () => pick(at + 1),
        onDecrease: () => pick(at - 1),
        child: ExcludeSemantics(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => touch(d.localPosition),
            onHorizontalDragUpdate: (d) => touch(d.localPosition),
            child: SizedBox(
              height: widget.height,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _Land(values, at, short, rtl),
                    ),
                  ),
                  PositionedDirectional(
                    top: 0,
                    end: 24,
                    width: w * .62,
                    height: widget.height * .36,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.topEnd,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            dates.long(day),
                            style: const TextStyle(
                              fontSize: 17,
                              height: 1.25,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            amount,
                            style: display(46, color: AppColors.ink),
                          ),
                          for (final t in notes.take(2))
                            Text(t,
                                style: const TextStyle(
                                    fontSize: 16, height: 1.3)),
                        ],
                      ),
                    ),
                  ),
                  for (final (i, label) in _labels(dates.locale, last))
                    _dayLabel(w, i, last, label, rtl),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }

  /// Kısa dönemde her gün, uzunda beş altı tarih.
  List<(int, String)> _labels(String locale, int last) {
    final step = last <= 8 ? 1 : (last / 5).ceil();
    return [
      for (var i = 1; i <= last; i += step)
        (
          i,
          last <= 8
              ? DateFormat.E(locale)
                  .format(widget.plan.today.addDays(i - 1).toLocal(12))
              : '${widget.plan.today.addDays(i - 1).day}',
        ),
    ];
  }

  Widget _dayLabel(double w, int i, int last, String text, bool rtl) {
    final x = w * i / (last + _tail);
    return Positioned(
      left: (rtl ? w - x : x) - 25,
      width: 50,
      bottom: 8,
      child: Text(
        text,
        textAlign: TextAlign.center,
        maxLines: 1,
        textScaler: TextScaler.noScaling,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: AppColors.onDeepMuted,
        ),
      ),
    );
  }
}

/// Maaş gününe ayrılan yer (gün).
const _tail = .6;

class _Land extends CustomPainter {
  const _Land(this.values, this.at, this.short, this.rtl);
  final List<int> values;
  final int at;
  final bool short;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    if (rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    final w = size.width, h = size.height;
    final last = values.length - 1;
    var hi = 1, lo = 0;
    for (final v in values) {
      if (v > hi) hi = v;
      if (v < lo) lo = v;
    }
    final top = h * .2, floor = h - 46;
    double x(num i) => w * i / (last + _tail);
    double y(num v) => top + (hi - v) / (hi - lo) * (floor - top);
    final sea = y(0);

    if (!short) {
      canvas.drawCircle(Offset(w * .89, y(values[last]) - 8), w * .155,
          Paint()..color = AppColors.sun);
    }
    final edge = Path()..moveTo(0, y(values[0]));
    // Tekdüze eğri: basamak basamak dalgalanmaz, aşağı da taşmaz.
    double rise(int i) => y(values[i + 1]) - y(values[i]);
    double slope(int i) {
      if (i == 0 || i == last) return i == 0 ? rise(0) : rise(last - 1);
      final a = rise(i - 1), b = rise(i);
      return a * b <= 0 ? 0 : 2 * a * b / (a + b);
    }

    final step = x(1);
    for (var i = 0; i < last; i++) {
      edge.cubicTo(
        x(i) + step / 3, y(values[i]) + slope(i) / 3, //
        x(i + 1) - step / 3, y(values[i + 1]) - slope(i + 1) / 3,
        x(i + 1), y(values[i + 1]),
      );
    }
    edge.lineTo(w, y(values[last]));
    final land = Path.from(edge)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(land, Paint()..color = AppColors.deep);
    if (lo < 0) {
      // Sıfırın altı: paranın yetmediği yer.
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(0, sea, w, h));
      final under = Path.from(edge)
        ..lineTo(w, sea)
        ..lineTo(0, sea)
        ..close();
      canvas.drawPath(under, Paint()..color = AppColors.warnBar);
      canvas.restore();
      canvas.drawLine(
          Offset(0, sea),
          Offset(w, sea),
          Paint()
            ..color = Colors.white.withValues(alpha: .55)
            ..strokeWidth = 1.5);
    }
    final p = Offset(x(at), y(values[at]));
    final dash = Paint()
      ..color = AppColors.sky
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var d = p.dy + 16; d < h - 32; d += 8) {
      canvas.drawLine(Offset(p.dx, d), Offset(p.dx, d + 2), dash);
    }
    canvas.drawCircle(p, 13, Paint()..color = AppColors.deep);
    canvas.drawCircle(p, 8.5, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_Land o) =>
      o.at != at || o.short != short || o.rtl != rtl || o.values != values;
}
