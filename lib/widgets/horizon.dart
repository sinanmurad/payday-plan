import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../app_scope.dart';
import '../engine/advisor.dart';
import '../engine/planner.dart';
import '../theme.dart';
import 'common.dart';
import 'labels.dart';
import 'scene.dart';

/// [0]: şu an; [i]: i. günün akşamı hesapta kalan. Serbest para günlere eşit
/// bölünmüş sayılır.
List<int> eveningValues(Plan plan) {
  final line = balanceLine(plan);
  final n = plan.daysLeft;
  final free = plan.safeToSpend;
  return [
    plan.accountNow - plan.livingSoFar,
    for (var i = 0; i < n && i < line.length; i++)
      line[i].balance - free * (i + 1) ~/ n,
  ];
}

/// Bugünün manzarası: tepe hesaptaki para, güneş maaş günü. Faturalar düştüğü
/// yerde simgesiyle durur; parmak kaydırınca o akşam kalacak para okunur.
class Horizon extends StatefulWidget {
  const Horizon({
    super.key,
    required this.plan,
    required this.height,
    required this.inset,
    required this.label,
    required this.number,
    required this.top,
    this.note,
    this.onNumber,
  });

  /// Rakama dokununca: nasıl hesaplandığı.
  final VoidCallback? onNumber;

  final Plan plan;

  /// Üst boşluk (saat, çentik) dahil.
  final double height;
  final double inset;
  final String label;
  final String number;

  /// Tarih ve ayarlar satırı.
  final Widget top;

  /// Rakamın altındaki açıklama; yalnızca gerektiğinde.
  final String? note;

  @override
  State<Horizon> createState() => _HorizonState();
}

class _HorizonState extends State<Horizon> {
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final plan = widget.plan;
    final m = context.planMoney;
    final dates = context.dates;
    final values = eveningValues(plan);
    final last = values.length - 1;
    // Bugünden başlar; başka gün ancak dokununca.
    final at = (_picked ?? 1).clamp(1, last);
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
    final look = short ? Sky.storm : Sky.now();
    final h = widget.height;

    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      final shape = _Shape(values, w, h, widget.inset);
      double side(double x) => rtl ? w - x : x;
      void touch(Offset p) =>
          pick(((side(p.dx) - _start) / shape.step).round() + 1);

      // Aynı yere düşen simgelerden tutarı büyük olan kalır.
      final marks = <int, DueBill>{};
      for (final b in plan.upcomingBills) {
        final i = plan.today.daysUntil(b.date) + 1;
        if (i < 1 || i > last) continue;
        final near = marks.keys
            .where((k) => (shape.x(k) - shape.x(i)).abs() < 28)
            .toList();
        if (near.any((k) => marks[k]!.bill.amount >= b.bill.amount)) continue;
        near.forEach(marks.remove);
        marks[i] = b;
      }

      return MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15,
        child: SizedBox(
          height: h,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                    painter: _Land(shape, at, look, rtl, short)),
              ),
              for (final e in marks.entries)
                Positioned(
                  left: side(shape.x(e.key)) - 13,
                  top: shape.y(values[e.key]) - 38,
                  child: ExcludeSemantics(
                    child: Tile(billLook(l, e.value.bill),
                        size: 26, round: true),
                  ),
                ),
              // Kaydırma alanı.
              Positioned(
                left: 0,
                right: 0,
                bottom: 22,
                top: shape.top - 44,
                child: Semantics(
                  slider: true,
                  label: dates.long(day),
                  value: [amount, ...notes].join(', '),
                  increasedValue: dates.long(day.addDays(1)),
                  decreasedValue: dates.long(day.addDays(-1)),
                  onIncrease: () => pick(at + 1),
                  onDecrease: () => pick(at - 1),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) => touch(d.localPosition),
                    onHorizontalDragUpdate: (d) => touch(d.localPosition),
                  ),
                ),
              ),
              for (final (i, name) in _labels(dates.locale, last, at, shape.step))
                _dayLabel(side(shape.x(i)), name,
                    '${plan.today.addDays(i - 1).day}',
                    values[i] < 0 ? const Color(0xFFFFB3C0) : const Color(0xFFD9EEF0),
                    on: i == at),
              _dayLabel(side(shape.x(last + 1)), null,
                  '${plan.nextPayday.day}', AppColors.sun),
              Positioned(
                left: 0,
                right: 0,
                top: widget.inset + 6,
                child: DefaultTextStyle.merge(
                  style: const TextStyle(color: Colors.white),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        widget.top,
                        const SizedBox(height: 6),
                        Text(
                          widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w600),
                        ),
                        Row(
                          spacing: 12,
                          children: [
                            Expanded(
                              child: GestureDetector(
                                key: const ValueKey('number'),
                                behavior: HitTestBehavior.opaque,
                                onTap: widget.onNumber,
                                child: SizedBox(
                                height: 84,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Text(
                                    widget.number,
                                    textScaler: TextScaler.noScaling,
                                    style: display(
                                      76,
                                      color: short
                                          ? const Color(0xFFFFD0D8)
                                          : Colors.white,
                                    ).copyWith(shadows: const [
                                      Shadow(
                                          color: Color(0x4D10283C),
                                          blurRadius: 14,
                                          offset: Offset(0, 2)),
                                    ]),
                                  ),
                                ),
                                ),
                              ),
                            ),
                            _Bubble(
                              date: at == 1 ? l.tabToday : dates.short(day),
                              amount: amount,
                              note: notes.firstOrNull ?? l.willRemain,
                            ),
                          ],
                        ),
                        if (widget.note != null)
                          Text(
                            widget.note!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 16,
                                height: 1.3,
                                fontWeight: FontWeight.w500),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }

  /// Kısa dönemde her gün, uzunda beş altı tarih. Noktanın altındaki gün hep
  /// yazılır; ona ya da maaş gününe değen tarih çıkar.
  List<(int, String?)> _labels(String locale, int last, int at, double width) {
    final step = last <= 12 ? 1 : (last / 7).ceil();
    bool far(int a, int b) => (a - b).abs() * width >= 33;
    final days = {
      for (var i = 1; i <= last; i += step)
        if (step == 1 || far(i, at) && far(i, last + 1)) i,
      at,
    };
    return [
      for (final i in days)
        (
          i,
          DateFormat.E(locale)
              .format(widget.plan.today.addDays(i - 1).toLocal(12)),
        ),
    ];
  }

  /// [name] yoksa maaş günü: para simgesi.
  Widget _dayLabel(double x, String? name, String number, Color color,
          {bool on = false}) =>
      Positioned(
        left: x - 14,
        width: 28,
        bottom: 27,
        child: ExcludeSemantics(
          child: Container(
            decoration: on
                ? BoxDecoration(
                    color: const Color(0x40FFFFFF),
                    borderRadius: BorderRadius.circular(9))
                : null,
            child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              children: [
                if (name == null)
                  Icon(Icons.payments_rounded, size: 17, color: color)
                else
                  Text(name,
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                          fontSize: 13,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                          color: color)),
                Text(number,
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                        fontSize: 14,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                        color: name == null ? color : Colors.white)),
              ],
            ),
          ),
          ),
        ),
      );
}

