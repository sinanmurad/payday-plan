import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../engine/advisor.dart';
import '../theme.dart';
import 'common.dart';

/// Hesabın önümüzdeki haftalardaki gidişi ve en düşük noktası.
class BalanceChart extends StatelessWidget {
  const BalanceChart(this.line, {super.key});
  final List<LinePoint> line;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final m = context.planMoney;
    final d = context.dates;
    final low = lowestPoint(line);
    if (low == null || line.length < 2) return const SizedBox.shrink();
    final bad = low.balance < 0;
    const small = TextStyle(fontSize: 13, color: AppColors.muted);
    return Panel(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Text(
                l.lowest(m.format(low.balance), d.short(low.day)).tidy,
                style: TextStyle(
                  fontSize: 17,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: bad ? AppColors.warnText : null,
                ),
              ),
              ExcludeSemantics(
                child: SizedBox(
                  height: 130,
                  child: CustomPaint(
                    painter: _LinePainter(
                      line,
                      low,
                      rtl: Directionality.of(context) == TextDirection.rtl,
                    ),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(d.short(line.first.day), style: small),
                  Text(d.short(line.last.day), style: small),
                ],
              ),
              Text(
                l.chartHint,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.line, this.low, {required this.rtl});
  final List<LinePoint> line;
  final LinePoint low;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    var top = 0;
    var bottom = 0;
    for (final p in line) {
      if (p.balance > top) top = p.balance;
      if (p.balance < bottom) bottom = p.balance;
    }
    final range = top - bottom == 0 ? 1 : top - bottom;
    const pad = 8.0;
    final h = size.height - pad * 2;
    double x(int i) {
      final v = size.width * i / (line.length - 1);
      return rtl ? size.width - v : v;
    }

    double y(int v) => pad + h * (top - v) / range;
    final zero = y(0);
    canvas.drawLine(
      Offset(0, zero),
      Offset(size.width, zero),
      Paint()
        ..color = AppColors.border
        ..strokeWidth = 1,
    );
    // Maaş günü dik çıkar, arası günler basamak basamak iner.
    final path = Path()..moveTo(x(0), y(line.first.balance));
    for (var i = 1; i < line.length; i++) {
      if (line[i].payday) path.lineTo(x(i), y(line[i - 1].balance));
      path.lineTo(x(i), y(line[i].balance));
    }
    final area = Path.from(path)
      ..lineTo(x(line.length - 1), zero)
      ..lineTo(x(0), zero)
      ..close();
    canvas
      ..drawPath(area, Paint()..color = AppColors.green.withValues(alpha: .1))
      ..drawPath(
        path,
        Paint()
          ..color = AppColors.green
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 3,
      );
    final at = Offset(x(line.indexOf(low)), y(low.balance));
    canvas
      ..drawCircle(at, 7, Paint()..color = Colors.white)
      ..drawCircle(
        at,
        5,
        Paint()
          ..color = low.balance < 0 ? AppColors.warnBar : AppColors.green,
      );
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.line != line || old.rtl != rtl;
}
