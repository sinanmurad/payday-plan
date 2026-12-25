import 'day.dart';
import 'holidays.dart';

enum Repeat { once, weekly, biweekly, fourweekly, semimonthly, monthly, yearly }

/// Hafta sonuna ya da resmî tatile denk gelen maaş ne olur?
enum Weekend { same, before, after }

/// Bir tarihten başlayıp tekrarlayan olay (maaş ya da fatura).
class Recurrence {
  const Recurrence(
    this.repeat,
    this.anchor, {
    this.secondDay,
    this.usualDay,
    this.weekend = Weekend.same,
    this.fridayOff = false,
    this.country,
  });

  /// Resmî tatillerine bakılan ülke; null: yalnızca hafta sonu.
  final String? country;

  /// Aylıkta maaşın olağan günü (31: ayın son günü). Hafta sonu yüzünden
  /// kaymış [anchor] gerçek günü göstermeyebilir.
  final int? usualDay;
  final Weekend weekend;

  /// Hafta sonu cuma-cumartesi olan ülkeler.
  final bool fridayOff;

  Day _move(Day d) {
    if (weekend == Weekend.same) return d;
    final step = weekend == Weekend.before ? -1 : 1;
    final off = country == null ? const <Day>{} : holidaysOf(country!);
    while (off.contains(d) ||
        (fridayOff
            ? d.weekday == 5 || d.weekday == 6
            : d.weekday == 6 || d.weekday == 0)) {
      d = d.addDays(step);
    }
    return d;
  }

  final Repeat repeat;

  /// İlk gerçekleşme. Bundan öncesi üretilmez.
  final Day anchor;

  /// Yalnızca [Repeat.semimonthly]: ayın ikinci maaş günü (1–31).
  final int? secondDay;

  /// [from] dahil, [to] hariç aralıktaki günler, sıralı ve tekrarsız.
  List<Day> between(Day from, Day to) {
    if (weekend == Weekend.same) return _nominal(from, to, anchor);
    // Kullanıcının seçtiği ilk gün kesindir; hemen ardındaki aynı maaştır.
    final result = <Day>[if (anchor >= from && anchor < to) anchor];
    // Bayram ve hafta sonu birleşince kayma dokuz günü bulabilir.
    final same = switch (repeat) {
      Repeat.weekly => 3,
      Repeat.biweekly || Repeat.semimonthly => 5,
      _ => 8,
    };
    for (final n in _nominal(
        from.addDays(-14), to.addDays(14), anchor.addDays(-14))) {
      final d = _move(n);
      if (anchor.daysUntil(d) > same &&
          d >= from &&
          d < to &&
          (result.isEmpty || result.last < d)) {
        result.add(d);
      }
    }
    return result;
  }

  /// [first]: bundan öncesi üretilmez.
  List<Day> _nominal(Day from, Day to, Day first) {
    final start = from > first ? from : first;
    if (start >= to) return const [];
    final result = <Day>[];
    void add(Day d) {
      if (d >= start && d < to && (result.isEmpty || result.last != d)) {
        result.add(d);
      }
    }

    switch (repeat) {
      case Repeat.once:
        add(anchor);
      case Repeat.weekly:
      case Repeat.biweekly:
      case Repeat.fourweekly:
        final step = switch (repeat) {
          Repeat.weekly => 7,
          Repeat.biweekly => 14,
          _ => 28,
        };
        final gap = start > anchor ? anchor.daysUntil(start) : 0;
        for (var d = anchor.addDays((gap + step - 1) ~/ step * step);
            d < to;
            d = d.addDays(step)) {
          add(d);
        }
      case Repeat.semimonthly:
        final a = usualDay ?? anchor.day;
        final b = secondDay ?? (a > 15 ? a - 15 : a + 15);
        final days = a < b ? [a, b] : [b, a];
        _eachMonth(start, to, (y, m) {
          for (final d in days) {
            add(Day.clamped(y, m, d));
          }
        });
      case Repeat.monthly:
        final day = usualDay ?? anchor.day;
        _eachMonth(start, to, (y, m) => add(Day.clamped(y, m, day)));
      case Repeat.yearly:
        for (var y = start.year; y <= to.year; y++) {
          add(Day.clamped(y, anchor.month, anchor.day));
        }
    }
    return result;
  }

  /// [day] tarihinden sonraki (o gün hariç) ilk gerçekleşme.
  Day? firstAfter(Day day) {
    final found = between(day.addDays(1), day.addDays(1 + 800));
    if (found.isNotEmpty) return found.first;
    return anchor > day ? anchor : null;
  }

  static void _eachMonth(Day from, Day to, void Function(int, int) visit) {
    var y = from.year;
    var m = from.month;
    while (y < to.year || (y == to.year && m <= to.month)) {
      visit(y, m);
      if (++m > 12) {
        m = 1;
        y++;
      }
    }
  }

  Map<String, Object?> toJson() => {
        'repeat': repeat.name,
        'anchor': '$anchor',
        if (secondDay != null) 'secondDay': secondDay,
        if (usualDay != null) 'usualDay': usualDay,
        if (weekend != Weekend.same) 'weekend': weekend.name,
        if (fridayOff) 'fridayOff': true,
        if (country != null) 'country': country,
      };

  static Recurrence? tryParse(Object? json) {
    if (json is! Map) return null;
    final anchor = Day.tryParse(json['anchor']);
    final repeat = Repeat.values.asNameMap()[json['repeat']];
    if (anchor == null || repeat == null) return null;
    final second = json['secondDay'];
    final usual = json['usualDay'];
    return Recurrence(
      repeat,
      anchor,
      secondDay: second is int && second >= 1 && second <= 31 ? second : null,
      usualDay: usual is int && usual >= 1 && usual <= 31 ? usual : null,
      weekend: Weekend.values.asNameMap()[json['weekend']] ?? Weekend.same,
      fridayOff: json['fridayOff'] == true,
      country: json['country'] is String ? json['country'] as String : null,
    );
  }
}
