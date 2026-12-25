import 'dart:math';

import 'package:flutter/material.dart';

/// Gökyüzü günün saatine göre değişir. Testte sabitlenir.
int Function() sceneHour = () => DateTime.now().hour;

/// Manzaranın renkleri: gökyüzü yukarıdan aşağı, üç sıra dağ, toprak.
class Sky {
  const Sky(this.sky, this.hills, this.land, {this.sun = true, this.stars = false});
  final List<Color> sky;
  final List<Color> hills;
  final List<Color> land;
  final bool sun;
  final bool stars;

  static const dusk = Sky(
    [Color(0xFF173F5A), Color(0xFF74688C), Color(0xFFF58F7C), Color(0xFFFFD48E)],
    [Color(0xFFE58F86), Color(0xFFB06F82), Color(0xFF6D5F7C)],
    [Color(0xFF1F7480), Color(0xFF0B2F3A)],
    stars: true,
  );
  static const dawn = Sky(
    [Color(0xFF274770), Color(0xFF7E6A96), Color(0xFFF7A892), Color(0xFFFFE0A3)],
    [Color(0xFFD99A9C), Color(0xFF9C7E9C), Color(0xFF5D6E8A)],
    [Color(0xFF25808A), Color(0xFF0B2F3A)],
  );
  static const day = Sky(
    [Color(0xFF124F78), Color(0xFF2A7BA3), Color(0xFF93CEDA), Color(0xFFFFEBBB)],
    [Color(0xFF8DBFC9), Color(0xFF5F9FAF), Color(0xFF3C7F90)],
    [Color(0xFF1F7E7F), Color(0xFF0B2F3A)],
  );
  static const night = Sky(
    [Color(0xFF081A2E), Color(0xFF1B3557), Color(0xFF465A86), Color(0xFF8B86AB)],
    [Color(0xFF62678F), Color(0xFF454F78), Color(0xFF2C3E62)],
    [Color(0xFF1B5868), Color(0xFF08222C)],
    stars: true,
  );
  static const storm = Sky(
    [Color(0xFF10242F), Color(0xFF2F4A5A), Color(0xFF6E8794), Color(0xFFAEBCC2)],
    [Color(0xFF8A9DA7), Color(0xFF647D8A), Color(0xFF4B6675)],
    [Color(0xFF29505F), Color(0xFF0B2A34)],
    sun: false,
  );

  static Sky now() => switch (sceneHour()) {
        >= 5 && < 9 => dawn,
        >= 9 && < 17 => day,
        >= 17 && < 21 => dusk,
        _ => night,
      };
}

/// Gökyüzü, güneş, bulut ya da yağmur ve uzak dağlar.
/// [horizon]: dağların başladığı yükseklik, [sun]: güneşin ortası.
void paintSky(Canvas canvas, Size size, Sky look,
    {required double horizon, required Offset sun}) {
  final w = size.width;
  final all = Offset.zero & size;
  canvas.drawRect(
    all,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: look.sky,
        stops: [0, .4, .78, 1],
      ).createShader(Rect.fromLTWH(0, 0, w, horizon + 50)),
  );
  if (look.stars) {
    for (var i = 0; i < 26; i++) {
      canvas.drawCircle(
        // Sıra oluşturmayan dağılım; her ekranda aynı yerde durur.
        Offset((i * .7549 + .13) % 1 * w,
            (i * .5698 + .31) % 1 * horizon * .55 + 6),
        1 + (i % 3) * .35,
        Paint()..color = Colors.white.withValues(alpha: .25 + (i % 4) * .13),
      );
    }
  }
  void cloud(double x, double y, double s, Color c) {
    final path = Path()
      ..moveTo(x, y)
      ..cubicTo(x + 18 * s, y - 16 * s, x + 44 * s, y - 16 * s, x + 58 * s, y - 4 * s)
      ..cubicTo(x + 78 * s, y - 22 * s, x + 112 * s, y - 16 * s, x + 122 * s, y)
      ..close();
    canvas.drawPath(path, Paint()..color = c);
  }

  if (!look.sun) {
    const c = Color(0xFF45616F);
    cloud(-20, horizon * .42, 1.5, c.withValues(alpha: .7));
    cloud(w * .48, horizon * .36, 1.8, c.withValues(alpha: .6));
    final rain = Paint()
      ..color = const Color(0x40DBE7EC)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 40; i++) {
      final p = Offset((i * 53) % w, 50 + (i * 37) % (horizon * .8));
      canvas.drawLine(p, p + const Offset(-6, 20), rain);
    }
  } else {
    final r = w * .38;
    canvas.drawCircle(
      sun,
      r,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xE6FFF0B8), Color(0x00FFD48E)],
        ).createShader(Rect.fromCircle(center: sun, radius: r)),
    );
    canvas.drawCircle(
      sun,
      w * .087,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFFBE6), Color(0xFFFFD65C)],
        ).createShader(Rect.fromCircle(center: sun, radius: w * .087)),
    );
    final c = look.sky.last.withValues(alpha: .4);
    cloud(-24, horizon * .84, .9, c);
    cloud(w * .56, horizon * .93, .95, c);
  }

  // Uzaktan yakına üç sıra dağ.
  final u = w / 390;
  Path hill(List<(double, double)> points, bool sharp) {
    final p = Path()..moveTo(-5, horizon + points.first.$2);
    for (var i = 1; i < points.length; i++) {
      final (x, y) = points[i];
      final (px, py) = points[i - 1];
      if (sharp) {
        p.lineTo(x * u, horizon + y);
      } else {
        final mid = (px + x) / 2 * u;
        p.cubicTo(mid, horizon + py, mid, horizon + y, x * u, horizon + y);
      }
    }
    return p
      ..lineTo(w + 5, size.height)
      ..lineTo(-5, size.height)
      ..close();
  }

  final far = [
    hill(const [
      (-5, 34), (40, 2), (78, 22), (130, -16), (178, 20), (226, -4), (270, 26),
      (318, 4), (395, 40), //
    ], true),
    hill(const [
      (-5, 52), (74, 32), (150, 44), (242, 36), (330, 50), (395, 42), //
    ], false),
    hill(const [(-5, 72), (90, 62), (185, 72), (300, 60), (395, 74)], false),
  ];
  for (final (i, p) in far.indexed) {
    canvas.drawPath(
        p, Paint()..color = look.hills[i].withValues(alpha: i == 0 ? .6 : .72));
  }
}

/// Toprağın dolgusu.
Paint landPaint(Sky look, Rect r) => Paint()
  ..shader = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: look.land,
  ).createShader(r);

/// Noktalardan geçen, basamaklanmayan ve taşmayan eğri.
Path smooth(List<Offset> p) {
  final path = Path()..moveTo(p.first.dx, p.first.dy);
  final n = p.length - 1;
  double grade(int i) =>
      (p[i + 1].dy - p[i].dy) / max(1e-6, p[i + 1].dx - p[i].dx);
  double slope(int i) {
    if (i == 0) return grade(0);
    if (i == n) return grade(n - 1);
    final a = grade(i - 1), b = grade(i);
    return a * b <= 0 ? 0 : 2 * a * b / (a + b);
  }

  for (var i = 0; i < n; i++) {
    final h = (p[i + 1].dx - p[i].dx) / 3;
    path.cubicTo(
      p[i].dx + h, p[i].dy + slope(i) * h, //
      p[i + 1].dx - h, p[i + 1].dy - slope(i + 1) * h,
      p[i + 1].dx, p[i + 1].dy,
    );
  }
  return path;
}