/// Seçilen akşam kalacak para.
class _Bubble extends StatelessWidget {
  const _Bubble({required this.date, required this.amount, this.note});
  final String date;
  final String amount;
  final String? note;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Container(
          constraints: const BoxConstraints(minWidth: 92, maxWidth: 126),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
            color: const Color(0x6B092632),
            border: Border.all(color: const Color(0x38FFFFFF)),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(date,
                  maxLines: 1,
                  style: const TextStyle(
                      fontSize: 14, height: 1.25, fontWeight: FontWeight.w600)),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(amount,
                    textScaler: TextScaler.noScaling, style: display(23)),
              ),
              if (note != null)
                Text(note!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, height: 1.3)),
            ],
          ),
        ),
      );
}

const _start = 22.0;

/// Tepenin ölçüleri; simgeler ve çizim aynı yerden okur.
class _Shape {
  _Shape(this.values, this.w, this.h, double inset) {
    for (final v in values) {
      if (v > hi) hi = v;
      if (v < lo) lo = v;
    }
    top = inset + 222;
    floor = h - 82;
  }

  final List<int> values;
  final double w;
  final double h;
  int hi = 1;
  int lo = 0;
  late final double top;
  late final double floor;

  int get last => values.length - 1;
  double get step => (w - 50) / last;

  /// 1: bugünün akşamı, son + 1: maaş günü.
  double x(int i) => _start + (i - 1) * step;
  double y(num v) => top + (hi - v) / (hi - lo) * (floor - top);
}

class _Land extends CustomPainter {
  const _Land(this.s, this.at, this.look, this.rtl, this.short);
  final _Shape s;
  final int at;
  final Sky look;
  final bool rtl;
  final bool short;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    if (rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    final w = size.width, h = size.height;
    final v = s.values;
    paintSky(canvas, size, look,
        horizon: s.top + 48,
        sun: Offset(s.x(s.last + 1) - 12, s.y(v.last) - 34));

    final edge = smooth([
      Offset(-12, s.y(v.first)),
      for (var i = 1; i <= s.last; i++) Offset(s.x(i), s.y(v[i])),
      Offset(w + 12, s.y(v.last) + 2),
    ]);
    final land = Path.from(edge)
      ..lineTo(w + 12, h)
      ..lineTo(-12, h)
      ..close();
    canvas.drawPath(land, landPaint(look, Rect.fromLTRB(0, s.top, w, h)));
    if (s.lo < 0) {
      // Sıfırın altı: paranın yetmediği yer.
      final sea = s.y(0);
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(0, sea, w, h));
      canvas.drawPath(
        Path.from(edge)
          ..lineTo(w + 12, sea)
          ..lineTo(-12, sea)
          ..close(),
        Paint()..color = const Color(0xB3C2224A),
      );
      canvas.restore();
    }
    canvas.drawPath(
      edge,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = short ? const Color(0xFFFF8FA3) : const Color(0xFFFFF3CF),
    );
    final p = Offset(s.x(at), s.y(v[at]));
    final dash = Paint()
      ..color = const Color(0xB3FFFFFF)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var d = p.dy + 18; d < h - 66; d += 8) {
      canvas.drawLine(Offset(p.dx, d), Offset(p.dx, d + 2), dash);
    }
    canvas.drawCircle(p, 16, Paint()..color = const Color(0x47FFFFFF));
    canvas.drawCircle(p, 9, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_Land o) => true;
}
