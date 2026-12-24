import 'day.dart';

enum Repeat { once, weekly, biweekly, semimonthly, monthly, yearly }

/// Bir tarihten başlayıp tekrarlayan olay (maaş ya da fatura).
class Recurrence {
  const Recurrence(this.repeat, this.anchor, {this.secondDay});

  final Repeat repeat;

  /// İlk gerçekleşme. Bundan öncesi üretilmez.
  final Day anchor;

  /// Yalnızca [Repeat.semimonthly]: ayın ikinci maaş günü (1–31).
  final int? secondDay;

  /// [from] dahil, [to] hariç aralıktaki günler, sıralı ve tekrarsız.
  List<Day> between(Day from, Day to) {
    final start = from > anchor ? from : anchor;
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
        final step = repeat == Repeat.weekly ? 7 : 14;
        final gap = anchor.daysUntil(start);
        for (var d = anchor.addDays((gap + step - 1) ~/ step * step);
            d < to;
            d = d.addDays(step)) {
          add(d);
        }
      case Repeat.semimonthly:
        final a = anchor.day;
        final b = secondDay ?? (a > 15 ? a - 15 : a + 15);
        final days = a < b ? [a, b] : [b, a];
        _eachMonth(start, to, (y, m) {
          for (final d in days) {
            add(Day.clamped(y, m, d));
          }
        });
      case Repeat.monthly:
        _eachMonth(start, to, (y, m) => add(Day.clamped(y, m, anchor.day)));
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
      };

  static Recurrence? tryParse(Object? json) {
    if (json is! Map) return null;
    final anchor = Day.tryParse(json['anchor']);
    final repeat = Repeat.values.asNameMap()[json['repeat']];
    if (anchor == null || repeat == null) return null;
    final second = json['secondDay'];
    return Recurrence(
      repeat,
      anchor,
      secondDay: second is int && second >= 1 && second <= 31 ? second : null,
    );
  }
}
